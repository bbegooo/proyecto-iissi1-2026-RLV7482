-- R.F.04 (Consultar el historial y gasto de compras de un cliente)

DELIMITER //
CREATE OR REPLACE FUNCTION fTotalComprasCliente(pUsuarioId INT)
RETURNS DOUBLE
READS SQL DATA
BEGIN
  DECLARE vTotal Double;
  SELECT COALESCE(SUM(total), 0)
  INTO vTotal
  FROM Ventas
  WHERE usuarioId = pUsuarioId;
  RETURN vTotal;
END//
DELIMITER ;

-- Para llamar la funcion de R.F.04
-- SELECT u.nombre, u.apellidos, fTotalComprasCliente(u.id) AS totalGastado
-- FROM Usuario u
-- JOIN Clientes c ON c.usuarioId = u.id;

-- R.F.08(Adopciones realizadas por un cliente)

DELIMITER //
CREATE OR REPLACE FUNCTION fAdoptantesClientes(pUsuarioId INT)
RETURNS INT
READS SQL DATA
BEGIN 
  DECLARE vAdopciones INT;
  SELECT COUNT(*)
  INTO vAdopciones
  FROM Adopcion a
  JOIN SolicitudAdopcion s On s.id = a.solicitudId
  WHERE s.usuarioId = pUsuarioId;
  RETURN vAdopciones;
END //
DELIMITER ;

-- Para llamar a la funcion R.F.08 
-- SELECT id, nombre, fAdopcionCliente(id) AS numAdopciones
-- FROM Usuarios;

-- R.F.12 (reservas realizadas por un cliente)

DELIMITER //
CREATE OR REPLACE FUNCTION fNumReservasCliente(pCliente(pClienteId INT)
RETURN INT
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

-- Para llamar a la funcion de R.F.12
-- SELECT id, fNumReservasCliente(id) AS totalReservas
-- FROM Clientes;

-- R.F.15 (incidencias de estancia/reserva)

DELIMITER //
CREATE OR REPLACE FUNCTION fNumIncidenciasReserva(pReservaId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLATE vTotal INT;
  SELECT COUNT(*)
  INTO vTotal
  FROM Incidencias
  WHERE reservaId = pReservaId;
  RETURN vTotal;
END//
DELIMITER ;

-- Para llamar a la funcion R.F.15
-- SELECT id, fNumIncidenciasReservada(id) AS totalIncidencias
--FROM Reservas;

-- R.F.16 (Visitas/ revisiones de un animal)

DELIMITER //
CREATE OR REPLACE FUNCTION fVistasVeterinariasAnimal(pAnimalId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vVisitas INT;
  SELECT COUNT(*)
  INTO vVisitas
  FROM RevisionesVeterinarias
  WHERE animalId = pAnimalId
  RETURN vVisitas;
END//
DELIMITER;

-- Para llamar a la funcion de R.F.16 
-- SELECT id, nombre, fVisitasVeterinariasAnimal AS numVisitas
-- FROM Animales;


-- R.F.17 (Número de mascotas de casa cliente)

DELIMITER //
CREATE OR REPLACE FUNCTION fNumMascotasCliente(pClienteId INT)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE vNum INT;
  SELECT COUNT(*)
  INTO vNum
  FROM Animales
  WHERE clienteId = pClienteId;
  RETURN vNum;
END //
DELIMITER ;



--- PROCEDIMIENTOS

-- Insertar un nuevo Usuario
DELIMITER //

CREATE OR REPLACE PROCEDURE pInsertarUsuario (
    IN i INT, 
    IN n VARCHAR(255), 
    IN a VARCHAR(255), 
    IN d VARCHAR(255), 
    IN t VARCHAR(255), 
    IN e VARCHAR(255)
)
BEGIN
INSERT INTO usuarios (id, nombre, apellidos, dni, telefono , email) VALUES (i, n, a, d, t, e);
END//
DELIMITER ;

--- CALL pInsertarUsuario(NULL, 'Mar', 'Lopez Requena', '28389123D', '+34829348', 'marestoyharta@gmail.com');


-- Insertar un nuevo Cliente
DELIMITER //

CREATE OR REPLACE PROCEDURE pInsertarCliente (
    IN i INT, 
    IN f DATE,
    IN u INT
)
BEGIN
INSERT INTO clientes (id, fechaNacimiento, usuarioId) VALUES (i, f, u);
END//


--- TRIGGERS

DELIMITER //
-- Comprueba que la fecha de nacimiento del cliente no puede ser null
CREATE OR REPLACE TRIGGER
tFechaNacCLienteNotNull
BEFORE UPDATE ON clientes FOR EACH ROW
BEGIN
IF (new.fechaNacimiento IS NULL) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT =
'La fecha de nacimiento no puede estar vacía';
END IF;
END //
DELIMITER ;
DELIMITER ;

--- CALL pInsertarCliente(NULL, '2026-11-12', 1);

-- Para llamar a la funcion de R.F.17
-- SELECT id, clienteId, nombre, fNumMascotasCliente(clienteId) AS numMascotas
-- FROM Animales
-- WHERE clienteId IS NOT NULL;
