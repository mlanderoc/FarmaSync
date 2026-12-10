-- ============================================================================
-- CONSULTAS CON JOIN (Entrega 3) — sobre la base recién reconstruida (01 y 02).
-- Cada consulta trae: la pregunta del negocio, el tipo de JOIN y qué filas
-- esperar y por qué (para poder explicarlas en la sustentación).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- C1 · JOIN de TRES tablas (LOTES, PRODUCTOS, PROVEEDORES)
-- Pregunta: ¿qué lotes hay, de qué producto son, quién los surtió y cuándo vencen?
-- Filas esperadas: 9 (una por lote). Todos los lotes tienen producto y proveedor
-- (FK NOT NULL), así que el INNER JOIN no pierde ninguno.
-- ----------------------------------------------------------------------------
SELECT l.codigo_lote, p.nombre_comercial, pr.nombre AS proveedor,
       l.cantidad_disponible, l.fecha_vencimiento
FROM LOTES l
JOIN PRODUCTOS   p  ON p.referencia = l.referencia_producto
JOIN PROVEEDORES pr ON pr.nit       = l.nit_proveedor
ORDER BY l.fecha_vencimiento;

-- ----------------------------------------------------------------------------
-- C2 · JOIN EXTERNO que conserva a los que no tienen ninguno (LEFT JOIN)
-- Pregunta: ¿cuántas compras y cuánto dinero acumula CADA cliente, incluidos
-- los que nunca han comprado?
-- Filas esperadas: 5 (todos los clientes). Camilo Núñez (cliente 10) sale con
-- 0 compras y total 0. Dos detalles que se preguntan:
--   * count(v.id_venta) y NO count(*): count(*) contaría 1 para quien no compró
--     (la fila "vacía" que fabrica el LEFT JOIN); count(columna) ignora los NULL.
--   * COALESCE convierte el SUM nulo (sin filas) en 0.
-- ----------------------------------------------------------------------------
SELECT pe.nombre AS cliente,
       count(v.id_venta)               AS compras,
       COALESCE(sum(v.valor_total), 0) AS total_comprado
FROM CLIENTES c
JOIN PERSONAS pe       ON pe.id_persona = c.id_persona
LEFT JOIN VENTAS v     ON v.id_cliente  = c.id_persona
GROUP BY pe.nombre
ORDER BY total_comprado DESC;

-- Variante "los que NO tienen": solo clientes sin ninguna compra (anti-join).
-- Filas esperadas: 1 (Camilo Núñez).
SELECT pe.nombre AS cliente_sin_compras
FROM CLIENTES c
JOIN PERSONAS pe   ON pe.id_persona = c.id_persona
LEFT JOIN VENTAS v ON v.id_cliente  = c.id_persona
WHERE v.id_venta IS NULL;

-- ----------------------------------------------------------------------------
-- C3 · Condición sobre la tabla de la DERECHA, puesta en el ON
-- Pregunta: ¿cuántos pedidos PENDIENTES tiene cada proveedor, incluidos los
-- que no tienen ninguno?
-- Filas esperadas: 5 (todos los proveedores). Solo "Distribuciones Salud Total"
-- tiene 1 pendiente; los demás, 0.
-- La condición p.estado = 'Pendiente' va en el ON: se aplica ANTES de unir y
-- los proveedores sin pendientes se conservan con 0. (Ver C3b.)
-- ----------------------------------------------------------------------------
SELECT pr.nombre AS proveedor, count(p.id_pedido) AS pedidos_pendientes
FROM PROVEEDORES pr
LEFT JOIN PEDIDOS p ON p.nit_proveedor = pr.nit
                   AND p.estado = 'Pendiente'
GROUP BY pr.nombre
ORDER BY pedidos_pendientes DESC, pr.nombre;

-- C3b · El MISMO filtro puesto en el WHERE: error clásico.
-- Filas esperadas: 1. El WHERE se aplica DESPUÉS del LEFT JOIN y descarta las
-- filas con p.estado NULL (los proveedores sin pedidos): el LEFT JOIN queda
-- convertido, en la práctica, en un INNER JOIN.
SELECT pr.nombre AS proveedor, count(p.id_pedido) AS pedidos_pendientes
FROM PROVEEDORES pr
LEFT JOIN PEDIDOS p ON p.nit_proveedor = pr.nit
WHERE p.estado = 'Pendiente'
GROUP BY pr.nombre;

-- ----------------------------------------------------------------------------
-- C4 · Varias tablas + externo + agregación: saldo de cada receta
-- Pregunta: ¿cuánto se prescribió, cuánto se despachó y cuánto queda de cada
-- receta, y cuáles no se han usado todavía?
-- Filas esperadas: 5 (una por receta; no se duplican porque se agrega por receta).
--   RM-10001 Tramadol:   3 prescritas, 1 despachada, saldo 2
--   RM-10002 Alprazolam: 4 prescritas, 2 despachadas, saldo 2
--   RM-10003..10005:     sin usar -> despachadas 0 (gracias al LEFT JOIN)
-- ----------------------------------------------------------------------------
SELECT r.registro_medico, pe.nombre AS paciente, pr.nombre_comercial AS medicamento,
       r.cantidad_prescrita,
       COALESCE(sum(dv.cantidad), 0)                      AS despachadas,
       r.cantidad_prescrita - COALESCE(sum(dv.cantidad), 0) AS saldo
FROM RECETAS_MEDICAS r
JOIN PERSONAS  pe ON pe.id_persona = r.id_cliente
JOIN PRODUCTOS pr ON pr.referencia = r.referencia_producto
LEFT JOIN DETALLES_VENTAS dv ON dv.id_receta = r.id_receta_medica
GROUP BY r.id_receta_medica, r.registro_medico, pe.nombre, pr.nombre_comercial, r.cantidad_prescrita
ORDER BY r.registro_medico;

-- ----------------------------------------------------------------------------
-- C5 · Dónde se inflan los totales: reunir antes de agregar
-- Pregunta: ¿cuánto vendió cada empleado?
-- Correcto (suma sobre VENTAS, sin reunir con las líneas):  Marta Ruiz 92.100 (26.800+18.500+38.300+8.500),
-- Carlos Pérez 30.400, y los demás 0.
-- Incorrecto (Marta Ruiz sale con 157.200): reunir con las líneas y sumar repite el total
-- de la venta una vez por línea y lo infla.
-- ----------------------------------------------------------------------------
-- Correcto
SELECT pe.nombre AS empleado, COALESCE(sum(v.valor_total), 0) AS vendido
FROM EMPLEADOS e
JOIN PERSONAS pe   ON pe.id_persona = e.id_persona
LEFT JOIN VENTAS v ON v.id_empleado = e.id_persona
GROUP BY pe.nombre ORDER BY vendido DESC;

-- Incorrecto (para mostrar el error en la sustentación)
SELECT pe.nombre AS empleado, COALESCE(sum(v.valor_total), 0) AS vendido_inflado
FROM EMPLEADOS e
JOIN PERSONAS pe   ON pe.id_persona = e.id_persona
LEFT JOIN VENTAS v ON v.id_empleado = e.id_persona
LEFT JOIN DETALLES_VENTAS dv ON dv.id_venta = v.id_venta
GROUP BY pe.nombre ORDER BY vendido_inflado DESC;
