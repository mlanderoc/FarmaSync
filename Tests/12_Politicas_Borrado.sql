-- ============================================================================
-- 12_POLITICAS_BORRADO.sql — verificación de las 8 políticas CASCADE y las 15
-- RESTRICT del esquema (reproduce la "Tabla V" del planteamiento, actualizada
-- a los nombres y datos del esquema vigente). Cada prueba va en una transacción
-- que se DESHACE: la base queda intacta.
--   psql -d farmasync -f tests/12_Politicas_Borrado.sql      (base recién reconstruida)
-- ============================================================================
\set VERBOSITY terse

\echo '--- 1) Cliente recién creado, sin ventas ni recetas: se borra y el CASCADE se lleva su rol'
BEGIN;
INSERT INTO PERSONAS (nombre) VALUES ('Cliente de prueba') RETURNING id_persona AS pid \gset
INSERT INTO CLIENTES (id_persona) VALUES (:pid);
DELETE FROM PERSONAS WHERE id_persona = :pid;
SELECT count(*) AS filas_cliente_restantes FROM CLIENTES WHERE id_persona = :pid;          -- 0
ROLLBACK;

\echo '--- 1b) Cliente sin ventas pero CON recetas (id 10): RECHAZADO (RESTRICT en recetas_medicas.id_cliente)'
\echo '        (cambio respecto a la Entrega 2: esa FK se agregó después del PDF)'
BEGIN;
DELETE FROM PERSONAS WHERE id_persona = 10;
ROLLBACK;

\echo '--- 2) Persona que es empleado CON ventas (id 3): RECHAZADO (RESTRICT en ventas.id_empleado)'
BEGIN;
DELETE FROM PERSONAS WHERE id_persona = 3;
ROLLBACK;

\echo '--- 3) Empleado con pedidos (id 4): RECHAZADO'
BEGIN;
DELETE FROM EMPLEADOS WHERE id_persona = 4;
ROLLBACK;

\echo '--- 4) Producto nuevo sin lotes, pedidos ni recetas: se borra; el CASCADE se lleva sus especializaciones'
BEGIN;
INSERT INTO PRODUCTOS (referencia, nombre_comercial, precio) VALUES ('PRUEBA-1', 'Producto de prueba', 1000);
INSERT INTO MEDICAMENTOS (referencia_producto, principio_activo) VALUES ('PRUEBA-1', 'Principio de prueba');
INSERT INTO MEDICAMENTOS_CONTROLADOS (referencia_medicamento, dosis_max) VALUES ('PRUEBA-1', '10 mg/día');
DELETE FROM PRODUCTOS WHERE referencia = 'PRUEBA-1';
SELECT (SELECT count(*) FROM MEDICAMENTOS WHERE referencia_producto = 'PRUEBA-1') AS en_medicamentos,
       (SELECT count(*) FROM MEDICAMENTOS_CONTROLADOS WHERE referencia_medicamento = 'PRUEBA-1') AS en_controlados;  -- 0, 0
ROLLBACK;

\echo '--- 4b) Producto con receta (MED-C05): RECHAZADO (RESTRICT en recetas_medicas.referencia_producto)'
BEGIN;
DELETE FROM PRODUCTOS WHERE referencia = 'MED-C05';
ROLLBACK;

\echo '--- 5) Producto con lotes y pedidos (MED-L01): RECHAZADO'
BEGIN;
DELETE FROM PRODUCTOS WHERE referencia = 'MED-L01';
ROLLBACK;

\echo '--- 6) Proveedor sin pedidos ni lotes: se borra'
BEGIN;
DELETE FROM PROVEEDORES p WHERE NOT EXISTS (SELECT 1 FROM PEDIDOS WHERE nit_proveedor = p.nit)
                            AND NOT EXISTS (SELECT 1 FROM LOTES   WHERE nit_proveedor = p.nit);
ROLLBACK;

\echo '--- 7) Proveedor con pedidos (900123456-1): RECHAZADO'
BEGIN;
DELETE FROM PROVEEDORES WHERE nit = '900123456-1';
ROLLBACK;

\echo '--- 8) Lote ya vendido (id 1): RECHAZADO (trazabilidad sanitaria)'
BEGIN;
DELETE FROM LOTES WHERE id_lote = 1;
ROLLBACK;

\echo '--- 9) Venta: se borra y el CASCADE elimina sus líneas'
BEGIN;
DELETE FROM VENTAS WHERE id_venta = 1;
SELECT count(*) AS lineas_restantes FROM DETALLES_VENTAS WHERE id_venta = 1;                -- 0
ROLLBACK;

\echo '--- 10) Pedido cuyos lotes ya ingresaron (id 1): RECHAZADO (lotes.id_pedido es RESTRICT)'
BEGIN;
DELETE FROM PEDIDOS WHERE id_pedido = 1;
ROLLBACK;

\echo '--- 11) Pedido sin lotes (se prueba con uno sin lotes, si existe): CASCADE elimina sus líneas'
BEGIN;
DELETE FROM PEDIDOS p WHERE NOT EXISTS (SELECT 1 FROM LOTES WHERE id_pedido = p.id_pedido);
SELECT count(*) AS lineas_de_pedidos_sin_lotes
  FROM DETALLES_PEDIDOS d WHERE NOT EXISTS (SELECT 1 FROM PEDIDOS p WHERE p.id_pedido = d.id_pedido);  -- 0
ROLLBACK;

\echo '--- 12) Receta sin uso: se borra'
BEGIN;
DELETE FROM RECETAS_MEDICAS r WHERE NOT EXISTS (SELECT 1 FROM DETALLES_VENTAS WHERE id_receta = r.id_receta_medica);
ROLLBACK;

\echo '--- 13) Receta ya usada en una venta (id 1): RECHAZADA (respaldo legal)'
BEGIN;
DELETE FROM RECETAS_MEDICAS WHERE id_receta_medica = 1;
ROLLBACK;

\echo '--- Comprobación: la base quedó intacta ---'
SELECT (SELECT count(*) FROM PERSONAS) AS personas, (SELECT count(*) FROM VENTAS) AS ventas,
       (SELECT count(*) FROM PRODUCTOS) AS productos, (SELECT count(*) FROM PEDIDOS) AS pedidos;   -- 10, 5, 15, 5
