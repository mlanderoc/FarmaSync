-- Sesión de cajero que despacha 2 unidades de tramadol con la receta 1 (saldo real: 2).
-- Variables: sesion (A/B), vid (id de venta), nivel (nivel de aislamiento)
BEGIN ISOLATION LEVEL :nivel;
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (:vid, 37000, 3, 6);
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (:vid, 4, 2, 18500, 1);
\echo [:sesion] despachó 2 unidades con la receta 1
SELECT pg_sleep(2) AS dormido \gset
COMMIT;
\echo [:sesion] terminó
