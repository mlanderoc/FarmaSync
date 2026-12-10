-- ============================================================================
-- 05_SEGURIDAD.sql  (Entrega 3)
--
-- Uso (las contraseñas NUNCA van en el repositorio; se pasan al ejecutar):
--   psql -d farmasync -v app_password="$APP_DB_PASSWORD" \
--                     -v analista_password="$ANALISTA_DB_PASSWORD" \
--                     -f sql/05_Seguridad.sql
--
-- Modelo:
--   rol_aplicacion  (grupo)  <- app_farmasync      (login de la aplicación)
--   rol_analista    (grupo)  <- analista_farmasync (login de análisis/consulta)
--
-- Principio: cada rol recibe solo lo que necesita; todo lo demás está negado.
-- ============================================================================

\if :{?app_password}
\else
  \echo 'ERROR: falta -v app_password=...'
  \quit
\endif
\if :{?analista_password}
\else
  \echo 'ERROR: falta -v analista_password=...'
  \quit
\endif

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Cerrar lo que PostgreSQL abre por defecto
-- ----------------------------------------------------------------------------
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;
-- Las funciones nacen con EXECUTE para PUBLIC; se retira y se concede por rol.
REVOKE EXECUTE ON ALL FUNCTIONS  IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL PROCEDURES IN SCHEMA public FROM PUBLIC;

DO $$
BEGIN  -- solo conectan los roles autorizados
  EXECUTE format('REVOKE CONNECT ON DATABASE %I FROM PUBLIC', current_database());
END $$;

-- ----------------------------------------------------------------------------
-- 2. Roles (los roles son del clúster: si ya existen, no se vuelven a crear)
-- ----------------------------------------------------------------------------
SELECT 'CREATE ROLE rol_aplicacion NOLOGIN'
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rol_aplicacion') \gexec
SELECT 'CREATE ROLE rol_analista NOLOGIN'
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rol_analista') \gexec

SELECT format('CREATE ROLE app_farmasync LOGIN PASSWORD %L IN ROLE rol_aplicacion', :'app_password')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_farmasync') \gexec
SELECT format('CREATE ROLE analista_farmasync LOGIN PASSWORD %L IN ROLE rol_analista', :'analista_password')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'analista_farmasync') \gexec

DO $$
BEGIN
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO rol_aplicacion, rol_analista', current_database());
END $$;
GRANT USAGE ON SCHEMA public TO rol_aplicacion, rol_analista;

-- ----------------------------------------------------------------------------
-- 3. VISTAS de acceso restringido para el rol de análisis
--    Quitan toda columna personal o sensible: sin nombres, correos, teléfonos,
--    EPS, registro médico ni hashes de clave. El cliente aparece como un
--    código anónimo; el empleado, solo por su cargo.
-- ----------------------------------------------------------------------------
CREATE VIEW v_ventas_analisis AS
SELECT v.id_venta,
       v.fecha,
       e.cargo                                        AS cargo_vendedor,
       'C' || lpad(v.id_cliente::text, 5, '0')        AS cliente_anonimo,
       p.referencia,
       p.nombre_comercial,
       CASE WHEN mc.referencia_medicamento IS NOT NULL THEN 'Medicamento controlado'
            WHEN ml.referencia_medicamento IS NOT NULL THEN 'Medicamento libre'
            WHEN im.referencia_producto     IS NOT NULL THEN 'Insumo médico'
            ELSE 'Sin clasificar' END                 AS tipo_producto,
       dv.cantidad,
       dv.precio_unitario,
       dv.cantidad * dv.precio_unitario               AS subtotal,
       (dv.id_receta IS NOT NULL)                     AS con_receta
FROM VENTAS v
JOIN EMPLEADOS e          ON e.id_persona = v.id_empleado
JOIN DETALLES_VENTAS dv   ON dv.id_venta = v.id_venta
JOIN LOTES l              ON l.id_lote = dv.id_lote
JOIN PRODUCTOS p          ON p.referencia = l.referencia_producto
LEFT JOIN MEDICAMENTOS_CONTROLADOS mc ON mc.referencia_medicamento = p.referencia
LEFT JOIN MEDICAMENTOS_LIBRES ml      ON ml.referencia_medicamento = p.referencia
LEFT JOIN INSUMOS_MEDICOS im          ON im.referencia_producto    = p.referencia;

CREATE VIEW v_inventario_estado AS
SELECT p.referencia,
       p.nombre_comercial,
       COALESCE(SUM(l.cantidad_disponible), 0)::integer                                   AS stock_total,
       COALESCE(SUM(l.cantidad_disponible) FILTER (WHERE l.fecha_vencimiento >= CURRENT_DATE), 0)::integer
                                                                                          AS stock_vendible,
       COALESCE(SUM(l.cantidad_disponible) FILTER (WHERE l.fecha_vencimiento <  CURRENT_DATE), 0)::integer
                                                                                          AS stock_vencido,
       COUNT(l.id_lote) FILTER (WHERE l.cantidad_disponible > 0
                                  AND l.fecha_vencimiento BETWEEN CURRENT_DATE AND CURRENT_DATE + 90)
                                                                                          AS lotes_vencen_en_90_dias,
       MIN(l.fecha_vencimiento) FILTER (WHERE l.cantidad_disponible > 0
                                          AND l.fecha_vencimiento >= CURRENT_DATE)        AS proximo_vencimiento
FROM PRODUCTOS p
LEFT JOIN LOTES l ON l.referencia_producto = p.referencia
GROUP BY p.referencia, p.nombre_comercial;

CREATE VIEW v_perdidas_analisis AS
SELECT pd.id_perdida,
       pd.fecha,
       pd.accion,
       p.referencia,
       p.nombre_comercial,
       pd.cantidad_perdida,
       pd.valor_perdido,
       pd.porcentaje_rebaja
FROM PERDIDAS pd
JOIN LOTES l     ON l.id_lote = pd.id_lote
JOIN PRODUCTOS p ON p.referencia = l.referencia_producto;

-- ----------------------------------------------------------------------------
-- 4. Privilegios de rol_aplicacion (mínimos para operar la droguería)
--    Supuesto a confirmar con la aplicación: si necesita algo más, se concede
--    puntualmente y se documenta el porqué.
-- ----------------------------------------------------------------------------
-- Datos maestros y pedidos: ciclo completo.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  PERSONAS, EMPLEADOS, CLIENTES, PROVEEDORES, PRODUCTOS, MEDICAMENTOS,
  INSUMOS_MEDICOS, MEDICAMENTOS_CONTROLADOS, MEDICAMENTOS_LIBRES,
  PEDIDOS, DETALLES_PEDIDOS
TO rol_aplicacion;

-- Lotes: se registran y su stock cambia, pero no se borran ni se les cambia el resto.
GRANT SELECT, INSERT ON LOTES TO rol_aplicacion;
GRANT UPDATE (cantidad_disponible) ON LOTES TO rol_aplicacion;

-- Historial: solo se agrega y se consulta; nunca se edita ni se borra.
GRANT SELECT, INSERT ON RECETAS_MEDICAS, DETALLES_VENTAS, PERDIDAS TO rol_aplicacion;
GRANT SELECT, INSERT ON VENTAS TO rol_aplicacion;
GRANT UPDATE (valor_total) ON VENTAS TO rol_aplicacion;

-- La bitácora de precios NO se concede: la escribe el trigger (SECURITY DEFINER).

GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO rol_aplicacion;

GRANT EXECUTE ON FUNCTION fn_stock_disponible(varchar)          TO rol_aplicacion, rol_analista;
GRANT EXECUTE ON FUNCTION fn_lotes_por_vencer(integer)          TO rol_aplicacion, rol_analista;
GRANT EXECUTE ON FUNCTION fn_receta_saldo(integer, timestamp)   TO rol_aplicacion;
GRANT EXECUTE ON PROCEDURE registrar_venta(integer, integer, jsonb, integer) TO rol_aplicacion;
GRANT EXECUTE ON PROCEDURE recibir_mercancia(integer, varchar, integer, varchar, date, integer, integer) TO rol_aplicacion;
GRANT EXECUTE ON PROCEDURE registrar_perdida(integer, integer, varchar, integer, numeric, date, integer) TO rol_aplicacion;
-- Las funciones de trigger no se ejecutan a mano: nadie recibe EXECUTE sobre ellas.

-- ----------------------------------------------------------------------------
-- 5. Privilegios de rol_analista: SOLO las vistas. Ninguna tabla base.
-- ----------------------------------------------------------------------------
GRANT SELECT ON v_ventas_analisis, v_inventario_estado, v_perdidas_analisis TO rol_analista;

COMMIT;
