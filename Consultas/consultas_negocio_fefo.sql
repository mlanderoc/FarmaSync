-- ============================================================================
-- PREGUNTAS DE NEGOCIO DE FARMASYNC (Entrega 1, sección V.B) respondidas en SQL.
-- Cada consulta repite la pregunta tal como la planteó el grupo y declara los
-- supuestos de la Tabla I del planteamiento que usa.
-- Ejecutar sobre la base recién reconstruida (01 y 02).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- N1 · "¿Qué lotes de un producto específico están disponibles en inventario
--       actualmente, ordenados estrictamente por su fecha de vencimiento?"
-- Producto de ejemplo: MED-L01. Es el orden FEFO: arriba, el que debe salir primero.
-- Los lotes vencidos o sin stock no se ofrecen.
-- ----------------------------------------------------------------------------
SELECT l.codigo_lote, l.cantidad_disponible, l.fecha_vencimiento,
       (l.fecha_vencimiento - CURRENT_DATE) AS dias_restantes
FROM LOTES l
WHERE l.referencia_producto = 'MED-L01'
  AND l.cantidad_disponible > 0
  AND l.fecha_vencimiento >= CURRENT_DATE
ORDER BY l.fecha_vencimiento, l.id_lote;

-- ----------------------------------------------------------------------------
-- N2 · "¿Qué productos poseen lotes cuya fecha de expiración se cumplirá en los
--       próximos N días?"
-- Supuesto (Tabla I): "próximo a vencer" = 90 días o menos; la ventana es configurable.
-- ----------------------------------------------------------------------------
SELECT * FROM fn_lotes_por_vencer(90);        -- ventana por defecto
SELECT * FROM fn_lotes_por_vencer(30);        -- ventana más estricta

-- ----------------------------------------------------------------------------
-- N3 · "¿Cuál fue el valor total de las pérdidas económicas por caducidad en el
--       último trimestre y qué proveedor suministró dichos productos?"
-- "Último trimestre" = últimos 3 meses. "Por caducidad": el esquema no tiene una acción
-- 'Caducidad'; se toman las pérdidas que retiran unidades por vencimiento o daño
-- (Destruccion, Devolucion al proveedor, Otra) y se excluyen rebajas y donaciones. OJO: el planteamiento dice valorar la
-- merma al COSTO de adquisición, pero el esquema no guarda costo: valor_perdido
-- = cantidad x PRECIO DE VENTA. Mientras no exista una columna de costo, el
-- valor es una cota superior. (Ver DOCUMENTACION_FINAL, límites.)
-- LEFT JOIN desde PROVEEDORES para listar también a los que no causaron pérdidas.
-- ----------------------------------------------------------------------------
SELECT pr.nombre AS proveedor,
       count(pd.id_perdida)               AS eventos,
       COALESCE(sum(pd.cantidad_perdida), 0) AS unidades,
       COALESCE(sum(pd.valor_perdido), 0)    AS valor_perdido
FROM PROVEEDORES pr
LEFT JOIN LOTES l     ON l.nit_proveedor = pr.nit
LEFT JOIN PERDIDAS pd ON pd.id_lote = l.id_lote
                     AND pd.fecha >= now() - interval '3 months'
                     AND pd.accion IN ('Destruccion', 'Devolucion al proveedor', 'Otra')
GROUP BY pr.nombre
ORDER BY valor_perdido DESC, pr.nombre;
-- El filtro de fecha y de acción va en el ON: si fuera WHERE, los proveedores sin
-- pérdidas desaparecerían (mismo caso que C3 en consultas_join.sql).

-- Total del trimestre (una sola cifra)
SELECT COALESCE(sum(valor_perdido), 0) AS perdida_total_trimestre
FROM PERDIDAS
WHERE fecha >= now() - interval '3 months'
  AND accion IN ('Destruccion', 'Devolucion al proveedor', 'Otra');

-- ----------------------------------------------------------------------------
-- N4 · "¿Cuáles productos presentan una rotación lenta (baja venta frente al
--       volumen adquirido) y deben ser restringidos en próximas órdenes?"
-- Supuesto (Tabla I): rotación lenta = ventas marginales frente al stock adquirido.
-- Se define "adquirido" = vendido + retirado por pérdidas + lo que aún hay en
-- bodega (las unidades solo cambian entre esos tres estados), y rotación =
-- vendido / adquirido. Umbral de ejemplo: menos del 25 %.
-- Dos agregaciones independientes en subconsultas: reunir ventas y lotes en un
-- solo JOIN multiplicaría filas e inflaría las sumas.
-- ----------------------------------------------------------------------------
SELECT p.referencia, p.nombre_comercial,
       COALESCE(v.vendido, 0)    AS vendido,
       COALESCE(s.en_bodega, 0)  AS en_bodega,
       COALESCE(s.retirado, 0)   AS retirado,
       round(100.0 * COALESCE(v.vendido, 0)
             / NULLIF(COALESCE(v.vendido, 0) + COALESCE(s.en_bodega, 0) + COALESCE(s.retirado, 0), 0), 1)
                                 AS rotacion_pct
FROM PRODUCTOS p
LEFT JOIN (SELECT l.referencia_producto AS referencia, sum(dv.cantidad) AS vendido
           FROM DETALLES_VENTAS dv JOIN LOTES l ON l.id_lote = dv.id_lote
           GROUP BY l.referencia_producto) v ON v.referencia = p.referencia
LEFT JOIN (SELECT l.referencia_producto AS referencia,
                  sum(l.cantidad_disponible) AS en_bodega,
                  COALESCE(sum(pd.retirado), 0) AS retirado
           FROM LOTES l
           LEFT JOIN (SELECT id_lote, sum(cantidad_perdida) AS retirado
                      FROM PERDIDAS WHERE accion <> 'Rebaja' GROUP BY id_lote) pd ON pd.id_lote = l.id_lote
           GROUP BY l.referencia_producto) s ON s.referencia = p.referencia
WHERE COALESCE(s.en_bodega, 0) > 0
ORDER BY rotacion_pct NULLS FIRST, p.referencia;

-- ----------------------------------------------------------------------------
-- N5 · "¿Se está cumpliendo rigurosamente la regla FEFO, o se registran ventas
--       de lotes más recientes mientras permanecían disponibles lotes más antiguos?"
-- Una línea de venta INCUMPLE FEFO si, al momento de la venta, el mismo producto
-- tenía otro lote que (a) vencía antes, (b) ya había llegado a la bodega,
-- (c) no estaba vencido y (d) tenía unidades. Como el stock solo disminuye,
-- "todavía tiene unidades hoy" implica "tenía unidades entonces".
-- Resultado vacío = FEFO cumplido en toda la historia.
-- ----------------------------------------------------------------------------
SELECT v.id_venta, v.fecha, p.nombre_comercial,
       lv.codigo_lote   AS lote_vendido,   lv.fecha_vencimiento AS vencia_vendido,
       lo.codigo_lote   AS lote_que_debio_salir, lo.fecha_vencimiento AS vencia_debido
FROM DETALLES_VENTAS dv
JOIN VENTAS   v  ON v.id_venta   = dv.id_venta
JOIN LOTES    lv ON lv.id_lote   = dv.id_lote
JOIN PRODUCTOS p ON p.referencia = lv.referencia_producto
JOIN LOTES    lo ON lo.referencia_producto = lv.referencia_producto
                AND lo.id_lote <> lv.id_lote
                AND lo.fecha_vencimiento < lv.fecha_vencimiento
                AND lo.fecha_vencimiento >= v.fecha::date
                AND lo.fecha_recepcion   <= v.fecha
                AND lo.cantidad_disponible > 0
ORDER BY v.fecha, v.id_venta;

-- ----------------------------------------------------------------------------
-- N5b · Prueba de que N5 detecta incumplimientos (dentro de una transacción
-- que se deshace). Se registra un lote de MED-L01 que vence ANTES que el que ya
-- se vendió y que llegó a bodega antes de esas ventas; ahora las ventas de
-- MED-L01 hechas con el lote L-2026-001 incumplen FEFO.
-- ----------------------------------------------------------------------------
BEGIN;
INSERT INTO LOTES (codigo_lote, cantidad_disponible, fecha_vencimiento, nit_proveedor,
                   referencia_producto, id_empleado, fecha_recepcion)
SELECT 'L-PRUEBA-FEFO', 10, CURRENT_DATE + 30, nit_proveedor, 'MED-L01', 4, now() - interval '60 days'
FROM LOTES WHERE codigo_lote = 'L-2026-001';

SELECT v.id_venta, p.nombre_comercial,
       lv.codigo_lote AS lote_vendido, lo.codigo_lote AS lote_que_debio_salir
FROM DETALLES_VENTAS dv
JOIN VENTAS v ON v.id_venta = dv.id_venta
JOIN LOTES lv ON lv.id_lote = dv.id_lote
JOIN PRODUCTOS p ON p.referencia = lv.referencia_producto
JOIN LOTES lo ON lo.referencia_producto = lv.referencia_producto
             AND lo.id_lote <> lv.id_lote
             AND lo.fecha_vencimiento < lv.fecha_vencimiento
             AND lo.fecha_vencimiento >= v.fecha::date
             AND lo.fecha_recepcion <= v.fecha
             AND lo.cantidad_disponible > 0
ORDER BY v.id_venta;                -- esperado: 3 filas, las ventas 1, 3 y 5 (las que despacharon MED-L01 del lote L-2026-001)
ROLLBACK;
