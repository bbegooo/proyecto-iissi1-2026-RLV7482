-- Codigo de consultas

-- Consulta 1- R.F.01/ R.F.02: Catálogo y detalle por categoría:
SELECT p.id, p.nombre, p.descripcion, p.precio, p.stock, c.nombre AS categoria
FROM Productos p
JOIN CategoriaProductos c ON c.id=p.categoriaId
WHERE c.nombre = 'Alimentación'
ORDER BY p.precio ASC;

-- Consulta 2- R.F.03: Productos con menos unidades vendidas
SELECT p.id, p.nombre, COALESCE(SUM(lv.cantidad), 0) AS totalUnidadesVendidas
FROM Productos p
LEFT JOIN LineaVenta lv ON lv.productoId = p.id
GROUP BY p.id, p.nombre
ORDER BY totalUnidadesVendidas ASC, p.nombre ASC;

-- Consulta 3 R.F.04: Historial de compras y gasto por cliente (filtrando por gasto acumulado mayor a 30€)
SELECT u.id, u.nombre, u.apellidos,
  COUNT(v.id) AS numVentas,
  SUM(v.total) AS gastoTotal,
  AVG(v.total) AS ticketMedio
FROM Usuarios u
JOIN Clientes c ON c.usuarioId = u.id
JOIN Ventas v ON v.usuarioId = u.id
GROUP BY u.id, u.nombre, u.apellidos
HAVING SUM(v.total) >= 30.00
ORDER BY gastoTotal DESC;

-- Consulta 4 R.F.05: Factutacion en un periodo con un máximo y un mínimo
SELECT COUNT(*) AS numventas,
  SUM(total) AS facturacionTotal,
  MAX(total) AS ventaMaxima,
  MIN(total) AS ventaMinima
FROM Ventas
WHERE fechaHora BETWEEN '2026-10-01 00:00:00' AND '2026-10-31 23:59:59';

-- Consulta 5 R.F.06: Especies con más adopciones formalizadas
SELECT e.nombre AS especie, COUNT(a.id) AS totalAdopciones
FROM Especies e
JOIN ANimales an ON an.especieId = e.id
JOIN SolicitudAdopcion sa ON sa.animalId = an.id
JOIN Adopcion a ON a.solicitudId = sa.id
GROUP BY e.id, e.nombre
ORDER BY totalAdopciones DESC;

-- Consulta 6 R.F.07: Historial sanitario de un animal (Vacunas y Revisiones):
SELECT 'Vacuna' AS tipo, V.nombre AS detalle, VC.fechaAdministracion AS fecha,
       VC.fechaCaducidad, NULL AS observaciones,
       U.nombre AS veterinario, U.apellidos
FROM Vacunaciones VC
JOIN Vacunas V ON VC.vacunaId = V.id
JOIN Empleados E ON VC.empleadoId = E.id
JOIN Usuarios U ON E.usuarioId = U.id
WHERE VC.animalId = 1
UNION ALL
SELECT 'Revisión' AS tipo, R.resultadoRevision AS detalle, R.fecha AS fecha,
       NULL AS fechaCaducidad, R.observaciones,
       U.nombre AS veterinario, U.apellidos
FROM RevisionesVeterinarias R
JOIN Empleados E ON R.empleadoId = E.id
JOIN Usuarios U ON E.usuarioId = U.id
WHERE R.animalId = 1
ORDER BY fecha DESC;

-- Consulta 7: R.F.08. Cliente que ha realizado más adopciones:
SELECT C.id AS clienteId, U.nombre, U.apellidos, COUNT(*) AS numAdopciones
FROM Clientes C
JOIN Usuarios U ON C.usuarioId = U.id
JOIN SolicitudAdopcion S ON S.usuarioId = U.id
JOIN Adopcion AD ON AD.solicitudId = S.id
GROUP BY C.id, U.nombre, U.apellidos
ORDER BY numAdopciones DESC
LIMIT 1;

-- Consulta 8: R.F.09. Especies que menos se adaptan a la adopción
-- (especie con más seguimientos realizados con resultado desfavorable) :
SELECT ES.id AS especieId, ES.nombre AS especie, COUNT(*) AS seguimientosDesfavorables
FROM SeguimientoAdopcion SG
JOIN Adopcion AD ON SG.adopcionId = AD.id
JOIN SolicitudAdopcion S ON AD.solicitudId = S.id
JOIN Animales A ON S.animalId = A.id
JOIN Especies ES ON A.especieId = ES.id
WHERE SG.fechaRealizacion IS NOT NULL
  AND SG.resultado = 'desfavorable'
GROUP BY ES.id, ES.nombre
ORDER BY seguimientosDesfavorables DESC
LIMIT 1;

-- Consulta 9 : R.F.10. Habitaciones libres entre dos fechas para un animal
-- (animal 1, entrada 2026-12-15, salida 2026-12-20) 
SELECT H.id AS habitacionId, H.numero, T.nombre AS tipoHabitacion, T.tarifaPorNoche
FROM Habitaciones H
JOIN TipoHabitacion T ON H.tipoHabitacionId = T.id
JOIN TipoHabitacionEspecie TE ON TE.tipoHabitacionId = T.id /* filtra por especie */
JOIN TipoHabitacionTamano TT ON TT.tipoHabitacionId = T.id /* filtra por tamano */
JOIN Animales A ON A.especieId = TE.especieId AND A.tamano = TT.tamano
WHERE A.id = 1
AND NOT EXISTS (
    SELECT * FROM Reservas R
    WHERE R.habitacionId = H.id
      AND R.estadoReserva IN ('confirmada', 'en_curso')
      AND R.fechaEntrada < '2026-12-20'
      AND R.fechaSalida > '2026-12-15'
);

-- Consulta 10 : R.F.11. Tarifas del hotel 
-- (precio por noche de cada tipo de habitación y de los servicios adicionales)
SELECT 'Habitación' AS tipo, nombre AS concepto, tarifaPorNoche AS precio
FROM TipoHabitacion
UNION
SELECT 'Servicio' AS tipo, concepto, precio
FROM ServiciosContratados
WHERE concepto IS NOT NULL
ORDER BY tipo, precio;

-- Consulta 11: R.F.12. Cliente que más reservas ha hecho y su número 
SELECT C.id AS clienteId, U.nombre, U.apellidos, COUNT(*) AS numReservas
FROM Reservas R
JOIN Clientes C ON R.clienteId = C.id
JOIN Usuarios U ON C.usuarioId = U.id
WHERE NOT R.estadoReserva = 'cancelada'
GROUP BY C.id, U.nombre, U.apellidos
ORDER BY numReservas DESC
LIMIT 1;

-- Consulta 12: R.F.13. Listar las entradas y salidas del dia
SELECT a.nombre, u.nombre, r.fechaEntrada, r.fechaSalida
FROM reservas r
JOIN animales a ON r.animalId=a.id
LEFT JOIN clientes c ON a.clienteId=c.id
LEFT JOIN usuarios u ON c.usuarioId=u.id
WHERE r.fechaEntrada = CURDATE() OR r.fechaSalida= CURDATE();

-- Consulta 13: R.F.14. Calcular la ocupacion total del hotel en el momento
SELECT COUNT(DISTINCT r.habitacionId) * 100 / COUNT(DISTINCT h.id) AS porcentajeOcupacion
FROM habitaciones h
LEFT JOIN reservas r 
	ON r.habitacionId= h.id 
	AND CURDATE() BETWEEN r.fechaEntrada AND r.fechaSalida;

-- Consulta 14: R.F.15. Listar las incidencias de una instancia
SELECT i.*
FROM incidencias i
JOIN reservas r ON i.reservaId = r.id
JOIN animales a ON r.animalId = a.id; 

-- Consulta 15: R.F.16. Calcular el animal con más visitas al hospital y su número
SELECT a.nombre, a.id, COUNT(r.id) AS visitas
FROM animales a
JOIN revisionesveterinarias r ON a.id = r.animalId
GROUP BY a.id, a.nombre
ORDER BY visitas DESC
LIMIT 1;

-- Consulta 16: R.F.17. Calcular el numero de mascotas de cada cliente 
SELECT c.id, COUNT(a.id) AS numMascotas
FROM clientes c
LEFT JOIN animales a ON a.clienteId= c.id
GROUP BY c.id
;

-- Consulta 17: R.F.18. Listar las vacunas proximas a caducar
SELECT vacunas.id, vacunas.nombre
FROM vacunas
JOIN vacunaciones ON vacunas.id=vacunaciones.vacunaId
WHERE vacunaciones.fechaCaducidad BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 30 DAY)
;

