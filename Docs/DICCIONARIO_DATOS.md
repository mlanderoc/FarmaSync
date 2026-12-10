# Diccionario de datos

Generado a partir del esquema realmente implementado (PostgreSQL 16) y completado con el significado de negocio. La columna **Dato personal** marca lo que identifica a personas o revela su salud, con la medida que lo protege (ver `05_Seguridad.sql`).


## PERSONAS

Toda persona que interactúa con el sistema (supertipo de empleados y clientes).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_persona` | integer · identity | No | PK | Identificador interno autogenerado. | — |
| `nombre` | varchar(100) | No | — | Nombre completo. | **Personal**: Oculto al rol de análisis (sin acceso a la tabla ni en vistas) |
| `correo` | varchar(120) | Sí | — | Correo electrónico (debe contener @). | **Personal**: Oculto al rol de análisis |
| `telefono` | varchar(20) | Sí | — | Teléfono de contacto. | **Personal**: Oculto al rol de análisis |

## EMPLEADOS

Persona que trabaja en la droguería (especialización de PERSONAS).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_persona` | integer | No | PK; FK→PERSONAS.id_persona (CASCADE) | Persona que es empleado (PK y FK). | — |
| `cargo` | varchar(50) | No | — | Cargo; solo uno de los cinco válidos (CHECK). | — |
| `clave_hash` | varchar(200) | Sí | — | Hash PBKDF2 con sal de la contraseña. NULL = aún sin contraseña. | **Credencial**: Hash con sal (nunca texto plano); oculto al rol de análisis; no sale en ninguna vista |

## CLIENTES

Persona que compra (especialización de PERSONAS).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_persona` | integer | No | PK; FK→PERSONAS.id_persona (CASCADE) | Persona que es cliente (PK y FK). | — |

## PROVEEDORES

Empresa que surte mercancía.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `nit` | varchar(20) | No | PK | NIT del proveedor (identificador natural). | — |
| `nombre` | varchar(100) | No | — | Razón social. | — |
| `direccion` | varchar(150) | Sí | — | Dirección comercial. | — |
| `correo` | varchar(120) | Sí | — | Correo corporativo (debe contener @). | **Contacto empresarial**: Oculto al rol de análisis |
| `telefono` | varchar(20) | Sí | — | Teléfono corporativo. | **Contacto empresarial**: Oculto al rol de análisis |

## PRODUCTOS

Catálogo: todo lo que la droguería vende (supertipo de medicamentos e insumos).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `referencia` | varchar(30) | No | PK | Código interno del producto. | — |
| `nombre_comercial` | varchar(100) | No | — | Nombre con que se vende (único). | — |
| `precio` | numeric(12,2) | No | — | Precio de venta vigente por unidad de presentación (> 0). Sus cambios se auditan. | — |
| `presentacion` | varchar(60) | Sí | — | Empaque o forma de venta. | — |

## MEDICAMENTOS

Producto que es medicamento (especialización de PRODUCTOS).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `referencia_producto` | varchar(30) | No | PK; FK→PRODUCTOS.referencia (CASCADE) | Producto (PK y FK). | — |
| `principio_activo` | varchar(100) | No | — | Sustancia activa. | — |

## INSUMOS_MEDICOS

Producto que es insumo médico (especialización de PRODUCTOS).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `referencia_producto` | varchar(30) | No | PK; FK→PRODUCTOS.referencia (CASCADE) | Producto (PK y FK). | — |
| `material` | varchar(100) | Sí | — | Material principal. | — |

## MEDICAMENTOS_CONTROLADOS

Medicamento de control especial: exige receta para venderse.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `referencia_medicamento` | varchar(30) | No | PK; FK→MEDICAMENTOS.referencia_producto (CASCADE) | Medicamento (PK y FK). | — |
| `dosis_max` | varchar(50) | No | — | Dosis máxima diaria permitida (texto, p. ej. '400 mg/día'). | — |

## MEDICAMENTOS_LIBRES

Medicamento de venta libre.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `referencia_medicamento` | varchar(30) | No | PK; FK→MEDICAMENTOS.referencia_producto (CASCADE) | Medicamento (PK y FK). | — |
| `contraindicaciones` | varchar(300) | Sí | — | Contraindicaciones principales. | — |

## PEDIDOS

Orden de compra a un proveedor.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_pedido` | integer · identity | No | PK | Identificador autogenerado. | — |
| `estado` | varchar(30) | No | — | Pendiente, Parcial, Recibido o Cancelado. | — |
| `nit_proveedor` | varchar(20) | No | FK→PROVEEDORES.nit (RESTRICT) | Proveedor al que se pide. | — |
| `id_empleado` | integer | No | FK→EMPLEADOS.id_persona (RESTRICT) | Empleado que hizo el pedido. | — |
| `fecha` | timestamp · def. now() | No | — | Fecha y hora del pedido. | — |

## DETALLES_PEDIDOS

Línea de un pedido: producto y cantidad (resuelve la M:N pedido–producto).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_pedido` | integer | No | PK; FK→PEDIDOS.id_pedido (CASCADE) | Pedido (PK, FK). | — |
| `referencia_producto` | varchar(30) | No | PK; FK→PRODUCTOS.referencia (RESTRICT) | Producto pedido (PK, FK). | — |
| `cantidad` | integer | No | — | Unidades pedidas (> 0). | — |
| `cantidad_recibida` | integer | No | — | Unidades ya llegadas, 0 ≤ recibida ≤ pedida (permite entregas parciales). | — |

## LOTES

Unidades de un producto recibidas juntas, con un mismo vencimiento. Unidad de inventario y de venta.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_lote` | integer · identity | No | PK | Identificador autogenerado. | — |
| `codigo_lote` | varchar(30) | No | — | Código impreso por el fabricante (único). | — |
| `cantidad_disponible` | integer | No | — | Stock actual del lote (≥ 0). | — |
| `fecha_vencimiento` | date | No | — | Fecha desde la cual no se puede vender. | — |
| `nit_proveedor` | varchar(20) | No | FK→PROVEEDORES.nit (RESTRICT) | Proveedor del lote. | — |
| `referencia_producto` | varchar(30) | No | FK→PRODUCTOS.referencia (RESTRICT) | Producto del lote. | — |
| `id_empleado` | integer | No | FK→EMPLEADOS.id_persona (RESTRICT) | Empleado que lo recibió. | — |
| `fecha_recepcion` | timestamp · def. now() | No | — | Fecha y hora de llegada. | — |
| `id_pedido` | integer | Sí | FK→PEDIDOS.id_pedido (RESTRICT) | Pedido de origen; NULL = lote registrado a mano. | — |

## RECETAS_MEDICAS

Fórmula médica de un cliente para un medicamento; vale 30 días.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_receta_medica` | integer · identity | No | PK | Identificador autogenerado. | — |
| `registro_medico` | varchar(30) | No | — | Registro profesional del médico que prescribe (único). | **Sensible (salud)**: Oculto al rol de análisis; la app solo inserta y lee |
| `eps` | varchar(60) | Sí | — | Entidad prestadora de salud del paciente. | **Sensible (salud)**: Oculto al rol de análisis |
| `id_cliente` | integer | Sí | FK→CLIENTES.id_persona (RESTRICT) | Paciente. | **Sensible (salud)**: Vincula paciente–medicamento; en vistas solo aparece como código anónimo |
| `referencia_producto` | varchar(30) | Sí | FK→PRODUCTOS.referencia (RESTRICT) | Medicamento prescrito. | **Sensible (salud)**: Qué medicamento se le prescribió a quién; sin acceso para análisis |
| `cantidad_prescrita` | integer | Sí | — | Unidades prescritas (> 0). | — |
| `dosis_diaria` | numeric(10,2) | Sí | — | Dosis diaria indicada (> 0). | **Sensible (salud)**: Sin acceso para análisis |
| `fecha` | timestamp · def. now() | No | — | Emisión; inicio de los 30 días de vigencia. | — |

## VENTAS

Encabezado de una venta a un cliente.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_venta` | integer · identity | No | PK | Identificador autogenerado. | — |
| `valor_total` | numeric(12,2) | No | — | Suma de cantidad × precio_unitario de sus detalles (dato derivado guardado a propósito: ver decisión D-3). | — |
| `id_empleado` | integer | No | FK→EMPLEADOS.id_persona (RESTRICT) | Empleado que vendió. | — |
| `id_cliente` | integer | No | FK→CLIENTES.id_persona (RESTRICT) | Cliente. | — |
| `fecha` | timestamp · def. now() | No | — | Fecha y hora. | — |

## DETALLES_VENTAS

Línea de venta: lote del que salen las unidades (resuelve la M:N venta–lote).

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_venta` | integer | No | PK; FK→VENTAS.id_venta (CASCADE) | Venta (PK, FK). | — |
| `id_lote` | integer | No | PK; FK→LOTES.id_lote (RESTRICT) | Lote del que se despacha (PK, FK). | — |
| `cantidad` | integer | No | — | Unidades (> 0). | — |
| `precio_unitario` | numeric(12,2) | No | — | Precio al momento de vender (histórico, > 0). | — |
| `id_receta` | integer | Sí | FK→RECETAS_MEDICAS.id_receta_medica (RESTRICT) | Receta que respalda la línea; NULL si no la requiere. | — |

## PERDIDAS

Unidades que dejan de generar ingreso normal: destrucción, devolución, donación o rebaja.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_perdida` | integer · identity | No | PK | Identificador autogenerado. | — |
| `valor_perdido` | numeric(12,2) | No | — | Cantidad × precio (derivado, ≥ 0). | — |
| `cantidad_perdida` | integer | No | — | Unidades (> 0). | — |
| `accion` | varchar(100) | Sí | — | Rebaja, Destruccion, Devolucion al proveedor, Donacion u Otra. | — |
| `id_lote` | integer | No | FK→LOTES.id_lote (RESTRICT) | Lote afectado. | — |
| `id_empleado` | integer | No | FK→EMPLEADOS.id_persona (RESTRICT) | Empleado que registró. | — |
| `fecha` | timestamp · def. now() | No | — | Fecha y hora. | — |
| `porcentaje_rebaja` | numeric(5,2) | No | — | 0–99.99; solo > 0 en rebajas. | — |
| `fecha_fin` | date | Sí | — | Fin de la rebaja; solo las rebajas la tienen (CHECK). | — |

## AUDITORIA_PRECIOS

Bitácora de cambios de precio, escrita solo por el trigger trg_auditar_precio.

| Columna | Tipo | Nulo | Clave | Significado | Dato personal / protección |
|---|---|---|---|---|---|
| `id_auditoria` | integer · identity | No | PK | Identificador autogenerado. | — |
| `referencia_producto` | varchar(30) | No | FK→PRODUCTOS.referencia (RESTRICT) | Producto cuyo precio cambió. | — |
| `precio_anterior` | numeric(12,2) | No | — | Precio antes del cambio. | — |
| `precio_nuevo` | numeric(12,2) | No | — | Precio después del cambio. | — |
| `usuario_bd` | varchar(63) | No | — | Usuario de base de datos que hizo el cambio (session_user). | — |
| `usuario_app` | varchar(100) | Sí | — | Usuario de la aplicación, si la app lo declaró con SET app.usuario. | — |
| `fecha` | timestamp · def. now() | No | — | Momento del cambio. | — |
