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
END//
DELIMITER ;

-- Llamada:
-- SELECT id, fNumMascotasCliente(id) AS numMascotas
-- FROM Clientes;


-- =====================================================
-- PROCEDIMIENTOS - My Little Pets Shop (MariaDB)
-- =====================================================

-- R.N.05 (Teniendo también en cuenta R.I.06)
-- Registrar una venta completa y descontar stock

