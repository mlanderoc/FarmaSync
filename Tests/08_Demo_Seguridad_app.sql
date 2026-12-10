-- 08_DEMO_SEGURIDAD_app.sql — se ejecuta conectado COMO app_farmasync
--   PGPASSWORD="$APP_DB_PASSWORD" psql -h localhost -U app_farmasync -d farmasync -f tests/08_Demo_Seguridad_app.sql
\echo '--- leer datos maestros (OK) ---'
SELECT count(*) AS personas FROM personas;
\echo '--- borrar una venta (debe fallar: el historial no se borra) ---'
DELETE FROM ventas WHERE id_venta = 1;
\echo '--- alterar el precio de una línea vendida (debe fallar) ---'
UPDATE detalles_ventas SET precio_unitario = 1;
\echo '--- leer la bitácora de precios (debe fallar) ---'
SELECT * FROM auditoria_precios;
\echo '--- cambiar un precio (OK) y la bitácora lo registra igual, vía trigger SECURITY DEFINER ---'
SET app.usuario = 'sofia.diaz';
UPDATE productos SET precio = precio + 100 WHERE referencia = 'MED-L02';
\echo '--- registrar una venta por procedimiento (OK) ---'
CALL registrar_venta(3, 8, '[{"referencia":"INS-01","cantidad":3}]'::jsonb);
\echo '--- recibir mercancía y registrar una pérdida por procedimiento (OK) ---'
CALL recibir_mercancia(4, 'MED-L04', 10, 'L-SEG-01', CURRENT_DATE + 365, 4);
CALL registrar_perdida(7, 1, 'Destruccion', 4);
\echo '--- invocar a mano una función de trigger (debe fallar) ---'
SELECT fn_trg_auditar_precio();
