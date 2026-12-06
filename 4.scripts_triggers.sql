
DELIMITER $$

-- =====================================================================
-- R.N.01. Una adopción por animal
-- =====================================================================

-- R.N.01 (1/2): rechaza una adopción si el animal ya fue adoptado.
DROP TRIGGER IF EXISTS trg_rn01_adopcion_unica_bi$$
CREATE TRIGGER trg_rn01_adopcion_unica_bi
BEFORE INSERT ON Adopcion
FOR EACH ROW
BEGIN
    DECLARE v_animalId INT;

    SELECT animalId INTO v_animalId
    FROM SolicitudAdopcion
    WHERE id = NEW.solicitudId;

    IF EXISTS (SELECT 1
               FROM Adopcion a
               JOIN SolicitudAdopcion s ON s.id = a.solicitudId
               WHERE s.animalId = v_animalId) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.01: el animal ya ha sido adoptado.';
    END IF;
END$$

-- R.N.01 (2/2): al formalizar la adopción el animal pasa a 'adoptado'
-- y deja de estar disponible (listado R.F.06).
DROP TRIGGER IF EXISTS trg_rn01_animal_adoptado_ai$$
CREATE TRIGGER trg_rn01_animal_adoptado_ai
AFTER INSERT ON Adopcion
FOR EACH ROW
BEGIN
    UPDATE Animales
    SET estadoAnimal = 'adoptado'
    WHERE id = (SELECT animalId FROM SolicitudAdopcion WHERE id = NEW.solicitudId);
END$$

-- ---------- PRUEBAS R.N.01 ----------
-- [R.N.01-A] Segunda adopción del mismo animal (Nala, animal 3).
-- ESPERADO: el 2.º INSERT falla con "R.N.01: el animal ya ha sido adoptado."
-- START TRANSACTION;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES ('2026-12-06', 'aprobada', 3, 5);
-- INSERT INTO Adopcion (fechaAdopcion, numero, solicitudId) VALUES ('2026-12-06', 'ADP-TEST', LAST_INSERT_ID());
-- ROLLBACK;
--
-- [R.N.01-B] Formalizar la adopción de Toby (animal 1, solicitud 2).
-- ESPERADO: Toby pasa a 'adoptado' y ya no sale entre los animales del refugio
-- (sustituye el último SELECT por tu consulta de R.F.06).
-- START TRANSACTION;
-- INSERT INTO Adopcion (fechaAdopcion, numero, solicitudId) VALUES ('2026-12-06', 'ADP-TEST', 2);
-- SELECT id, nombre, estadoAnimal FROM Animales WHERE id = 1;
-- SELECT id, nombre FROM Animales WHERE estadoAnimal = 'en_refugio';
-- ROLLBACK;


-- =====================================================================
-- R.N.02. Vacunas obligatorias para el hotel
-- =====================================================================

-- R.N.02 (1/2): al crear una reserva, el animal debe tener todas las vacunas
-- obligatorias de su especie en vigor hasta la fecha de salida.
DROP TRIGGER IF EXISTS trg_rn02_vacunas_reserva_bi$$
CREATE TRIGGER trg_rn02_vacunas_reserva_bi
BEFORE INSERT ON Reservas
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1
        FROM Animales a
        JOIN VacunaObligatoriaEspecie voe ON voe.especieId = a.especieId
        WHERE a.id = NEW.animalId
          AND NOT EXISTS (
              SELECT 1
              FROM Vacunaciones v
              WHERE v.animalId = NEW.animalId
                AND v.vacunaId = voe.vacunaId
                AND v.fechaCaducidad >= NEW.fechaSalida
          )
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.02: faltan vacunas obligatorias o caducan antes de la fecha de salida.';
    END IF;
END$$

-- R.N.02 (2/2): misma comprobación si se cambia el animal o las fechas.
DROP TRIGGER IF EXISTS trg_rn02_vacunas_reserva_bu$$
CREATE TRIGGER trg_rn02_vacunas_reserva_bu
BEFORE UPDATE ON Reservas
FOR EACH ROW
BEGIN
    IF NEW.estadoReserva <> 'cancelada'
       AND (OLD.animalId <> NEW.animalId
            OR OLD.fechaEntrada <> NEW.fechaEntrada
            OR OLD.fechaSalida <> NEW.fechaSalida) THEN
        IF EXISTS (
            SELECT 1
            FROM Animales a
            JOIN VacunaObligatoriaEspecie voe ON voe.especieId = a.especieId
            WHERE a.id = NEW.animalId
              AND NOT EXISTS (
                  SELECT 1
                  FROM Vacunaciones v
                  WHERE v.animalId = NEW.animalId
                    AND v.vacunaId = voe.vacunaId
                    AND v.fechaCaducidad >= NEW.fechaSalida
              )
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.02: faltan vacunas obligatorias o caducan antes de la fecha de salida.';
        END IF;
    END IF;
END$$

-- ---------- PRUEBAS R.N.02 ----------
-- [R.N.02-A] Una vacuna obligatoria caduca antes de la salida.
-- Bola (conejo, animal 4): Mixomatosis caduca el 2027-05-05 y la salida es el 2027-05-10.
-- ESPERADO: error R.N.02.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2027-05-01', '2027-05-10', 9, 2, 4, 3, 4);
-- ROLLBACK;
--
-- [R.N.02-B] Falta una vacuna obligatoria.
-- Se borra la Polivalente de Toby (perro: Rabia + Polivalente obligatorias).
-- ESPERADO: error R.N.02.
-- START TRANSACTION;
-- DELETE FROM Vacunaciones WHERE animalId = 1 AND vacunaId = 2;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 1, 1, 2);
-- ROLLBACK;
--
-- [R.N.02-C] Todas las vacunas vigentes hasta la salida (Toby las tiene hasta 2027).
-- ESPERADO: reserva aceptada (precioTotal = 4 x 28 = 112.00).
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 1, 1, 2);
-- SELECT id, estadoReserva, precioTotal FROM Reservas WHERE id = LAST_INSERT_ID();
-- ROLLBACK;


-- =====================================================================
-- R.N.03. Sin solapamiento de reservas
-- =====================================================================

-- R.N.03 (1/2): una habitación no puede tener dos reservas no canceladas
-- con fechas solapadas (salida = entrada de otra SÍ está permitido).
DROP TRIGGER IF EXISTS trg_rn03_solapamiento_bi$$
CREATE TRIGGER trg_rn03_solapamiento_bi
BEFORE INSERT ON Reservas
FOR EACH ROW
BEGIN
    IF NEW.habitacionId IS NOT NULL AND NEW.estadoReserva <> 'cancelada' THEN
        IF EXISTS (SELECT 1
                   FROM Reservas r
                   WHERE r.habitacionId = NEW.habitacionId
                     AND r.estadoReserva <> 'cancelada'
                     AND r.fechaEntrada < NEW.fechaSalida
                     AND r.fechaSalida  > NEW.fechaEntrada) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.03: la habitación ya está reservada en alguna de esas noches.';
        END IF;
    END IF;
END$$

-- R.N.03 (2/2): misma comprobación al cambiar habitación, fechas o reactivar una reserva.
DROP TRIGGER IF EXISTS trg_rn03_solapamiento_bu$$
CREATE TRIGGER trg_rn03_solapamiento_bu
BEFORE UPDATE ON Reservas
FOR EACH ROW
BEGIN
    IF NEW.habitacionId IS NOT NULL AND NEW.estadoReserva <> 'cancelada'
       AND (NOT (OLD.habitacionId <=> NEW.habitacionId)
            OR OLD.fechaEntrada <> NEW.fechaEntrada
            OR OLD.fechaSalida <> NEW.fechaSalida
            OR OLD.estadoReserva = 'cancelada') THEN
        IF EXISTS (SELECT 1
                   FROM Reservas r
                   WHERE r.habitacionId = NEW.habitacionId
                     AND r.id <> NEW.id
                     AND r.estadoReserva <> 'cancelada'
                     AND r.fechaEntrada < NEW.fechaSalida
                     AND r.fechaSalida  > NEW.fechaEntrada) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.03: la habitación ya está reservada en alguna de esas noches.';
        END IF;
    END IF;
END$$

-- ---------- PRUEBAS R.N.03 ----------
-- (la reserva 2 ocupa la H-101 del 2026-12-20 al 2026-12-23)
-- [R.N.03-A] Alguna noche ya ocupada (la del 22 de diciembre).
-- ESPERADO: error R.N.03.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-22', '2026-12-25', 3, 1, 1, 1, 1);
-- ROLLBACK;
--
-- [R.N.03-B] Entrada el mismo día en que sale la otra mascota (23 de diciembre).
-- ESPERADO: reserva aceptada.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-23', '2026-12-26', 3, 1, 1, 1, 1);
-- SELECT id, fechaEntrada, fechaSalida, habitacionId FROM Reservas WHERE id = LAST_INSERT_ID();
-- ROLLBACK;
--
-- [R.N.03-C] Las reservas canceladas no cuentan: se cancela la reserva 2 y se repite la reserva de la prueba A.
-- ESPERADO: reserva aceptada.
-- START TRANSACTION;
-- UPDATE Reservas SET estadoReserva = 'cancelada' WHERE id = 2;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-22', '2026-12-25', 3, 1, 1, 1, 1);
-- SELECT id, estadoReserva, fechaEntrada, fechaSalida FROM Reservas WHERE habitacionId = 1;
-- ROLLBACK;


-- =====================================================================
-- R.N.04. Adoptante mayor de edad
-- =====================================================================

-- R.N.04: solo pueden presentar solicitud los clientes con 18 años o más
-- en la fecha de la solicitud (cumplir 18 ese mismo día es válido).
-- La fecha de nacimiento se toma de Clientes.
DROP TRIGGER IF EXISTS trg_rn04_adoptante_mayor_bi$$
CREATE TRIGGER trg_rn04_adoptante_mayor_bi
BEFORE INSERT ON SolicitudAdopcion
FOR EACH ROW
BEGIN
    DECLARE v_fechaNac DATE;

    SELECT fechaNacimiento INTO v_fechaNac
    FROM Clientes
    WHERE usuarioId = NEW.usuarioId
    LIMIT 1;

    IF v_fechaNac IS NULL OR TIMESTAMPDIFF(YEAR, v_fechaNac, NEW.fecha) < 18 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.04: solo pueden solicitar una adopción los clientes con 18 años o más.';
    END IF;
END$$

-- ---------- PRUEBAS R.N.04 ----------
-- (el cliente del usuario 6 nació el 2007-11-03)
-- [R.N.04-A] El 2025-11-02 tenía 17 años y 364 días.
-- ESPERADO: error R.N.04.
-- START TRANSACTION;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES ('2025-11-02', 'pendiente', 1, 6);
-- ROLLBACK;
--
-- [R.N.04-B] El 2025-11-03 cumple 18 años.
-- ESPERADO: solicitud aceptada.
-- START TRANSACTION;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES ('2025-11-03', 'pendiente', 1, 6);
-- SELECT id, fecha, estado FROM SolicitudAdopcion WHERE id = LAST_INSERT_ID();
-- ROLLBACK;


-- =====================================================================
-- R.N.05. Stock no negativo
-- =====================================================================

-- R.N.05 (1/3): una línea de venta no puede superar el stock disponible.
DROP TRIGGER IF EXISTS trg_rn05_stock_suficiente_bi$$
CREATE TRIGGER trg_rn05_stock_suficiente_bi
BEFORE INSERT ON LineaVenta
FOR EACH ROW
BEGIN
    DECLARE v_stock INT;

    SELECT stock INTO v_stock FROM Productos WHERE id = NEW.productoId;

    IF v_stock < NEW.cantidad THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.05: no hay stock suficiente para esa cantidad.';
    END IF;
END$$

-- R.N.05 (2/3): al venderse, se descuenta la cantidad del stock.
DROP TRIGGER IF EXISTS trg_rn05_descontar_stock_ai$$
CREATE TRIGGER trg_rn05_descontar_stock_ai
AFTER INSERT ON LineaVenta
FOR EACH ROW
BEGIN
    UPDATE Productos
    SET stock = stock - NEW.cantidad
    WHERE id = NEW.productoId;
END$$

-- R.N.05 (3/3): nunca se puede guardar un stock negativo (insert y update).
DROP TRIGGER IF EXISTS trg_rn05_stock_no_negativo_bi$$
CREATE TRIGGER trg_rn05_stock_no_negativo_bi
BEFORE INSERT ON Productos
FOR EACH ROW
BEGIN
    IF NEW.stock < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.05: el stock no puede ser negativo.';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_rn05_stock_no_negativo_bu$$
CREATE TRIGGER trg_rn05_stock_no_negativo_bu
BEFORE UPDATE ON Productos
FOR EACH ROW
BEGIN
    IF NEW.stock < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.05: el stock no puede ser negativo.';
    END IF;
END$$

-- ---------- PRUEBAS R.N.05 ----------
-- (producto 1 = Pienso Seco Adulto; producto 8 = Transportín)
-- [R.N.05-A] Vender más unidades que el stock.
-- ESPERADO: error R.N.05.
-- START TRANSACTION;
-- INSERT INTO LineaVenta (cantidad, precio, ventaId, productoId) VALUES (999, 39.00, 4, 8);
-- ROLLBACK;
--
-- [R.N.05-B] Vender 3 unidades del producto 1.
-- ESPERADO: stock_despues = stock_antes - 3.
-- START TRANSACTION;
-- SELECT stock AS stock_antes FROM Productos WHERE id = 1;
-- INSERT INTO LineaVenta (cantidad, precio, ventaId, productoId) VALUES (3, 34.50, 4, 1);
-- SELECT stock AS stock_despues FROM Productos WHERE id = 1;
-- ROLLBACK;
--
-- [R.N.05-C] Guardar un stock negativo.
-- ESPERADO: error R.N.05 en ambas sentencias.
-- START TRANSACTION;
-- UPDATE Productos SET stock = -1 WHERE id = 1;
-- INSERT INTO Productos (nombre, descripcion, precio, stock, categoriaId) VALUES ('Test', 'Test', 1.00, -5, 1);
-- ROLLBACK;


-- =====================================================================
-- R.N.06. Habitación adecuada a la mascota
-- =====================================================================

-- R.N.06 (1/2): el tipo de habitación debe admitir la especie y el tamaño del animal.
DROP TRIGGER IF EXISTS trg_rn06_habitacion_adecuada_bi$$
CREATE TRIGGER trg_rn06_habitacion_adecuada_bi
BEFORE INSERT ON Reservas
FOR EACH ROW
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM Animales a
        JOIN TipoHabitacionEspecie the
             ON the.especieId = a.especieId
            AND the.tipoHabitacionId = NEW.tipoHabitacionId
        JOIN TipoHabitacionTamano tht
             ON tht.tamano = a.tamano
            AND tht.tipoHabitacionId = NEW.tipoHabitacionId
        WHERE a.id = NEW.animalId
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'R.N.06: el tipo de habitación no admite la especie o el tamaño del animal.';
    END IF;
END$$

-- R.N.06 (2/2): misma comprobación al cambiar de animal o de tipo de habitación.
DROP TRIGGER IF EXISTS trg_rn06_habitacion_adecuada_bu$$
CREATE TRIGGER trg_rn06_habitacion_adecuada_bu
BEFORE UPDATE ON Reservas
FOR EACH ROW
BEGIN
    IF OLD.animalId <> NEW.animalId OR OLD.tipoHabitacionId <> NEW.tipoHabitacionId THEN
        IF NOT EXISTS (
            SELECT 1
            FROM Animales a
            JOIN TipoHabitacionEspecie the
                 ON the.especieId = a.especieId
                AND the.tipoHabitacionId = NEW.tipoHabitacionId
            JOIN TipoHabitacionTamano tht
                 ON tht.tamano = a.tamano
                AND tht.tipoHabitacionId = NEW.tipoHabitacionId
            WHERE a.id = NEW.animalId
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.06: el tipo de habitación no admite la especie o el tamaño del animal.';
        END IF;
    END IF;
END$$

-- ---------- PRUEBAS R.N.06 ----------
-- (tipo 1 = perros medianos/grandes; tipo 2 = gatos pequeños; tipo 3 = conejos pequeños)
-- [R.N.06-A] Un perro (Toby) en la habitación felina.
-- ESPERADO: error R.N.06.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 1, 2, 3);
-- ROLLBACK;
--
-- [R.N.06-B] Tamaño no admitido: Misu (gato, animal 2) pasa a 'grande' y el tipo 2 solo admite pequeños.
-- ESPERADO: error R.N.06.
-- START TRANSACTION;
-- UPDATE Animales SET tamano = 'grande' WHERE id = 2;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 2, 2, 3);
-- ROLLBACK;
--
-- [R.N.06-C] Tipo de habitación compatible: Misu (gato pequeño) en la habitación felina.
-- ESPERADO: reserva aceptada.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 2, 2, 3);
-- SELECT id, animalId, tipoHabitacionId FROM Reservas WHERE id = LAST_INSERT_ID();
-- ROLLBACK;


-- =====================================================================
-- R.N.07. Límite de solicitudes pendientes
-- =====================================================================

-- R.N.07 (1/2): un cliente no puede tener más de 2 solicitudes pendientes.
DROP TRIGGER IF EXISTS trg_rn07_limite_pendientes_bi$$
CREATE TRIGGER trg_rn07_limite_pendientes_bi
BEFORE INSERT ON SolicitudAdopcion
FOR EACH ROW
BEGIN
    DECLARE v_pendientes INT;

    IF NEW.estado = 'pendiente' THEN
        SELECT COUNT(*) INTO v_pendientes
        FROM SolicitudAdopcion
        WHERE usuarioId = NEW.usuarioId
          AND estado = 'pendiente';

        IF v_pendientes >= 2 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.07: el cliente ya tiene 2 solicitudes de adopción pendientes.';
        END IF;
    END IF;
END$$

-- R.N.07 (2/2): también al volver a dejar una solicitud en 'pendiente' (o cambiarla de usuario).
DROP TRIGGER IF EXISTS trg_rn07_limite_pendientes_bu$$
CREATE TRIGGER trg_rn07_limite_pendientes_bu
BEFORE UPDATE ON SolicitudAdopcion
FOR EACH ROW
BEGIN
    DECLARE v_pendientes INT;

    IF NEW.estado = 'pendiente'
       AND (OLD.estado <> 'pendiente' OR OLD.usuarioId <> NEW.usuarioId) THEN
        SELECT COUNT(*) INTO v_pendientes
        FROM SolicitudAdopcion
        WHERE usuarioId = NEW.usuarioId
          AND estado = 'pendiente'
          AND id <> NEW.id;

        IF v_pendientes >= 2 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.07: el cliente ya tiene 2 solicitudes de adopción pendientes.';
        END IF;
    END IF;
END$$

-- ---------- PRUEBAS R.N.07 ----------
-- (el usuario 5 ya tiene 1 solicitud pendiente: la 2)
-- [R.N.07-A] 2.ª pendiente aceptada y 3.ª rechazada.
-- ESPERADO: el 1.er INSERT funciona y el 2.º falla con error R.N.07.
-- START TRANSACTION;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES (CURDATE(), 'pendiente', 2, 5);
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES (CURDATE(), 'pendiente', 5, 5);
-- ROLLBACK;
--
-- [R.N.07-B] Si una solicitud se resuelve, puede presentar otra.
-- ESPERADO: el 2.º INSERT falla (R.N.07); tras resolver la solicitud 2, el último INSERT se acepta.
-- START TRANSACTION;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES (CURDATE(), 'pendiente', 2, 5);
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES (CURDATE(), 'pendiente', 5, 5);  -- error esperado
-- UPDATE SolicitudAdopcion SET estado = 'rechazada' WHERE id = 2;
-- INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId) VALUES (CURDATE(), 'pendiente', 5, 5);
-- SELECT id, estado FROM SolicitudAdopcion WHERE usuarioId = 5;
-- ROLLBACK;


-- =====================================================================
-- R.N.08. Cancelación de reservas
-- =====================================================================

-- R.N.08: al cancelar una reserva:
--   * una reserva en curso no puede cancelarse;
--   * si faltan >= 48 h para la entrada (00:00 del día de entrada) -> importe 0;
--   * si faltan menos -> se cobra la primera noche (tarifa del tipo de habitación).
-- Si no se informa fechaCancelacion se usa NOW().
DROP TRIGGER IF EXISTS trg_rn08_cancelacion_bu$$
CREATE TRIGGER trg_rn08_cancelacion_bu
BEFORE UPDATE ON Reservas
FOR EACH ROW
BEGIN
    DECLARE v_tarifa DECIMAL(10, 2);

    IF NEW.estadoReserva = 'cancelada' AND OLD.estadoReserva <> 'cancelada' THEN

        IF OLD.estadoReserva = 'en_curso' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'R.N.08: una reserva en curso no puede cancelarse.';
        END IF;

        SET NEW.fechaCancelacion = COALESCE(NEW.fechaCancelacion, NOW());

        SELECT tarifaPorNoche INTO v_tarifa
        FROM TipoHabitacion
        WHERE id = NEW.tipoHabitacionId;

        IF TIMESTAMPDIFF(HOUR, NEW.fechaCancelacion, NEW.fechaEntrada) >= 48 THEN
            SET NEW.importeCancelacion = 0.00;
        ELSE
            SET NEW.importeCancelacion = v_tarifa;
        END IF;
    END IF;
END$$

-- ---------- PRUEBAS R.N.08 ----------
-- (reserva 1: en curso; reserva 2: confirmada, entrada el 2026-12-20, tipo 1 a 28 €/noche)
-- [R.N.08-A] Cancelar con 72 horas de antelación.
-- ESPERADO: importeCancelacion = 0.00
-- START TRANSACTION;
-- UPDATE Reservas SET estadoReserva = 'cancelada', fechaCancelacion = '2026-12-17 00:00:00' WHERE id = 2;
-- SELECT id, estadoReserva, fechaCancelacion, importeCancelacion FROM Reservas WHERE id = 2;
-- ROLLBACK;
--
-- [R.N.08-B] Cancelar con 24 horas de antelación.
-- ESPERADO: importeCancelacion = 28.00 (una noche)
-- START TRANSACTION;
-- UPDATE Reservas SET estadoReserva = 'cancelada', fechaCancelacion = '2026-12-19 00:00:00' WHERE id = 2;
-- SELECT id, estadoReserva, fechaCancelacion, importeCancelacion FROM Reservas WHERE id = 2;
-- ROLLBACK;
--
-- [R.N.08-C] Cancelar una reserva en curso.
-- ESPERADO: error R.N.08.
-- START TRANSACTION;
-- UPDATE Reservas SET estadoReserva = 'cancelada' WHERE id = 1;
-- ROLLBACK;


-- =====================================================================
-- R.N.09. Seguimientos de adopción
-- =====================================================================

-- R.N.09: al formalizar una adopción se programan dos seguimientos,
-- a los 30 y a los 90 días de la fecha de adopción.
DROP TRIGGER IF EXISTS trg_rn09_seguimientos_ai$$
CREATE TRIGGER trg_rn09_seguimientos_ai
AFTER INSERT ON Adopcion
FOR EACH ROW
BEGIN
    INSERT INTO SeguimientoAdopcion
        (diasDesdeAdopcion, fechaPrevista, fechaRealizacion, resultado, observaciones, adopcionId, empleadoId)
    VALUES
        (30, DATE_ADD(NEW.fechaAdopcion, INTERVAL 30 DAY), NULL, 'pendiente', NULL, NEW.id, NULL),
        (90, DATE_ADD(NEW.fechaAdopcion, INTERVAL 90 DAY), NULL, 'pendiente', NULL, NEW.id, NULL);
END$$

-- ---------- PRUEBAS R.N.09 ----------
-- [R.N.09-A] Adopción formalizada el 1 de marzo de 2027 (solicitud 2 = Toby).
-- ESPERADO: exactamente 2 seguimientos, previstos el 2027-03-31 (30 días) y el 2027-05-30 (90 días).
-- START TRANSACTION;
-- INSERT INTO Adopcion (fechaAdopcion, numero, solicitudId) VALUES ('2027-03-01', 'ADP-2027-001', 2);
-- SELECT diasDesdeAdopcion, fechaPrevista
-- FROM SeguimientoAdopcion
-- WHERE adopcionId = (SELECT id FROM Adopcion WHERE numero = 'ADP-2027-001');
-- SELECT COUNT(*) AS total_seguimientos
-- FROM SeguimientoAdopcion
-- WHERE adopcionId = (SELECT id FROM Adopcion WHERE numero = 'ADP-2027-001');
-- ROLLBACK;


-- =====================================================================
-- R.N.10. Precio total de la reserva
-- precioTotal = numeroNoches * tarifaPorNoche + SUM(servicios contratados)
-- =====================================================================

-- R.N.10 (1/5): al crear la reserva se calcula precioTotal = noches * tarifa
-- (aún no hay servicios).
DROP TRIGGER IF EXISTS trg_rn10_precio_reserva_bi$$
CREATE TRIGGER trg_rn10_precio_reserva_bi
BEFORE INSERT ON Reservas
FOR EACH ROW
BEGIN
    DECLARE v_tarifa DECIMAL(10, 2);

    SELECT tarifaPorNoche INTO v_tarifa
    FROM TipoHabitacion
    WHERE id = NEW.tipoHabitacionId;

    SET NEW.precioTotal = NEW.numeroNoches * v_tarifa;
END$$

-- R.N.10 (2/5): si cambian las noches o el tipo de habitación se recalcula el total (incluye servicios).
DROP TRIGGER IF EXISTS trg_rn10_precio_reserva_bu$$
CREATE TRIGGER trg_rn10_precio_reserva_bu
BEFORE UPDATE ON Reservas
FOR EACH ROW
BEGIN
    DECLARE v_tarifa DECIMAL(10, 2);

    IF OLD.numeroNoches <> NEW.numeroNoches
       OR OLD.tipoHabitacionId <> NEW.tipoHabitacionId THEN

        SELECT tarifaPorNoche INTO v_tarifa
        FROM TipoHabitacion
        WHERE id = NEW.tipoHabitacionId;

        SET NEW.precioTotal  = NEW.numeroNoches * v_tarifa
                             + COALESCE((SELECT SUM(precio) FROM ServiciosContratados WHERE reservaId = NEW.id), 0);
    END IF;
END$$

-- R.N.10 (3/5): al añadir un servicio, el total se incrementa en su importe.
DROP TRIGGER IF EXISTS trg_rn10_precio_servicio_ai$$
CREATE TRIGGER trg_rn10_precio_servicio_ai
AFTER INSERT ON ServiciosContratados
FOR EACH ROW
BEGIN
    UPDATE Reservas r
    JOIN TipoHabitacion t ON t.id = r.tipoHabitacionId
    SET r.precioTotal = r.numeroNoches * t.tarifaPorNoche
                      + COALESCE((SELECT SUM(s.precio) FROM ServiciosContratados s WHERE s.reservaId = r.id), 0)
    WHERE r.id = NEW.reservaId;
END$$

-- R.N.10 (4/5): al modificar un servicio (importe o reserva) se recalcula el total.
DROP TRIGGER IF EXISTS trg_rn10_precio_servicio_au$$
CREATE TRIGGER trg_rn10_precio_servicio_au
AFTER UPDATE ON ServiciosContratados
FOR EACH ROW
BEGIN
    UPDATE Reservas r
    JOIN TipoHabitacion t ON t.id = r.tipoHabitacionId
    SET r.precioTotal = r.numeroNoches * t.tarifaPorNoche
                      + COALESCE((SELECT SUM(s.precio) FROM ServiciosContratados s WHERE s.reservaId = r.id), 0)
    WHERE r.id IN (NEW.reservaId, OLD.reservaId);
END$$

-- R.N.10 (5/5): al eliminar un servicio se recalcula el total.
DROP TRIGGER IF EXISTS trg_rn10_precio_servicio_ad$$
CREATE TRIGGER trg_rn10_precio_servicio_ad
AFTER DELETE ON ServiciosContratados
FOR EACH ROW
BEGIN
    UPDATE Reservas r
    JOIN TipoHabitacion t ON t.id = r.tipoHabitacionId
    SET r.precioTotal = r.numeroNoches * t.tarifaPorNoche
                      + COALESCE((SELECT SUM(s.precio) FROM ServiciosContratados s WHERE s.reservaId = r.id), 0)
    WHERE r.id = OLD.reservaId;
END$$

-- ---------- PRUEBAS R.N.10 ----------
-- (tipo 2 = habitación felina a 20 €/noche)
-- [R.N.10-A] 4 noches a 20 € + un servicio de 15 €.
-- ESPERADO: precioTotal = 80.00 al crear la reserva y 95.00 tras añadir el servicio.
-- START TRANSACTION;
-- INSERT INTO Reservas (fechaEntrada, fechaSalida, numeroNoches, clienteId, animalId, tipoHabitacionId, habitacionId)
-- VALUES ('2026-12-10', '2026-12-14', 4, 1, 2, 2, 3);
-- SET @reservaId = LAST_INSERT_ID();
-- SELECT precioTotal FROM Reservas WHERE id = @reservaId;
-- INSERT INTO ServiciosContratados (concepto, fecha, precio, reservaId) VALUES ('Baño', '2026-12-11', 15.00, @reservaId);
-- SELECT precioTotal FROM Reservas WHERE id = @reservaId;
-- ROLLBACK;
--
-- [R.N.10-B] Al añadir un servicio a una reserva existente (reserva 2), el total sube su importe.
-- ESPERADO: total_despues = total_antes + 15.00
-- START TRANSACTION;
-- SELECT precioTotal AS total_antes FROM Reservas WHERE id = 2;
-- INSERT INTO ServiciosContratados (concepto, fecha, precio, reservaId) VALUES ('Baño', '2026-12-21', 15.00, 2);
-- SELECT precioTotal AS total_despues FROM Reservas WHERE id = 2;
-- ROLLBACK;

DELIMITER ;
