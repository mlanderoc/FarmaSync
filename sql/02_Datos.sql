-- ============================================================================
-- 02_DATOS.sql  (datos de ejemplo, adaptados al esquema final)
-- Orden de ejecución:  01_Esquema.sql  ->  02_Datos.sql   (este es el último)
--
-- Los tres casos que pide la rúbrica de evaluación:
--   A) Filas que se relacionan con VARIAS:
--        cliente 6 (2 ventas), lote 1 (3 ventas), pedido 1 (3 productos)
--   B) Filas que NO se relacionan con NINGUNA:
--        cliente 10 (sin ventas), proveedor 900567890-5 (sin pedidos),
--        productos MED-C05, MED-L05, INS-04 e INS-05 (ni pedidos ni lotes),
--        recetas 3, 4 y 5 (sin uso en ventas)
--   C) Datos que el servidor RECHAZA: ver la sección final (comentada).
--
-- Las fechas son relativas a "ahora" (now() - intervalo) para que las recetas
-- (vigentes 30 días desde su emisión) estén vigentes al ejecutar el script.
-- Los empleados quedan SIN contraseña (clave_hash NULL): al abrir la aplicación
-- por primera vez, la "configuración inicial" pide crear la del administrador
-- (Sofía Díaz, id 5); luego él asigna las de los demás desde la pestaña Empleados.
-- ============================================================================

BEGIN;

-- Personas, empleados y clientes
INSERT INTO PERSONAS (id_persona, nombre, correo, telefono) VALUES
  (1,  'Laura Gómez',     'laura.gomez@drogueria.com',  '3001112233'),
  (2,  'Carlos Pérez',    'carlos.perez@drogueria.com', '3002223344'),
  (3,  'Marta Ruiz',      'marta.ruiz@drogueria.com',   '3003334455'),
  (4,  'Andrés Torres',   'andres.torres@drogueria.com','3004445566'),
  (5,  'Sofía Díaz',      'sofia.diaz@drogueria.com',   '3005556677'),
  (6,  'Juan Castro',     'juan.castro@correo.com',     '3101112233'),
  (7,  'Paula Mejía',     'paula.mejia@correo.com',     '3102223344'),
  (8,  'Diego Rojas',     'diego.rojas@correo.com',     '3103334455'),
  (9,  'Valentina Cruz',  'valentina.cruz@correo.com',  '3104445566'),
  (10, 'Camilo Núñez',    'camilo.nunez@correo.com',    '3105556677');

INSERT INTO EMPLEADOS (id_persona, cargo) VALUES
  (1, 'Regente de farmacia'),
  (2, 'Auxiliar de farmacia'),
  (3, 'Cajero'),
  (4, 'Auxiliar de bodega'),
  (5, 'Administrador');

INSERT INTO CLIENTES (id_persona) VALUES (6), (7), (8), (9), (10);

-- Proveedores
INSERT INTO PROVEEDORES (nit, nombre, direccion, correo, telefono) VALUES
  ('900123456-1', 'Droguería Mayorista S.A.S.',  'Calle 10 # 20-30, Bogotá',   'ventas@mayorista.com',   '6011234567'),
  ('900234567-2', 'Laboratorios Andinos',        'Carrera 50 # 8-15, Medellín','pedidos@andinos.com',    '6042345678'),
  ('900345678-3', 'Insumos Médicos del Sur',     'Avenida 6 # 14-22, Cali',    'contacto@insumossur.com','6023456789'),
  ('900456789-4', 'Distribuciones Salud Total',  'Calle 72 # 10-05, Bogotá',   'info@saludtotal.com',    '6014567890'),
  ('900567890-5', 'Farma Express',               'Carrera 15 # 17-21, Bogotá', 'hola@farmaexpress.com',  '6015678901');

-- Productos
INSERT INTO PRODUCTOS (referencia, nombre_comercial, precio, presentacion) VALUES
  -- medicamentos controlados
  ('MED-C01', 'Tramadol 50 mg',          18500.00, 'Caja x 20 cápsulas'),
  ('MED-C02', 'Alprazolam 0.5 mg',       15200.00, 'Caja x 30 tabletas'),
  ('MED-C03', 'Clonazepam 2 mg',         21000.00, 'Caja x 30 tabletas'),
  ('MED-C04', 'Morfina 10 mg/ml',        32000.00, 'Ampolla x 1 ml'),
  ('MED-C05', 'Zolpidem 10 mg',          24500.00, 'Caja x 10 tabletas'),
  -- medicamentos de venta libre
  ('MED-L01', 'Acetaminofén 500 mg',      8500.00, 'Caja x 100 tabletas'),
  ('MED-L02', 'Ibuprofeno 400 mg',        9800.00, 'Caja x 50 tabletas'),
  ('MED-L03', 'Loratadina 10 mg',         6400.00, 'Caja x 20 tabletas'),
  ('MED-L04', 'Omeprazol 20 mg',         11200.00, 'Caja x 28 cápsulas'),
  ('MED-L05', 'Suero oral sabor frutas',  4200.00, 'Sobre x 1'),
  -- insumos médicos
  ('INS-01',  'Jeringa 5 ml',              900.00, 'Unidad'),
  ('INS-02',  'Guantes de nitrilo',      24000.00, 'Caja x 100'),
  ('INS-03',  'Gasa estéril 10x10',       7500.00, 'Paquete x 10'),
  ('INS-04',  'Tapabocas quirúrgico',    12000.00, 'Caja x 50'),
  ('INS-05',  'Termómetro digital',      18000.00, 'Unidad');

INSERT INTO MEDICAMENTOS (referencia_producto, principio_activo) VALUES
  ('MED-C01', 'Tramadol'),
  ('MED-C02', 'Alprazolam'),
  ('MED-C03', 'Clonazepam'),
  ('MED-C04', 'Morfina'),
  ('MED-C05', 'Zolpidem'),
  ('MED-L01', 'Acetaminofén'),
  ('MED-L02', 'Ibuprofeno'),
  ('MED-L03', 'Loratadina'),
  ('MED-L04', 'Omeprazol'),
  ('MED-L05', 'Sales de rehidratación oral');

INSERT INTO INSUMOS_MEDICOS (referencia_producto, material) VALUES
  ('INS-01', 'Polipropileno'),
  ('INS-02', 'Nitrilo'),
  ('INS-03', 'Algodón'),
  ('INS-04', 'Tela no tejida'),
  ('INS-05', 'Plástico y electrónica');

INSERT INTO MEDICAMENTOS_CONTROLADOS (referencia_medicamento, dosis_max) VALUES
  ('MED-C01', '400 mg/día'),
  ('MED-C02', '4 mg/día'),
  ('MED-C03', '20 mg/día'),
  ('MED-C04', '120 mg/día'),
  ('MED-C05', '10 mg/día');

INSERT INTO MEDICAMENTOS_LIBRES (referencia_medicamento, contraindicaciones) VALUES
  ('MED-L01', 'Enfermedad hepática grave'),
  ('MED-L02', 'Úlcera gástrica; embarazo en el tercer trimestre'),
  ('MED-L03', 'Hipersensibilidad al principio activo'),
  ('MED-L04', 'Uso simultáneo con nelfinavir'),
  ('MED-L05', 'Obstrucción intestinal');

-- Pedidos a proveedores
INSERT INTO PEDIDOS (id_pedido, estado, nit_proveedor, id_empleado, fecha) VALUES
  (1, 'Recibido',  '900123456-1', 4, now() - interval '60 days'),
  (2, 'Recibido',  '900234567-2', 4, now() - interval '55 days'),
  (3, 'Recibido',  '900345678-3', 5, now() - interval '50 days'),
  (4, 'Pendiente', '900456789-4', 5, now() - interval '5 days'),
  (5, 'Cancelado', '900123456-1', 4, now() - interval '40 days');

-- cantidad_recibida: los pedidos 'Recibido' llegaron completos; el pendiente y el cancelado no recibieron nada.
INSERT INTO DETALLES_PEDIDOS (id_pedido, referencia_producto, cantidad, cantidad_recibida) VALUES
  (1, 'MED-L01', 200, 200), (1, 'MED-L02', 150, 150), (1, 'MED-L03', 120, 120),
  (2, 'MED-C01',  60,  60), (2, 'MED-C02',  80,  80), (2, 'MED-C03',  40,  40),
  (3, 'INS-01',  500, 500), (3, 'INS-02',  100, 100), (3, 'INS-03',  200, 200),
  (4, 'MED-L04', 100,   0),
  (5, 'MED-C04',  30,   0);

-- Lotes (cada uno ligado al pedido del que llegó)
-- cantidad_disponible es el stock ACTUAL: lo recibido menos lo vendido (detalles_ventas) y menos lo retirado
-- por pérdidas distintas de 'Rebaja', igual que lo deja la aplicación.
INSERT INTO LOTES (id_lote, codigo_lote, cantidad_disponible, fecha_vencimiento,
                   nit_proveedor, referencia_producto, id_empleado, fecha_recepcion, id_pedido) VALUES
  (1, 'L-2026-001', 192, '2027-06-30', '900123456-1', 'MED-L01', 4, now() - interval '58 days', 1),
  (2, 'L-2026-002', 147, '2027-03-15', '900123456-1', 'MED-L02', 4, now() - interval '58 days', 1),
  (3, 'L-2026-003', 118, '2027-09-01', '900123456-1', 'MED-L03', 4, now() - interval '58 days', 1),
  (4, 'L-2026-004',  59, '2027-01-20', '900234567-2', 'MED-C01', 4, now() - interval '53 days', 2),
  (5, 'L-2026-005',  78, '2027-02-28', '900234567-2', 'MED-C02', 4, now() - interval '53 days', 2),
  (6, 'L-2026-006',  39, '2026-12-31', '900234567-2', 'MED-C03', 4, now() - interval '53 days', 2),
  (7, 'L-2026-007', 498, '2028-01-01', '900345678-3', 'INS-01',  5, now() - interval '48 days', 3),
  (8, 'L-2026-008',  98, '2027-11-30', '900345678-3', 'INS-02',  5, now() - interval '48 days', 3),
  (9, 'L-2026-009', 200, '2028-06-30', '900345678-3', 'INS-03',  5, now() - interval '48 days', 3);

-- Recetas médicas (paciente, medicamento, cantidad prescrita y dosis diaria; vigentes 30 días)
--   1: Tramadol, máx. 400 mg/día  -> despachada 1 de 3 (parcial)
--   2: Alprazolam, máx. 4 mg/día  -> despachada 2 de 4 (parcial)
--   3, 4 y 5: sin usar
INSERT INTO RECETAS_MEDICAS (id_receta_medica, registro_medico, eps, id_cliente, referencia_producto,
                             cantidad_prescrita, dosis_diaria, fecha) VALUES
  (1, 'RM-10001', 'Sanitas',     6,  'MED-C01', 3, 200, now() - interval '16 days'),
  (2, 'RM-10002', 'Sura',        8,  'MED-C02', 4,   2, now() - interval '10 days'),
  (3, 'RM-10003', 'Nueva EPS',   7,  'MED-C03', 2,   4, now() - interval '5 days'),
  (4, 'RM-10004', 'Compensar',   9,  'MED-C04', 3,  60, now() - interval '4 days'),
  (5, 'RM-10005', 'Salud Total', 10, 'MED-C05', 2,   5, now() - interval '2 days');

-- Ventas
-- valor_total = suma de cantidad * precio_unitario de sus detalles
INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente, fecha) VALUES
  (1, 26800.00, 3, 6, now() - interval '20 days'),
  (2, 18500.00, 3, 6, now() - interval '15 days'),
  (3, 38300.00, 3, 7, now() - interval '10 days'),
  (4, 30400.00, 2, 8, now() - interval '8 days'),
  (5,  8500.00, 3, 9, now() - interval '3 days');

INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta) VALUES
  (1, 1, 2,  8500.00, NULL),
  (1, 2, 1,  9800.00, NULL),
  (2, 4, 1, 18500.00, 1),
  (3, 1, 3,  8500.00, NULL),
  (3, 3, 2,  6400.00, NULL),
  (4, 5, 2, 15200.00, 2),
  (5, 1, 1,  8500.00, NULL);

-- Pérdidas
-- valor_perdido = cantidad_perdida * precio del producto
-- accion debe ser una de las que reconoce la aplicación:
--   'Rebaja', 'Destruccion', 'Devolucion al proveedor', 'Donacion', 'Otra'
-- porcentaje_rebaja vale 0 y fecha_fin es NULL salvo en las pérdidas de acción 'Rebaja'
-- (la restricción perdida_rebaja_fecha_fin lo exige).
INSERT INTO PERDIDAS (id_perdida, valor_perdido, cantidad_perdida, accion, porcentaje_rebaja, fecha_fin,
                      id_lote, id_empleado, fecha) VALUES
  (1, 17000.00, 2, 'Destruccion',             0, NULL, 1, 4, now() - interval '30 days'),
  (2, 19600.00, 2, 'Devolucion al proveedor', 0, NULL, 2, 4, now() - interval '28 days'),
  (3, 21000.00, 1, 'Destruccion',             0, NULL, 6, 5, now() - interval '12 days'),
  (4,  1800.00, 2, 'Destruccion',             0, NULL, 7, 5, now() - interval '25 days'),
  (5, 48000.00, 2, 'Devolucion al proveedor', 0, NULL, 8, 4, now() - interval '22 days');

COMMIT;

-- Reubicar las secuencias de los ids autogenerados después de los ids insertados a mano,
-- para que la aplicación (INSERT sin id) no choque con estas filas.
SELECT setval(pg_get_serial_sequence('personas','id_persona'),              (SELECT MAX(id_persona) FROM personas));
SELECT setval(pg_get_serial_sequence('pedidos','id_pedido'),                (SELECT MAX(id_pedido) FROM pedidos));
SELECT setval(pg_get_serial_sequence('lotes','id_lote'),                    (SELECT MAX(id_lote) FROM lotes));
SELECT setval(pg_get_serial_sequence('recetas_medicas','id_receta_medica'), (SELECT MAX(id_receta_medica) FROM recetas_medicas));
SELECT setval(pg_get_serial_sequence('ventas','id_venta'),                  (SELECT MAX(id_venta) FROM ventas));
SELECT setval(pg_get_serial_sequence('perdidas','id_perdida'),              (SELECT MAX(id_perdida) FROM perdidas));


-- ============================================================================
-- CASO C: sentencias que el servidor DEBE rechazar.
-- Están comentadas para que este script corra completo sin errores.
-- Para la demostración, ejecutar de una en una (sin los "--").
-- ============================================================================

-- 1) CHECK: precio no positivo
-- INSERT INTO PRODUCTOS (referencia, nombre_comercial, precio, presentacion)
-- VALUES ('TST-01', 'Producto de prueba', -100, 'Unidad');
--   ERROR: new row for relation "productos" violates check constraint "producto_precio_positivo"

-- 2) UNIQUE: nombre comercial repetido
-- INSERT INTO PRODUCTOS (referencia, nombre_comercial, precio, presentacion)
-- VALUES ('TST-02', 'Ibuprofeno 400 mg', 5000, 'Unidad');
--   ERROR: duplicate key value violates unique constraint "producto_nombre_unico"

-- 3) FOREIGN KEY: cliente que no existe
-- INSERT INTO VENTAS (id_venta, valor_total, id_empleado, id_cliente)
-- VALUES (99, 1000, 3, 999);
--   ERROR: insert or update on table "ventas" violates foreign key constraint "venta_id_cliente_fkey"

-- 4) ON DELETE RESTRICT: borrar una receta que ya se usó en una venta
-- DELETE FROM RECETAS_MEDICAS WHERE id_receta_medica = 1;
--   ERROR: update or delete on table "recetas_medicas" violates foreign key
--   constraint "detalle_venta_id_receta_fkey" on table "detalles_ventas"

-- 5) CHECK: cantidad vendida en cero
-- INSERT INTO DETALLES_VENTAS (id_venta, id_lote, cantidad, precio_unitario, id_receta)
-- VALUES (5, 2, 0, 9800, NULL);
--   ERROR: new row for relation "detalles_ventas" violates check constraint "detalle_venta_cantidad_positiva"

-- 6) CHECK: una rebaja sin fecha de fin
-- INSERT INTO PERDIDAS (valor_perdido, cantidad_perdida, accion, porcentaje_rebaja, id_lote, id_empleado)
-- VALUES (0, 1, 'Rebaja', 10, 3, 4);
--   ERROR: new row for relation "perdidas" violates check constraint "perdida_rebaja_fecha_fin"

-- 7) ON DELETE RESTRICT: borrar un pedido del que ya llegó mercancía (lotes ligados)
-- DELETE FROM PEDIDOS WHERE id_pedido = 1;
--   ERROR: update or delete on table "pedidos" violates foreign key constraint "lote_id_pedido_fkey" on table "lotes"

-- Demostración de ON DELETE CASCADE (dentro de una transacción para no perder datos | Esta parte es ayuda de la IA):
-- BEGIN;
-- DELETE FROM ventas WHERE id_venta = 1;
-- SELECT * FROM DETALLES_VENTAS WHERE id_venta = 1;   -- 0 filas: se borraron con la venta
-- ROLLBACK;
