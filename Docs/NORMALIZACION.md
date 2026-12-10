# Normalización: dependencias funcionales, claves y formas normales

**Método.** Para cada tabla: (1) las claves candidatas, (2) las dependencias funcionales (DF) que el dominio impone, (3) por qué cumple 3FN (todo atributo no clave depende de *la clave, toda la clave y nada más que la clave*), y (4) si cumple BCNF (todo determinante es clave candidata) o, si no, por qué se deja así.

Convención: `→` se lee "determina". Una columna con `UNIQUE` crea otra clave candidata.

## Tabla por tabla

| Tabla | Clave(s) candidata(s) | Dependencias funcionales | 3FN | BCNF |
|---|---|---|---|---|
| PERSONAS | `id_persona` | id_persona → nombre, correo, telefono | Los tres atributos dependen solo de la clave; no hay dependencias entre ellos (dos personas pueden compartir teléfono o nombre). | Sí |
| EMPLEADOS | `id_persona` | id_persona → cargo, clave_hash | Ambos dependen directamente de la persona. `cargo` no determina `clave_hash` ni al revés. | Sí |
| CLIENTES | `id_persona` | (ninguna fuera de la clave) | Todos los atributos son clave: 3FN trivial. | Sí |
| PROVEEDORES | `nit` | nit → nombre, direccion, correo, telefono | Dependen del NIT. `nombre` no se declara único, así que no determina nada. | Sí |
| PRODUCTOS | `referencia`, `nombre_comercial` (UNIQUE) | referencia → nombre_comercial, precio, presentacion; nombre_comercial → referencia, precio, presentacion | Los atributos no clave (precio, presentación) dependen de la clave, no de otro atributo no clave. | Sí: los dos determinantes son claves candidatas. |
| MEDICAMENTOS | `referencia_producto` | referencia_producto → principio_activo | Un solo atributo no clave. | Sí |
| INSUMOS_MEDICOS | `referencia_producto` | referencia_producto → material | Ídem. | Sí |
| MEDICAMENTOS_CONTROLADOS | `referencia_medicamento` | referencia_medicamento → dosis_max | Ídem. | Sí |
| MEDICAMENTOS_LIBRES | `referencia_medicamento` | referencia_medicamento → contraindicaciones | Ídem. | Sí |
| PEDIDOS | `id_pedido` | id_pedido → estado, nit_proveedor, id_empleado, fecha | Cada atributo describe al pedido; el proveedor y el empleado son claves foráneas (sus datos viven en su tabla, no aquí). | Sí |
| DETALLES_PEDIDOS | `(id_pedido, referencia_producto)` | (id_pedido, referencia_producto) → cantidad, cantidad_recibida | Ambas cantidades dependen de *la pareja completa* (la misma referencia en otro pedido tiene otra cantidad), así que no hay dependencia parcial (2FN) ni transitiva. | Sí |
| LOTES | `id_lote`, `codigo_lote` (UNIQUE) | id_lote → todos; codigo_lote → todos | Todo depende de la clave; el proveedor y el producto son claves foráneas. | Sí: los dos determinantes son claves candidatas. |
| RECETAS_MEDICAS | `id_receta_medica`, `registro_medico` (UNIQUE) | id_receta_medica → todos; registro_medico → todos | Una receta = un paciente + un medicamento + su cantidad y dosis. | Sí (ver nota N-2 sobre `eps`). |
| VENTAS | `id_venta` | id_venta → valor_total, id_empleado, id_cliente, fecha | Dependen de la venta. `valor_total` es además derivable de otra tabla (ver N-1). | Sí |
| DETALLES_VENTAS | `(id_venta, id_lote)` | (id_venta, id_lote) → cantidad, precio_unitario, id_receta | `precio_unitario` **no** depende solo de `id_lote`: el mismo lote se vende a precios distintos en fechas distintas; es el precio *de esa línea*. Sin dependencia parcial. | Sí |
| PERDIDAS | `id_perdida` | id_perdida → valor_perdido, cantidad_perdida, accion, id_lote, id_empleado, fecha, porcentaje_rebaja, fecha_fin | Dependen de la pérdida. `fecha_fin` y `porcentaje_rebaja` dependen de la pérdida (y el CHECK ata su presencia a `accion = 'Rebaja'`, una restricción, no una DF). | Sí |
| AUDITORIA_PRECIOS | `id_auditoria` | id_auditoria → referencia_producto, precio_anterior, precio_nuevo, usuario_bd, usuario_app, fecha | Cada fila es un evento; todo depende del evento. | Sí |

**Resultado: las 17 tablas están en 3FN y en BCNF**, mirando cada tabla por separado.

## Notas: redundancias que *no* viola ninguna tabla por sí sola

Una forma normal se evalúa dentro de una tabla; estas son redundancias **entre** tablas que conviene conocer y poder defender:

- **N-1. Datos derivados guardados.** `VENTAS.valor_total` = Σ(cantidad × precio_unitario) de sus líneas, y `PERDIDAS.valor_perdido` = cantidad × precio (× % si es rebaja). Se guardan a propósito: el total *facturado* es un hecho histórico, y evitan recalcular en cada reporte. Riesgo: que se desincronicen; lo calculan los procedimientos y se audita con  
  `SELECT * FROM ventas v WHERE valor_total <> (SELECT sum(cantidad*precio_unitario) FROM detalles_ventas d WHERE d.id_venta = v.id_venta);` (0 filas).
- **N-2. `RECETAS_MEDICAS.eps`.** Si la EPS fuera una propiedad *del cliente* (`id_cliente → eps`), estaría mal ubicada aquí (dependencia transitiva: receta → cliente → eps) y habría que moverla a CLIENTES. Se dejó en la receta porque se interpreta como *la EPS bajo la cual se emitió esa receta*, que puede cambiar entre recetas (el paciente cambia de EPS). **Supuesto del grupo a confirmar con el planteamiento de la Entrega 1.**
- **N-3. `LOTES.nit_proveedor` vs `PEDIDOS.nit_proveedor`.** Cuando un lote viene de un pedido (`id_pedido` no nulo), su proveedor debería ser el del pedido. Se guarda también en el lote porque hay lotes registrados a mano (`id_pedido` NULL). El procedimiento `recibir_mercancia` lo copia del pedido, pero ninguna restricción declarativa impide una inconsistencia si se inserta a mano.
- **N-4. `DETALLES_VENTAS.precio_unitario` vs `PRODUCTOS.precio`.** Copia deliberada del precio *al momento de vender* (hecho histórico); es la excepción típica y legítima a 3FN.
- **N-5. `PEDIDOS.estado`** es derivable de `DETALLES_PEDIDOS` (cantidad_recibida vs cantidad), salvo `Cancelado`. Lo mantiene `recibir_mercancia`.
- **N-6. `dosis_max` por producto.** Dos productos con el mismo principio activo repetirían la misma dosis máxima; como `principio_activo` está en otra tabla (MEDICAMENTOS), ninguna tabla incumple. Mejora posible: una tabla de principios activos.
