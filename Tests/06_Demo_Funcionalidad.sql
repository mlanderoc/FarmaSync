-- ============================================================================
-- 06_DEMO_FUNCIONALIDAD.sql  — guion de la demostración en vivo (Entrega 3)
-- Ejecutar sobre la base ya reconstruida (01..05), como dueño de la base:
--   psql -d farmasync -f tests/06_Demo_Funcionalidad.sql
-- Cada bloque imprime qué se está probando y qué se espera.
-- Los errores esperados NO detienen el script (no usa ON_ERROR_STOP).
-- ============================================================================
\set VERBOSITY terse
\pset null '(null)'

\echo
\echo '=== FUNCIÓN 1: fn_stock_disponible (lotes vencidos no cuentan) ==='
SELECT fn_stock_disponible('MED-L01') AS stock_acetaminofen,  -- esperado 192
       fn_stock_disponible('MED-C05') AS stock_zolpidem;      -- esperado 0 (sin lotes)

\echo
\echo '=== FUNCIÓN 2: fn_receta_saldo (receta 1: tramadol, 3 prescritas, 1 despachada) ==='
SELECT * FROM fn_receta_saldo(1);                             -- vigente, saldo 2
\echo '--- receta inexistente (error esperado) ---'
SELECT * FROM fn_receta_saldo(999);

\echo
\echo '=== TRIGGER 1 (validación): casos que deben ser RECHAZADOS ==='
-- Se prueban con inserciones directas, saltándose registrar_venta,
-- para demostrar que la base se defiende sola.
BEGIN;
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (900, 18500, 3, 6);

\echo '--- a) controlado SIN receta ---'
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (900, 4, 1, 18500, NULL);
ROLLBACK;

BEGIN;
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (901, 18500, 3, 7);
\echo '--- b) receta de OTRO cliente (receta 1 es del cliente 6; vende al 7) ---'
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (901, 4, 1, 18500, 1);
ROLLBACK;

BEGIN;
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (902, 15200, 3, 6);
\echo '--- c) receta de OTRO producto (receta 1 es tramadol; el lote 5 es alprazolam) ---'
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (902, 5, 1, 15200, 1);
ROLLBACK;

BEGIN;
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (903, 74000, 3, 6);
\echo '--- d) despachar MÁS de lo prescrito (saldo 2, se piden 3) ---'
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (903, 4, 3, 18500, 1);
ROLLBACK;

BEGIN;
\echo '--- e) receta VENCIDA: se simula una venta fechada 40 días después de emitida la receta 1 ---'
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente, fecha)
VALUES (904, 18500, 3, 6, now() + interval '25 days');   -- receta 1 emitida hace 16 días: 16+25 = 41 > 30
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (904, 4, 1, 18500, 1);
ROLLBACK;

BEGIN;
\echo '--- f) lote VENCIDO: venta fechada después del vencimiento del lote 6 (2026-12-31) ---'
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente, fecha)
VALUES (905, 21000, 3, 7, '2027-01-05 10:00');
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
VALUES (905, 6, 1, 21000, 3);
ROLLBACK;

\echo
\echo '=== TRIGGER 2 (auditoría): cambio de precio queda registrado ==='
BEGIN;
SET LOCAL app.usuario = 'sofia.diaz';
UPDATE PRODUCTOS SET precio = 9000 WHERE referencia = 'MED-L01';        -- cambia: se audita
UPDATE PRODUCTOS SET precio = 9000 WHERE referencia = 'MED-L01';        -- mismo valor: NO se audita
UPDATE PRODUCTOS SET presentacion = 'Caja x 100 tab.' WHERE referencia = 'MED-L01'; -- otra columna: NO se audita
SELECT referencia_producto, precio_anterior, precio_nuevo, usuario_app, fecha::date
  FROM AUDITORIA_PRECIOS ORDER BY id_auditoria;                         -- 1 fila
ROLLBACK;

\echo
\echo '=== PROCEDIMIENTOS que FALLAN con mensaje claro (comprueban lo que reciben) ==='
CALL registrar_venta(99, 6, '[{"referencia":"MED-L01","cantidad":1}]'::jsonb);   -- empleado inexistente
CALL registrar_venta(3, 99, '[{"referencia":"MED-L01","cantidad":1}]'::jsonb);   -- cliente inexistente
CALL registrar_venta(3, 6, '[{"referencia":"NO-EXISTE","cantidad":1}]'::jsonb);  -- producto inexistente
CALL recibir_mercancia(1, 'MED-L01', 1, 'L-X', CURRENT_DATE + 30, 4);            -- pedido ya recibido
CALL recibir_mercancia(4, 'MED-L04', 101, 'L-X', CURRENT_DATE + 30, 4);          -- más de lo pedido
CALL registrar_perdida(1, 1, 'Regalo', 4);                                       -- acción inválida

\echo
\echo '=== PROCEDIMIENTO TRANSACCIONAL: registrar_venta ==='
\echo '--- Estado inicial ---'
SELECT id_lote, referencia_producto, cantidad_disponible
  FROM LOTES WHERE id_lote IN (1, 4) ORDER BY id_lote;                  -- 192 y 59
SELECT count(*) AS ventas_antes FROM VENTAS;                            -- 5

\echo '--- 1) Venta correcta: 2 acetaminofén + 1 tramadol con receta 1 ---'
CALL registrar_venta(3, 6,
  '[{"referencia":"MED-L01","cantidad":2},
    {"referencia":"MED-C01","cantidad":1,"id_receta":1}]'::jsonb);   -- devuelve p_id_venta
SELECT id_venta, valor_total FROM VENTAS ORDER BY id_venta DESC LIMIT 1;   -- 17000+18500 = 35500
SELECT id_lote, cantidad_disponible FROM LOTES WHERE id_lote IN (1, 4) ORDER BY id_lote; -- 190 y 58
SELECT * FROM fn_receta_saldo(1);                                          -- despachadas 2, saldo 1

\echo '--- 2) Venta que FALLA a mitad: el 1.er ítem es válido, el 2.º pide más stock del que hay ---'
CALL registrar_venta(3, 6,
  '[{"referencia":"MED-L01","cantidad":5},
    {"referencia":"INS-02","cantidad":9999}]'::jsonb);
\echo '--- Verificación: NADA cambió (ni venta, ni detalles, ni stock del 1.er ítem) ---'
SELECT count(*) AS ventas_despues FROM VENTAS;                          -- 6 (solo la del paso 1)
SELECT id_lote, cantidad_disponible FROM LOTES WHERE id_lote = 1;       -- sigue 190

\echo '--- 3) Venta que viola la regla de receta (controlado sin receta) ---'
CALL registrar_venta(3, 6, '[{"referencia":"MED-C02","cantidad":1}]'::jsonb);
SELECT count(*) AS ventas_siguen_en FROM VENTAS;                        -- 6

\echo
\echo '=== SIN TRANSACCIÓN (lo que pasaría con sentencias sueltas, cada una con auto-commit) ==='
\echo 'Se vende 250 unidades de INS-03 (lote 9 tiene 200) con los mismos pasos, pero sueltos:'
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente) VALUES (950, 1875000, 3, 6);
INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario) VALUES (950, 9, 250, 7500);
UPDATE LOTES SET cantidad_disponible = cantidad_disponible - 250 WHERE id_lote = 9;   -- FALLA (CHECK >= 0)
\echo '--- Resultado: quedó una venta de 250 unidades "fantasma" y el stock NO se descontó ---'
SELECT v.id_venta, v.valor_total, dv.cantidad AS vendidas, l.cantidad_disponible AS stock_lote_9
  FROM VENTAS v JOIN DETALLES_VENTAS dv USING (id_venta) JOIN LOTES l USING (id_lote)
 WHERE v.id_venta = 950;
\echo '--- Limpieza de la demostración ---'
DELETE FROM VENTAS WHERE id_venta = 950;    -- el detalle se borra en cascada
