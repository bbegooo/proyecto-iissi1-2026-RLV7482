-- =====================================================
-- FUNCIONES - My Little Pets Shop (MariaDB)
-- =====================================================

-- R.F.04 (Gasto total de compras de un cliente)
-- Recibe el id de Usuarios (Ventas.usuarioId apunta a Usuarios)
DELIMITER //
CREATE OR REPLACE FUNCTION fTotalComprasCliente(pUsuarioId INT)
RETURNS DECIMAL(10, 2)
READS SQL DATA
BEGIN
  DECLARE vTotal DECIMAL(10, 2);
  SELECT COALESCE(SUM(total), 0)
  INTO vTotal
  FROM Ventas
  WHERE usuarioId = pUsuarioId;
  RETURN vTotal;
END//
DELIMITER ;

-- Llamada:
-- SELECT u.nombre, u.apellidos, fTotalComprasCliente(u.id) AS totalGastado
-- FROM Usuarios u
-- JOIN Clientes c ON c.usuarioId = u.id;


-- R.F.08 (Adopciones realizadas por un cliente)
-- Recibe el id de Usuarios (SolicitudAdopcion.usuarioId apunta a Usuarios)
DELIMITER //
CREATE OR REPLACE FUNCTION fNumAdopcionesCliente(pUsuarioId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vAdopciones INT;
  SELECT COUNT(*)
  INTO vAdopciones
  FROM Adopcion a
  JOIN SolicitudAdopcion s ON s.id = a.solicitudId
  WHERE s.usuarioId = pUsuarioId
    AND s.estado = 'aprobada';
  RETURN vAdopciones;
END//
DELIMITER ;

-- Llamada:
-- SELECT u.id, u.nombre, fNumAdopcionesCliente(u.id) AS numAdopciones
-- FROM Usuarios u
-- JOIN Clientes c ON c.usuarioId = u.id;


-- R.F.12 (Reservas realizadas por un cliente)
-- Recibe el id de Clientes (Reservas.clienteId apunta a Clientes)
DELIMITER //
CREATE OR REPLACE FUNCTION fNumReservasCliente(pClienteId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vReservas INT;
  SELECT COUNT(*)
  INTO vReservas
  FROM Reservas
  WHERE clienteId = pClienteId
    AND estadoReserva <> 'cancelada';
  RETURN vReservas;
END//
DELIMITER ;

-- Llamada:
-- SELECT id, fNumReservasCliente(id) AS totalReservas
-- FROM Clientes;


-- R.F.15 (Incidencias de una estancia/reserva)
DELIMITER //
CREATE OR REPLACE FUNCTION fNumIncidenciasReserva(pReservaId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vTotal INT;
  SELECT COUNT(*)
  INTO vTotal
  FROM Incidencias
  WHERE reservaId = pReservaId;
  RETURN vTotal;
END//
DELIMITER ;

-- Llamada:
-- SELECT id, fNumIncidenciasReserva(id) AS totalIncidencias
-- FROM Reservas;


-- R.F.16 (Visitas/revisiones veterinarias de un animal)
DELIMITER //
CREATE OR REPLACE FUNCTION fVisitasVeterinariasAnimal(pAnimalId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vVisitas INT;
  SELECT COUNT(*)
  INTO vVisitas
  FROM RevisionesVeterinarias
  WHERE animalId = pAnimalId;
  RETURN vVisitas;
END//
DELIMITER ;

-- Llamada:
-- SELECT id, nombre, fVisitasVeterinariasAnimal(id) AS numVisitas
-- FROM Animales;


-- R.F.17 (Número de mascotas de cada cliente)
-- Recibe el id de Clientes (Animales.clienteId apunta a Clientes)
DELIMITER //
CREATE FUNCTION fNumMascotasCliente(pClienteId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vNum INT;
  SELECT COUNT(*)
  INTO vNum
  FROM Animales
  WHERE clienteId = pClienteId;
  RETURN vNum;
END//

DELIMITER ;

-- Llamada:
-- SELECT id, fNumMascotasCliente(id) AS numMascotas
-- FROM Clientes;


-- =====================================================
-- PROCEDIMIENTOS - My Little Pets Shop (MariaDB)
-- =====================================================

-- Procedimiento 1: Registrar una venta de un producto (RN.05. y R.I.06)
-- Crea la venta, su línea , descuenta el stock y fija el total.

DELIMITER //
CREATE PROCEDURE pRegistrarVenta(
	IN pUsuarioId INT,
	IN pMetodoPago VARCHAR(20), -- 'efectivo' o 'tarjeta'
	IN pProductoId INT,
	IN pCantidad INT,
	OUT pVentaId INT
)
BEGIN 
	DECLARE vPrecio DECIMAL(10,2);
	DECLARE vStock INT;
	
	DECLARE EXIT HANDLER FOR SQLEXCEPTION
	BEGIN 
		ROLLBACK;
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Error al registrar la venta';
	END;
	
	IF pCantidad IS NULL OR pCantidad <= 0 THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La cantidad debe de ser mayor a 0';
	END IF;
	
	START TRANSACTION;
	
	SELECT precio, stock
	INTO vPrecio, vStock
	FROM Productos
	WHERE id = pProductoId
	FOR UPDATE;
	
	IF vPrecio IS NULL THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El producto no existe';
	END IF;
	
	IF vStock < pCantidad THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Stock insuficiente para llevar la venta a cabo';
	END IF;
	
	INSERT INTO Ventas (fechaHora, total, metodoPago, usuarioId)
	VALUES (NOW(), vPrecio * pCantidad, pMetodoPago, pUsuarioId);
	
	SET pVentaId = LAST_INSERT_ID();
	
	INSERT INTO LineaVenta (cantidad, precio, ventaId, productoId)
	VALUES (pCantidad, vPrecio, pVentaId, pProductoId);
	
	UPDATE Productos
	SET stock = stock - pCantidad
	WHERE id = pProductoId;
	
	COMMIT;
END//

DELIMITER ;
-- Prueba de que Procedimiento 1 funciona:
-- SET @ventaId = 0;
-- CALL pRegistrarVenta(4, 'tarjeta', 2, 3, @ventaId);
-- SELECT @ventaId AS ventaId;

-- Para comprobar las tablas afectadas por este procedimiento;
-- SELECT * FROM Ventas WHERE id = @ventaId;
-- SELECT * FROM LineaVenta WHERE ventaId = @ventaId;
-- SELECT id, stock FROM productos WHERE id = 2;


-- Procedimiento 2: Presentar una solicitud de adopción (R.I.07)

DELIMITER //
CREATE OR REPLACE PROCEDURE pSolicitarAdopcion(
  IN  pUsuarioId   INT,
  IN  pAnimalId    INT,
  OUT pSolicitudId INT
)
BEGIN
  DECLARE vDisponibles INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Error al registrar la solicitud de adopcion';
  END;

  SET vDisponibles = (
    SELECT COUNT(*)
    FROM Animales
    WHERE id = pAnimalId AND estadoAnimal = 'en_refugio'
  );

  IF vDisponibles = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El animal no existe o no esta disponible para adopcion';
  END IF;

  START TRANSACTION;

  INSERT INTO SolicitudAdopcion (fecha, estado, animalId, usuarioId)
  VALUES (CURDATE(), 'pendiente', pAnimalId, pUsuarioId);

  SET pSolicitudId = LAST_INSERT_ID();

  COMMIT;
END//
DELIMITER ;
)

-- Prueba de que Procedimiento 2 funciona:
-- SET @solicitudId = 0;
-- CALL pSolicitarAdopcion(5, 1, @solicitudId);
-- SELECT @solicitudId AS solicitudId;

-- Para comprobar las tablas afectadas por este procedimiento;
-- SELECT * FROM SolicitudAdopcion WHERE id = @solicitudId;



-- Procedimiento 3: Formalizar una adopcion (RN.01 y RN.09)
DELIMITER //
CREATE PROCEDURE pFormalizarAdopcion(
  IN  pSolicitudId INT,
  OUT pAdopcionId  INT
)
BEGIN
  DECLARE vEstado       VARCHAR(20);
  DECLARE vAnimalId     INT;
  DECLARE vUsuarioId    INT;
  DECLARE vClienteId    INT;
  DECLARE vEstadoAnimal VARCHAR(20);
  DECLARE vFecha        DATE;

  -- 1. Validaciones previas (devuelven el mensaje exacto si fallan)
  SELECT estado, animalId, usuarioId
  INTO vEstado, vAnimalId, vUsuarioId
  FROM SolicitudAdopcion
  WHERE id = pSolicitudId;

  IF vEstado IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La solicitud no existe';
  END IF;

  IF vEstado <> 'aprobada' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo se pueden formalizar solicitudes aprobadas';
  END IF;

  SELECT id
  INTO vClienteId
  FROM Clientes
  WHERE usuarioId = vUsuarioId;

  IF vClienteId IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El solicitante no es un cliente registrado';
  END IF;

  SELECT estadoAnimal
  INTO vEstadoAnimal
  FROM Animales
  WHERE id = vAnimalId;

  IF vEstadoAnimal IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El animal no existe';
  END IF;

  IF vEstadoAnimal <> 'en_refugio' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El animal ya ha sido adoptado';
  END IF;

  -- 2. Escritura atómica en transacción
  BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
      ROLLBACK;
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error al formalizar la adopcion';
    END;

    START TRANSACTION;

    SET vFecha = CURDATE();

    INSERT INTO Adopcion (fechaAdopcion, numero, solicitudId)
    VALUES (
      vFecha,
      CONCAT('ADP-', YEAR(vFecha), '-', LPAD(pSolicitudId, 3, '0')),
      pSolicitudId
    );

    SET pAdopcionId = LAST_INSERT_ID();

    UPDATE Animales
    SET estadoAnimal = 'adoptado',
        clienteId    = vClienteId
    WHERE id = vAnimalId;

    -- Seguimientos a los 30 y 90 dias (RN.09)
    INSERT INTO SeguimientoAdopcion (diasDesdeAdopcion, fechaPrevista, resultado, adopcionId)
    VALUES
      (30, DATE_ADD(vFecha, INTERVAL 30 DAY), 'Pendiente', pAdopcionId),
      (90, DATE_ADD(vFecha, INTERVAL 90 DAY), 'Pendiente', pAdopcionId);

    -- Rechazar otras solicitudes pendientes del mismo animal
    UPDATE SolicitudAdopcion
    SET estado = 'rechazada'
    WHERE animalId = vAnimalId
      AND id <> pSolicitudId
      AND estado = 'pendiente';

    COMMIT;
  END;
END//

DELIMITER ;

-- Prueba de que Procedimiento 3 funciona:
-- Primero: Pasar la solicitud 3 (de Misu, animalId = 2) a 'aprobada'
-- UPDATE SolicitudAdopcion
-- SET estado = 'aprobada'
-- WHERE id = 3;
-- Después: Formalizar la adopción pasando animalId = 2
-- SET @adopcionId = 0;
-- CALL pFormalizarAdopcion(2, @adopcionId);
-- SELECT @adopcionId AS adopcionId;

-- Para comprobar las tablas afectadas por este procedimiento;
-- SELECT * FROM Adopcion WHERE id = @adopcionId;
-- SELECT * FROM SeguimientoAdopcion WHERE adopcionId = @adopcionId;
-- SELECT id, estadoAnimal, clienteId FROM Animales;
-- SELECT id, estado FROM SolicitudAdopcion;


-- Procedimiento 4: Crear una reserva de hotel (RN.10)
DELIMITER //
CREATE OR REPLACE PROCEDURE pCrearReserva(
  IN  pClienteId         INT,
  IN  pAnimalId          INT,
  IN  pTipoHabitacionId INT,
  IN  pHabitacionId      INT,
  IN  pFechaEntrada      DATE,
  IN  pFechaSalida       DATE,
  OUT pReservaId         INT
)
BEGIN
  DECLARE vNoches        INT;
  DECLARE vTarifa        DECIMAL(10, 2);
  DECLARE vMascotaOk     INT;
  DECLARE vHabitacionOk  INT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Error al crear la reserva';
  END;

  IF pFechaEntrada IS NULL OR pFechaSalida IS NULL OR pFechaSalida <= pFechaEntrada THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La fecha de salida debe ser posterior a la de entrada';
  END IF;

  START TRANSACTION;

  SET vMascotaOk = (
    SELECT COUNT(*)
    FROM Animales
    WHERE id = pAnimalId AND clienteId = pClienteId
  );

  IF vMascotaOk = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La mascota no pertenece al cliente';
  END IF;

  SET vTarifa = (
    SELECT tarifaPorNoche
    FROM TipoHabitacion
    WHERE id = pTipoHabitacionId
  );

  IF vTarifa IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El tipo de habitacion no existe';
  END IF;

  IF pHabitacionId IS NOT NULL THEN
    SET vHabitacionOk = (
      SELECT COUNT(*)
      FROM Habitaciones
      WHERE id = pHabitacionId AND tipoHabitacionId = pTipoHabitacionId
    );

    IF vHabitacionOk = 0 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'La habitacion no existe o no es del tipo indicado';
    END IF;

    -- Bloquea la fila de la habitacion para evitar reservas simultaneas conflictivas
    UPDATE Habitaciones
    SET id = id
    WHERE id = pHabitacionId;
  END IF;

  SET vNoches = DATEDIFF(pFechaSalida, pFechaEntrada);

  INSERT INTO Reservas (
    fechaEntrada, fechaSalida, precioTotal, numeroNoches,
    clienteId, animalId, tipoHabitacionId, habitacionId
  )
  VALUES (
    pFechaEntrada, pFechaSalida, vNoches * vTarifa, vNoches,
    pClienteId, pAnimalId, pTipoHabitacionId, pHabitacionId
  );

  SET pReservaId = LAST_INSERT_ID();

  COMMIT;
END//
DELIMITER ;

-- Prueba de que Procedimiento 4 funciona:
-- SET @reservaId = 0;
-- CALL pCrearReserva(2, 4, 3, 4, '2026-12-28', '2027-01-02', @reservaId);
-- SELECT @reservaId AS reservaId;

-- Ejemplo pasando habitacionId como NULL:
-- SET @reservaId = 0;
-- CALL pCrearReserva(2, 4, 3, NULL, '2026-12-28', '2027-01-02', @reservaId);
-- SELECT @reservaId AS reservaId;

-- Para comprobar las tablas afectadas por este procedimiento;
-- SELECT * FROM Reservas WHERE id = @reservaId;


-- Procedimiento 5: Cancelar una reserva (RN.08)
DELIMITER //
CREATE OR REPLACE PROCEDURE pCancelarReserva(
  IN  pReservaId INT,
  OUT pImporte   DECIMAL(10, 2)
)
BEGIN
  DECLARE vEstado  VARCHAR(20);
  DECLARE vEntrada DATE;
  DECLARE vTipoId  INT;
  DECLARE vTarifa  DECIMAL(10, 2);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Error al cancelar la reserva';
  END;

  START TRANSACTION;

  SELECT estadoReserva, fechaEntrada, tipoHabitacionId
  INTO vEstado, vEntrada, vTipoId
  FROM Reservas
  WHERE id = pReservaId
  FOR UPDATE;

  IF vEstado IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La reserva no existe';
  END IF;

  IF vEstado <> 'confirmada' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo se pueden cancelar reservas confirmadas';
  END IF;

  SET vTarifa = (
    SELECT tarifaPorNoche
    FROM TipoHabitacion
    WHERE id = vTipoId
  );

  IF TIMESTAMPDIFF(HOUR, NOW(), vEntrada) >= 48 THEN
    SET pImporte = 0.00;
  ELSE
    SET pImporte = vTarifa;
  END IF;

  UPDATE Reservas
  SET estadoReserva      = 'cancelada',
      fechaCancelacion   = NOW(),
      importeCancelacion = pImporte
  WHERE id = pReservaId;

  COMMIT;
END//
DELIMITER ;

-- Prueba de que Procedimiento 5 funciona:
-- SET @importe = 0.00;
-- CALL pCancelarReserva(2, @importe);
-- SELECT @importe AS importeCancelacion;

-- Para comprobar las tablas afectadas por este procedimiento;
-- SELECT id, estadoReserva, fechaCancelacion, importeCancelacion
-- FROM Reservas
-- WHERE id = 2;
