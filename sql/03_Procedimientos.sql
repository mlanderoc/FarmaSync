-- ============================================================================
-- 03_PROCEDIMIENTOS.sql  (Entrega 3: lógica de servidor)
-- Orden: 01_Esquema -> 02_Datos -> 03_Procedimientos -> 04_Triggers -> 05_Seguridad
--
-- Contenido:
--   * Índices de apoyo (justificados abajo).
--   * fn_stock_disponible(referencia)   -> función SQL (se usa en consultas)
--   * fn_receta_saldo(id_receta, en)    -> función PL/pgSQL
--   * fn_lotes_por_vencer(p_dias)       -> función PL/pgSQL: alertas de vencimiento (90 días)
--   * PROCEDIMIENTOS del negocio (se ejecutan con CALL):
--       registrar_venta     venta + líneas + descuento de stock (FEFO)
--       recibir_mercancia   llegada (total o parcial) de un pedido a proveedor
--       registrar_perdida   destrucción, devolución, donación o rebaja de un lote
--
-- Convenciones: todo parámetro empieza por p_ y toda variable por v_, para que
-- NUNCA coincidan con el nombre de una columna (evita ambigüedades silenciosas).
-- Cada procedimiento comprueba que exista lo que recibe y falla con
-- RAISE EXCEPTION y un mensaje claro.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Índices de apoyo
-- ----------------------------------------------------------------------------
-- FEFO (primero en vencer, primero en salir): registrar_venta busca, para un
-- producto, los lotes con stock ordenados por fecha de vencimiento. El índice
-- parcial solo contiene lotes con stock, que son los que se consultan.
CREATE INDEX idx_lotes_fefo
  ON LOTES (referencia_producto, fecha_vencimiento)
  WHERE cantidad_disponible > 0;

-- fn_receta_saldo y el trigger de validación suman lo despachado por receta.
CREATE INDEX idx_detalles_ventas_receta
  ON DETALLES_VENTAS (id_receta)
  WHERE id_receta IS NOT NULL;

-- La PK de DETALLES_VENTAS es (id_venta, id_lote): no sirve para buscar por lote.
CREATE INDEX idx_detalles_ventas_lote
  ON DETALLES_VENTAS (id_lote);

-- ----------------------------------------------------------------------------
-- FUNCIÓN 1 (SQL): stock vendible de un producto
-- Regla de negocio: un lote vencido no se puede vender, por lo tanto no cuenta
-- como existencia disponible.
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_stock_disponible(p_referencia varchar)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER                 -- el analista no lee tablas; la función solo devuelve un número
SET search_path = public, pg_temp
AS $$
  SELECT COALESCE(SUM(cantidad_disponible), 0)::integer
  FROM LOTES
  WHERE referencia_producto = p_referencia
    AND fecha_vencimiento >= CURRENT_DATE;
$$;

COMMENT ON FUNCTION fn_stock_disponible(varchar) IS
  'Unidades vendibles (lotes no vencidos) de un producto.';

-- ----------------------------------------------------------------------------
-- FUNCIÓN 2 (PL/pgSQL): estado de una receta médica
-- Reglas de negocio: la receta vale 30 días desde su emisión y solo se puede
-- despachar hasta la cantidad prescrita (los despachos pueden ser parciales).
-- p_en permite preguntar "¿estaba vigente en tal fecha?" (lo usa el trigger).
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_receta_saldo(p_id_receta integer, p_en timestamp DEFAULT now())
RETURNS TABLE (
  esta_vigente          boolean,
  vence_el              date,
  unidades_prescritas   integer,
  unidades_despachadas  integer,
  unidades_saldo        integer
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
  RETURN QUERY
  SELECT (p_en >= r.fecha AND p_en <= r.fecha + interval '30 days'),
         (r.fecha + interval '30 days')::date,
         r.cantidad_prescrita,
         COALESCE(SUM(dv.cantidad), 0)::integer,
         (r.cantidad_prescrita - COALESCE(SUM(dv.cantidad), 0))::integer
  FROM RECETAS_MEDICAS r
  LEFT JOIN DETALLES_VENTAS dv ON dv.id_receta = r.id_receta_medica
  WHERE r.id_receta_medica = p_id_receta
  GROUP BY r.id_receta_medica;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'La receta % no existe', p_id_receta
      USING ERRCODE = 'no_data_found';
  END IF;
END;
$$;

COMMENT ON FUNCTION fn_receta_saldo(integer, timestamp) IS
  'Vigencia (30 días), unidades prescritas, despachadas y saldo de una receta.';

-- ----------------------------------------------------------------------------
-- FUNCIÓN 3 (PL/pgSQL): alertas de vencimiento (capacidad central de FarmaSync)
-- Supuesto del planteamiento (Entrega 1): "próximo a vencer" = vence en 90 días
-- o menos. La ventana es configurable con p_dias. Solo lotes con stock y aún no
-- vencidos, ordenados por vencimiento (orden FEFO).
-- Uso:  SELECT * FROM fn_lotes_por_vencer();      -- 90 días
--       SELECT * FROM fn_lotes_por_vencer(30);
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_lotes_por_vencer(p_dias integer DEFAULT 90)
RETURNS TABLE (
  lote_codigo          varchar,
  producto_referencia  varchar,
  producto_nombre      varchar,
  unidades             integer,
  vence_el             date,
  dias_restantes       integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER                 -- solo expone datos de producto y lote, nunca personales
SET search_path = public, pg_temp
AS $$
BEGIN
  IF p_dias IS NULL OR p_dias < 0 THEN
    RAISE EXCEPTION 'La ventana de alerta debe ser un número de días mayor o igual a cero'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  RETURN QUERY
  SELECT l.codigo_lote, p.referencia, p.nombre_comercial, l.cantidad_disponible,
         l.fecha_vencimiento, (l.fecha_vencimiento - CURRENT_DATE)::integer
  FROM LOTES l
  JOIN PRODUCTOS p ON p.referencia = l.referencia_producto
  WHERE l.cantidad_disponible > 0
    AND l.fecha_vencimiento >= CURRENT_DATE
    AND l.fecha_vencimiento <= CURRENT_DATE + p_dias
  ORDER BY l.fecha_vencimiento, l.id_lote;
END;
$$;

COMMENT ON FUNCTION fn_lotes_por_vencer(integer) IS
  'Lotes con stock que vencen dentro de la ventana (por defecto 90 días), en orden FEFO.';

-- ----------------------------------------------------------------------------
-- PROCEDIMIENTO 1: registrar_venta   ** OPERACIÓN TRANSACCIONAL **
--
-- Secuencia que exige todo-o-nada:
--   1. crear la VENTA,
--   2. por cada producto, elegir lotes con FEFO y crear los DETALLES_VENTAS,
--   3. descontar cantidad_disponible de cada lote usado,
--   4. fijar valor_total = suma de los detalles.
-- Si cualquier paso falla (sin stock, receta inválida, lote vencido...), la
-- excepción deshace TODO lo que hizo el CALL.
--
-- p_items es un arreglo JSON, una entrada por producto (referencia única):
--   [ {"referencia":"MED-L01","cantidad":2},
--     {"referencia":"MED-C01","cantidad":1,"id_receta":1} ]
-- Uso:  CALL registrar_venta(3, 6, '[...]'::jsonb);   -- devuelve p_id_venta
-- ----------------------------------------------------------------------------
CREATE PROCEDURE registrar_venta(p_id_empleado integer,
                                 p_id_cliente  integer,
                                 p_items       jsonb,
                                 INOUT p_id_venta integer DEFAULT NULL)
LANGUAGE plpgsql
AS $$
DECLARE
  v_item      record;
  v_lote      record;
  v_precio    numeric(12,2);
  v_pendiente integer;
  v_toma      integer;
  v_total     numeric(12,2) := 0;
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'La venta debe traer al menos un ítem (arreglo JSON no vacío)'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM EMPLEADOS WHERE id_persona = p_id_empleado) THEN
    RAISE EXCEPTION 'El empleado % no existe', p_id_empleado USING ERRCODE = 'foreign_key_violation';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM CLIENTES WHERE id_persona = p_id_cliente) THEN
    RAISE EXCEPTION 'El cliente % no existe', p_id_cliente USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF EXISTS (SELECT 1
             FROM jsonb_to_recordset(p_items) AS x(referencia varchar, cantidad integer, id_receta integer)
             GROUP BY x.referencia HAVING count(*) > 1) THEN
    RAISE EXCEPTION 'Cada referencia debe aparecer una sola vez en los ítems'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  INSERT INTO VENTAS (valor_total, id_empleado, id_cliente)
  VALUES (0, p_id_empleado, p_id_cliente)
  RETURNING id_venta INTO p_id_venta;

  FOR v_item IN
    SELECT x.referencia, x.cantidad, x.id_receta
    FROM jsonb_to_recordset(p_items) AS x(referencia varchar, cantidad integer, id_receta integer)
  LOOP
    IF v_item.cantidad IS NULL OR v_item.cantidad <= 0 THEN
      RAISE EXCEPTION 'Cantidad inválida para %: debe ser mayor que cero', v_item.referencia
        USING ERRCODE = 'invalid_parameter_value';
    END IF;

    SELECT precio INTO v_precio FROM PRODUCTOS WHERE referencia = v_item.referencia;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'El producto % no existe', v_item.referencia
        USING ERRCODE = 'foreign_key_violation';
    END IF;

    v_pendiente := v_item.cantidad;

    FOR v_lote IN
      SELECT id_lote, cantidad_disponible
      FROM LOTES
      WHERE referencia_producto = v_item.referencia
        AND cantidad_disponible > 0
        AND fecha_vencimiento >= CURRENT_DATE
      ORDER BY fecha_vencimiento, id_lote
      FOR UPDATE                      -- dos ventas simultáneas no consumen el mismo stock
    LOOP
      EXIT WHEN v_pendiente = 0;
      v_toma := LEAST(v_pendiente, v_lote.cantidad_disponible);

      -- El trigger trg_validar_detalle_venta valida receta/vencimiento aquí.
      INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
      VALUES (p_id_venta, v_lote.id_lote, v_toma, v_precio, v_item.id_receta);

      UPDATE LOTES
         SET cantidad_disponible = cantidad_disponible - v_toma
       WHERE id_lote = v_lote.id_lote;

      v_total     := v_total + v_toma * v_precio;
      v_pendiente := v_pendiente - v_toma;
    END LOOP;

    IF v_pendiente > 0 THEN
      RAISE EXCEPTION 'Stock insuficiente de % : faltan % unidades', v_item.referencia, v_pendiente
        USING ERRCODE = 'check_violation';
    END IF;
  END LOOP;

  UPDATE VENTAS SET valor_total = v_total WHERE id_venta = p_id_venta;
END;
$$;

-- ----------------------------------------------------------------------------
-- PROCEDIMIENTO 2: recibir_mercancia
-- Registra la llegada (total o parcial) de UN producto de un pedido:
--   crea el lote, suma a cantidad_recibida y deja el pedido en 'Parcial' o
--   'Recibido' según falte o no mercancía. Todo-o-nada.
-- Uso:  CALL recibir_mercancia(4, 'MED-L04', 60, 'L-2026-010', '2028-05-31', 4);
-- ----------------------------------------------------------------------------
CREATE PROCEDURE recibir_mercancia(p_id_pedido         integer,
                                   p_referencia        varchar,
                                   p_cantidad          integer,
                                   p_codigo_lote       varchar,
                                   p_fecha_vencimiento date,
                                   p_id_empleado       integer,
                                   INOUT p_id_lote     integer DEFAULT NULL)
LANGUAGE plpgsql
AS $$
DECLARE
  v_estado    varchar(30);
  v_nit       varchar(20);
  v_pedida    integer;
  v_recibida  integer;
BEGIN
  SELECT estado, nit_proveedor INTO v_estado, v_nit
    FROM PEDIDOS WHERE id_pedido = p_id_pedido FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El pedido % no existe', p_id_pedido USING ERRCODE = 'foreign_key_violation';
  END IF;
  IF v_estado IN ('Cancelado', 'Recibido') THEN
    RAISE EXCEPTION 'El pedido % está en estado % y no admite recepciones', p_id_pedido, v_estado
      USING ERRCODE = 'check_violation';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM EMPLEADOS WHERE id_persona = p_id_empleado) THEN
    RAISE EXCEPTION 'El empleado % no existe', p_id_empleado USING ERRCODE = 'foreign_key_violation';
  END IF;

  SELECT cantidad, cantidad_recibida INTO v_pedida, v_recibida
    FROM DETALLES_PEDIDOS
   WHERE id_pedido = p_id_pedido AND referencia_producto = p_referencia
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El producto % no hace parte del pedido %', p_referencia, p_id_pedido
      USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
    RAISE EXCEPTION 'La cantidad recibida debe ser mayor que cero' USING ERRCODE = 'invalid_parameter_value';
  END IF;
  IF p_cantidad > v_pedida - v_recibida THEN
    RAISE EXCEPTION 'Del producto % faltan por recibir % unidades y se intentan recibir %',
      p_referencia, v_pedida - v_recibida, p_cantidad
      USING ERRCODE = 'check_violation';
  END IF;
  IF p_fecha_vencimiento IS NULL OR p_fecha_vencimiento <= CURRENT_DATE THEN
    RAISE EXCEPTION 'No se puede recibir un lote ya vencido o sin fecha de vencimiento'
      USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (SELECT 1 FROM LOTES WHERE codigo_lote = p_codigo_lote) THEN
    RAISE EXCEPTION 'Ya existe un lote con código %', p_codigo_lote USING ERRCODE = 'unique_violation';
  END IF;

  INSERT INTO LOTES (codigo_lote, cantidad_disponible, fecha_vencimiento, nit_proveedor,
                     referencia_producto, id_empleado, id_pedido)
  VALUES (p_codigo_lote, p_cantidad, p_fecha_vencimiento, v_nit, p_referencia, p_id_empleado, p_id_pedido)
  RETURNING id_lote INTO p_id_lote;

  UPDATE DETALLES_PEDIDOS
     SET cantidad_recibida = cantidad_recibida + p_cantidad
   WHERE id_pedido = p_id_pedido AND referencia_producto = p_referencia;

  UPDATE PEDIDOS
     SET estado = CASE WHEN EXISTS (SELECT 1 FROM DETALLES_PEDIDOS d
                                     WHERE d.id_pedido = p_id_pedido
                                       AND d.cantidad_recibida < d.cantidad)
                       THEN 'Parcial' ELSE 'Recibido' END
   WHERE id_pedido = p_id_pedido;
END;
$$;

-- ----------------------------------------------------------------------------
-- PROCEDIMIENTO 3: registrar_perdida
-- Acciones válidas: Rebaja, Destruccion, Devolucion al proveedor, Donacion, Otra.
--   * Destrucción/devolución/donación/otra: valor = cantidad x precio y se
--     retiran las unidades del lote.
--   * Rebaja: exige porcentaje (0-100, exclusivo) y fecha_fin futura; las
--     unidades NO salen del lote (se siguen vendiendo) y el valor perdido es
--     cantidad x precio x porcentaje / 100.   [Supuesto: confirmar con la app.]
-- Uso:  CALL registrar_perdida(1, 2, 'Destruccion', 4);
--       CALL registrar_perdida(2, 10, 'Rebaja', 4, 20, CURRENT_DATE + 15);
-- ----------------------------------------------------------------------------
CREATE PROCEDURE registrar_perdida(p_id_lote            integer,
                                   p_cantidad           integer,
                                   p_accion             varchar,
                                   p_id_empleado        integer,
                                   p_porcentaje_rebaja  numeric DEFAULT 0,
                                   p_fecha_fin          date    DEFAULT NULL,
                                   INOUT p_id_perdida   integer DEFAULT NULL)
LANGUAGE plpgsql
AS $$
DECLARE
  v_disponible integer;
  v_precio     numeric(12,2);
  v_valor      numeric(12,2);
BEGIN
  IF p_accion IS NULL OR p_accion NOT IN
       ('Rebaja', 'Destruccion', 'Devolucion al proveedor', 'Donacion', 'Otra') THEN
    RAISE EXCEPTION 'Acción inválida "%": use Rebaja, Destruccion, Devolucion al proveedor, Donacion u Otra', p_accion
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM EMPLEADOS WHERE id_persona = p_id_empleado) THEN
    RAISE EXCEPTION 'El empleado % no existe', p_id_empleado USING ERRCODE = 'foreign_key_violation';
  END IF;

  SELECT l.cantidad_disponible, p.precio INTO v_disponible, v_precio
    FROM LOTES l JOIN PRODUCTOS p ON p.referencia = l.referencia_producto
   WHERE l.id_lote = p_id_lote
   FOR UPDATE OF l;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El lote % no existe', p_id_lote USING ERRCODE = 'foreign_key_violation';
  END IF;

  IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
    RAISE EXCEPTION 'La cantidad perdida debe ser mayor que cero' USING ERRCODE = 'invalid_parameter_value';
  END IF;
  IF p_cantidad > v_disponible THEN
    RAISE EXCEPTION 'El lote % solo tiene % unidades; no se pueden registrar % como pérdida',
      p_id_lote, v_disponible, p_cantidad
      USING ERRCODE = 'check_violation';
  END IF;

  IF p_accion = 'Rebaja' THEN
    IF p_porcentaje_rebaja IS NULL OR p_porcentaje_rebaja <= 0 OR p_porcentaje_rebaja >= 100 THEN
      RAISE EXCEPTION 'Una rebaja necesita un porcentaje mayor que 0 y menor que 100'
        USING ERRCODE = 'invalid_parameter_value';
    END IF;
    IF p_fecha_fin IS NULL OR p_fecha_fin <= CURRENT_DATE THEN
      RAISE EXCEPTION 'Una rebaja necesita una fecha de fin posterior a hoy'
        USING ERRCODE = 'invalid_parameter_value';
    END IF;
    v_valor := round(p_cantidad * v_precio * p_porcentaje_rebaja / 100, 2);
  ELSE
    IF COALESCE(p_porcentaje_rebaja, 0) <> 0 OR p_fecha_fin IS NOT NULL THEN
      RAISE EXCEPTION 'Porcentaje y fecha de fin solo aplican a la acción Rebaja'
        USING ERRCODE = 'invalid_parameter_value';
    END IF;
    v_valor := p_cantidad * v_precio;
  END IF;

  INSERT INTO PERDIDAS (valor_perdido, cantidad_perdida, accion, porcentaje_rebaja, fecha_fin,
                        id_lote, id_empleado)
  VALUES (v_valor, p_cantidad, p_accion,
          CASE WHEN p_accion = 'Rebaja' THEN p_porcentaje_rebaja ELSE 0 END,
          p_fecha_fin, p_id_lote, p_id_empleado)
  RETURNING id_perdida INTO p_id_perdida;

  IF p_accion <> 'Rebaja' THEN
    UPDATE LOTES SET cantidad_disponible = cantidad_disponible - p_cantidad WHERE id_lote = p_id_lote;
  END IF;
END;
$$;

COMMIT;
