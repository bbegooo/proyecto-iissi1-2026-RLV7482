-- Codigo de consultas (RF - 10 consultas)

-- Consulta 1- R.F.01/ R.F.02: Catálogo y detalle por categoría:
SELECT p.id, p.nombre, p.descripcion, p.precio, p.stock, c.nombre AS categoria
FROM Productos p
JOIN CategoriaProductos c ON c.id=p.categoriaId
WHERE c.nombre = 'Alimentación'
ORDER BY p.precio ASC;
-- Se llama ejecutando directamente el SELECT

-- Consulta 2- R.F.03: Productos con menos unidades vendidas
SELECT p.id, p.nombre, COALESCE(SUM(lv.cantidad), 0) AS totalUnidadesVendidas
FROM Productosp
LEFT JOIN LineaVenta lv ON lv.productoId = p.id
GROUP BY p.id, p.nombre
ORDER BY totalUnidadesVendidas ASC, p.nombre ASC;
-- Se llama ejecutando directamente el SELECT

-- Consulta 3 R.F.04: Historial de compras y gasto por cliente (filtrando por gasto acumulado mayor a 30€)
SELECT u.id, u.nombre, u.apellidos,
  COUNT(v.id) AS numVentas
  SUM(v.total) AS gastoTotal
  AVG(v.total) AS ticketMedio
FROM Usuarios u
JOIN Clientes c ON c.usuarioId = u.id
JOIN Ventas ON v.usuarioId = u.id
GROUP BY u.id, u.nombre, u.apellidos
HAVING SUM(v.total) >= 30.00
ORDER BY gastoTotal DESC;
-- Se llama ejecutando directamente el SELECT

-- Consulta 4 R.F.05: Factutacion en un periodo con un máximo y un mínimo
SELECT COUNT(*) AS numventas,
  SUM(total) AS facturacionTotal,
  MAX(total) AS ventaMaxima
  MIN(total) AS ventaMinima
FROM Ventas
WHERE fechaHora BETWEEN '2026-10-01 00:00:00' AND '2026-10-31 23:59:59';
-- Se llama ejecutando directamente el SELECT

-- Consulta 5 R.F.06: Especies con más adopciones formalizadas
SELECT e.nombre AS especie, COUNT(a.id) AS totalAdopciones
FROM Especies e
JOIN ANimales an ON an.especieId = e.id
JOIN SolicitudAdopcion sa ON sa.animalId = an.id
JOIN Adopcion a ON a.solicitudId = sa.id
GROUP BY e.id, e.nombre
ORDER BY totalAdopciones DESC;
-- Se llama ejecutando directamente el SELECT


