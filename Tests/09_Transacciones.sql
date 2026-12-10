-- ============================================================================
-- 09_TRANSACCIONES.sql — guion de tres transacciones (+ una de bonificación)
-- Ejecutar sobre la base recién reconstruida (01..05), como dueño de la base:
--   psql -d farmasync -f tests/09_Transacciones.sql
-- Sin ON_ERROR_STOP: los errores esperados no detienen el guion.
-- ============================================================================
\set VERBOSITY terse
\pset null '(null)'

\echo '=== ESTADO INICIAL ==='
SELECT (SELECT count(*) FROM VENTAS)                              AS ventas,
       (SELECT cantidad_disponible FROM LOTES WHERE id_lote = 1)  AS stock_lote_1,
       (SELECT count(*) FROM LOTES)                               AS lotes,
       (SELECT count(*) FROM PERDIDAS)                            AS perdidas;
-- esperado: 5 ventas, stock 192, 9 lotes, 5 pérdidas

-- ----------------------------------------------------------------------------
-- TRANSACCIÓN 1 — CONFIRMA (COMMIT)
-- Todo lo hecho queda permanente y visible para las demás sesiones.
-- ----------------------------------------------------------------------------
\echo
\echo '=== T1: COMMIT — vender 2 unidades de acetaminofén ==='
BEGIN;
CALL registrar_venta(3, 6, '[{"referencia":"MED-L01","cantidad":2}]'::jsonb);
COMMIT;
SELECT (SELECT count(*) FROM VENTAS) AS ventas,
       (SELECT cantidad_disponible FROM LOTES WHERE id_lote = 1) AS stock_lote_1;
-- esperado: 6 ventas, stock 190  -> QUEDÓ

-- ----------------------------------------------------------------------------
-- TRANSACCIÓN 2 — SE DESHACE (ROLLBACK)
-- Dentro de la transacción los cambios se ven; al deshacerla, desaparecen todos.
-- ----------------------------------------------------------------------------
\echo
\echo '=== T2: ROLLBACK — vender 3 unidades y arrepentirse ==='
BEGIN;
CALL registrar_venta(3, 6, '[{"referencia":"MED-L01","cantidad":3}]'::jsonb);
\echo '--- dentro de T2 (se ve el efecto) ---'
SELECT (SELECT count(*) FROM VENTAS) AS ventas,
       (SELECT cantidad_disponible FROM LOTES WHERE id_lote = 1) AS stock_lote_1;   -- 7 y 187
ROLLBACK;
\echo '--- después del ROLLBACK (no queda nada) ---'
SELECT (SELECT count(*) FROM VENTAS) AS ventas,
       (SELECT cantidad_disponible FROM LOTES WHERE id_lote = 1) AS stock_lote_1;   -- 6 y 190
-- Nota: la secuencia (identity) NO se revierte: el próximo id_venta saltará un número.

-- ----------------------------------------------------------------------------
-- TRANSACCIÓN 3 — ROLLBACK TO SAVEPOINT
--   A: recibir mercancía del pedido 4            (se conserva)
--   [SAVEPOINT]
--   B: destruir 1 unidad del lote 1              (se deshace)
--      sentencia que FALLA (pérdida de 99999)    -> la transacción queda "abortada"
--   ROLLBACK TO SAVEPOINT                        -> vuelve al punto tras A
--   C: registrar otra pérdida                    (se conserva)
--   COMMIT                                       -> quedan A y C, no B
-- ----------------------------------------------------------------------------
\echo
\echo '=== T3: ROLLBACK TO SAVEPOINT ==='
BEGIN;
CALL recibir_mercancia(4, 'MED-L04', 60, 'L-2026-010', CURRENT_DATE + 365, 4);   -- A
SAVEPOINT despues_de_recibir;
CALL registrar_perdida(1, 1, 'Destruccion', 4);                                  -- B
\echo '--- sentencia que falla (el lote 1 no tiene 99999 unidades) ---'
CALL registrar_perdida(1, 99999, 'Donacion', 4);
\echo '--- la transacción quedó abortada: cualquier sentencia se ignora ---'
SELECT 1;
ROLLBACK TO SAVEPOINT despues_de_recibir;                                        -- deshace B y el error
\echo '--- tras ROLLBACK TO SAVEPOINT la transacción vuelve a ser utilizable ---'
CALL registrar_perdida(2, 1, 'Otra', 4);                                         -- C
COMMIT;
SELECT (SELECT count(*) FROM LOTES)                                AS lotes,           -- 10 (A quedó)
       (SELECT cantidad_disponible FROM LOTES WHERE id_lote = 1)   AS stock_lote_1,    -- 190 (B no quedó)
       (SELECT count(*) FROM PERDIDAS WHERE accion = 'Destruccion' AND id_lote = 1 AND id_perdida > 5) AS destruccion_B, -- 0
       (SELECT count(*) FROM PERDIDAS WHERE accion = 'Otra')       AS perdida_C;       -- 1
SELECT estado FROM PEDIDOS WHERE id_pedido = 4;                                   -- Parcial (A quedó)

-- ----------------------------------------------------------------------------
-- BONIFICACIÓN — qué pasa si una sentencia falla SIN savepoint
-- PostgreSQL no permite "seguir y confirmar lo bueno": la transacción completa
-- queda abortada y el COMMIT se comporta como ROLLBACK.
-- ----------------------------------------------------------------------------
\echo
\echo '=== T4: falla sin savepoint; el COMMIT final equivale a ROLLBACK ==='
BEGIN;
CALL registrar_perdida(3, 1, 'Destruccion', 4);       -- esta iba bien...
CALL registrar_perdida(3, 99999, 'Donacion', 4);      -- ...esta falla
COMMIT;                                               -- imprime ROLLBACK
SELECT count(*) AS destrucciones_lote_3 FROM PERDIDAS WHERE id_lote = 3;   -- 0: la primera tampoco quedó
