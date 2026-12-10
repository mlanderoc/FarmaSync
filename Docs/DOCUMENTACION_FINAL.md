# FarmaSync — Sistema de Alertas Tempranas y Gestión de Inventario FEFO para una droguería
## Documentación final

**Base de Datos I · Proyecto Integrador · Entrega 3** · Universidad Popular del Cesar, Valledupar
Integrantes: Merlin Yelenis Landero Cuello · Carlos Raúl Gómez Galvis · Melany Piñeres Castro · Juan Román Pedroza Hernández · Franco Cuello Villazón · Isaac Daniel Bonilla Guerra
Motor: PostgreSQL 16 · Etiqueta de entrega: `entrega-final`

> **Para el grupo.** Quedan por completar los puntos marcados `[COMPLETAR]` (evidencias en su máquina, verificación real de la declaración de IA). El planteamiento, las preguntas de negocio y los supuestos de abajo son los de su documento de las Entregas 1 y 2 (`Documentacion/FarmaSync.pdf`), resumidos; el texto completo está en ese PDF.

---

## 1. Planteamiento del problema

**Organización.** Una droguería que dispensa medicamentos de venta libre, medicamentos bajo receta e insumos médicos, a clientes de mostrador y a pacientes con prescripción. Maneja varios cientos de referencias; recibe mercancía de proveedores cada semana o quincena y **una misma referencia llega en varios lotes, cada uno con su propia fecha de vencimiento**.

**Cómo se maneja hoy la información.** De forma manual y fragmentada: el ingreso se anota en hojas de Excel, en paralelo a un sistema de facturación que solo conoce totales y saldos genéricos, sin número de lote ni vencimiento.

**Problemas que eso causa.** (1) La mercancía se ubica en el estante sin mirar los vencimientos de lo que ya había; (2) en mostrador se despacha la unidad más accesible, no la que vence primero; (3) se compra "a ojo", sin datos de rotación. Resultado: productos que caducan en el estante sin venderse (pérdida económica), personal que revisa fechas a mano, riesgo sanitario y legal (productos vencidos en mostrador) y ninguna trazabilidad para saber cuánto cuestan las mermas ni qué proveedores entregan lotes de vida útil corta.

**Qué debe poder responder el sistema** (preguntas de negocio del grupo, todas respondidas en SQL en `consultas/consultas_negocio_fefo.sql`):

1. ¿Qué lotes de un producto están disponibles, ordenados por vencimiento? (orden FEFO)
2. ¿Qué productos tienen lotes que vencen en los próximos N días?
3. ¿Cuánto se perdió por caducidad en el último trimestre y qué proveedor lo suministró?
4. ¿Qué productos rotan lento y deben restringirse en próximas compras?
5. ¿Se cumple FEFO, o se venden lotes recientes habiendo lotes más antiguos disponibles?

**Supuestos adoptados** (Tabla I del planteamiento): el código de lote es único (en el esquema, globalmente: `codigo_lote UNIQUE`); un pedido puede recibirse parcialmente (`cantidad` vs `cantidad_recibida`); el sistema sugiere siempre el lote que vence primero (FEFO); **"próximo a vencer" = 90 días o menos**; la pérdida se calcula en unidades vencidas × costo de adquisición *(ver límite L-7: el esquema usa precio de venta)*; rotación lenta = ventas marginales frente al stock adquirido.

## 2. Modelo conceptual y esquema relacional

Los dos diagramas **actualizados al esquema vigente** están en [`diagramas/`](diagramas/) (explicación y decisiones en [`diagramas/README.md`](diagramas/README.md)):

**Diagrama EER conceptual** — entidades débiles, especializaciones, cardinalidades (mín,máx):

![Diagrama EER de FarmaSync](diagramas/eer_farmasync.png)

**Esquema relacional** — columnas, claves y política `ON DELETE`, generado del catálogo de la base:

![Esquema relacional de FarmaSync](diagramas/esquema_relacional.png)

Versiones vectoriales (`.svg`) y fuentes editables (`.dot`) en la misma carpeta. Los diagramas de la Entrega 1 (`Diagrama EER/Diagrama_EER.jpeg`, `Esquema relacional/Esquema Relacional.png`) se conservan como historial; no incluyen lo agregado después (fechas, `id_pedido` en lotes, datos de la receta, cantidades de pedidos y la tabla de auditoría).

**Decisiones del EER:** especializaciones de productos y medicamentos disjuntas y totales; la de personas, solapada (un empleado puede ser también cliente); DETALLES_PEDIDOS y DETALLES_VENTAS son entidades débiles; `valor_total` y `valor_perdido` son atributos derivados guardados (D-3). Las cardinalidades (1,N) de pedido→líneas y venta→líneas son reglas conceptuales que cumplen los procedimientos, no el esquema por sí solo.

El esquema relacional completo (claves primarias, foráneas y políticas de borrado) está en `sql/01_Esquema.sql` y, columna por columna, en [`DICCIONARIO_DATOS.md`](DICCIONARIO_DATOS.md).

### Políticas de borrado (24 claves foráneas: 8 CASCADE y 16 RESTRICT)

| Política | Dónde | Criterio |
|---|---|---|
| **CASCADE** (8) | PERSONAS→EMPLEADOS/CLIENTES; PRODUCTOS→MEDICAMENTOS/INSUMOS_MEDICOS; MEDICAMENTOS→CONTROLADOS/LIBRES; PEDIDOS→DETALLES_PEDIDOS; VENTAS→DETALLES_VENTAS | La fila hija no tiene sentido sin el padre: es una especialización (herencia) o una línea de detalle. |
| **RESTRICT** (16) | Todo lo demás: proveedor/empleado/producto → pedidos, lotes, ventas, pérdidas; lote → detalles de venta y pérdidas; pedido → lotes; receta → detalles de venta; cliente/producto → recetas; producto → auditoría de precios (23 FK en `01_Esquema.sql` + 1 de la auditoría en `04_Triggers.sql`) | Es historial, trazabilidad sanitaria o respaldo legal: no puede perderse. |
| SET NULL / anular | Ninguna | `detalles_ventas.id_receta` admite NULL (venta sin receta) pero **la FK es RESTRICT**, no "anular". |

> **Inconsistencia a corregir en su documentación anterior.** El README de `Esquema relacional/` dice que Receta→Detalle_venta es `ANULAR` (SET NULL); el PDF y el esquema real usan `RESTRICT`, que es lo correcto para una receta que respalda legalmente una venta. Digan `RESTRICT` en todos lados.

**Verificación** (`tests/12_Politicas_Borrado.sql`, cada prueba en una transacción con `ROLLBACK`; resultados en `docs/evidencias/11_politicas_borrado.txt`): las 8 CASCADE y las RESTRICT (13 casos representativos) se comportan según el diseño. Cambios frente a la "Tabla V" del PDF de la Entrega 2, porque desde entonces se agregaron tres claves foráneas (`lotes.id_pedido`, `recetas_medicas.id_cliente`, `recetas_medicas.referencia_producto`, las tres RESTRICT):

- El cliente 10 ya **no** se puede borrar (tiene recetas), y el producto MED-C05 tampoco (tiene una receta).
- El pedido 1 ya **no** se puede borrar: sus lotes apuntan a él. Con esto desaparece la limitación que su PDF llamaba "desacoplamiento entre lotes y pedidos".


## 3. Consultas con JOIN (`consultas/consultas_join.sql`)

Cada consulta lleva escrita su pregunta de negocio y las filas esperadas con su porqué. Verificadas a mano contra los datos semilla (`docs/evidencias/07_consultas_join.txt`).

| # | Pregunta del negocio | Técnica | Resultado verificado |
|---|---|---|---|
| C1 | ¿Qué lotes hay, de qué producto y qué proveedor los surtió? | **JOIN de tres tablas** (LOTES, PRODUCTOS, PROVEEDORES) | 9 filas, una por lote (las FK son NOT NULL, el INNER JOIN no pierde ninguna). |
| C2 | ¿Cuántas compras y cuánto dinero acumula cada cliente, incluidos los que nunca compraron? | **LEFT JOIN que conserva a los que no tienen ninguno** + `count(v.id_venta)` | 5 filas; Camilo Núñez con 0 compras. Variante anti-join: solo él. |
| C3 | ¿Cuántos pedidos *pendientes* tiene cada proveedor, incluidos los que no tienen? | **Condición sobre la tabla de la derecha en el `ON`** | 5 filas; solo Distribuciones Salud Total con 1. C3b muestra el mismo filtro en el `WHERE`: devuelve 1 fila y pierde a los demás. |
| C4 | ¿Cuánto queda de cada receta y cuáles no se han usado? | Varias tablas + LEFT JOIN + agregación | 5 recetas; las tres sin usar con 0 despachadas. |
| C5 | ¿Cuánto vendió cada empleado? | Reunir *antes* de agregar infla totales | Correcto: Marta Ruiz 92.100 (26.800+18.500+38.300+8.500). Incorrecto: 157.200. |

### Preguntas de negocio de FarmaSync (`consultas/consultas_negocio_fefo.sql`)

| # | Pregunta (del planteamiento) | Cómo se responde | Verificación |
|---|---|---|---|
| N1 | Lotes disponibles de un producto, por vencimiento | Filtro por producto + `ORDER BY fecha_vencimiento` | MED-L01: 1 lote, 192 u. |
| N2 | Productos con lotes que vencen en N días | `fn_lotes_por_vencer(90)` (ventana configurable) | 3 lotes a 90 días; 1 a 30 días (Clonazepam, 21 días). |
| N3 | Pérdidas del último trimestre y proveedor | LEFT JOIN desde PROVEEDORES con el filtro en el `ON` | Total 107.400 = 49.800 + 36.600 + 21.000; dos proveedores en 0. |
| N4 | Rotación lenta | Dos subconsultas agregadas (ventas y bodega) para no inflar sumas; rotación = vendido / (vendido + bodega + retirado) | 9 productos; los de rotación 0 % son los candidatos a restringir. |
| N5 | ¿Se cumple FEFO? | Auto-reunión de LOTES: otro lote del mismo producto que vencía antes, ya estaba en bodega y aún tiene unidades | 0 incumplimientos en la semilla; N5b crea un lote anterior en una transacción y detecta las 3 ventas de MED-L01. |

**Para explicar las filas:** un INNER JOIN conserva solo las parejas que cumplen el `ON`; un LEFT JOIN conserva todas las filas de la izquierda y rellena con NULL lo que no encuentra pareja. Una condición en el `ON` decide *con qué* se une; una condición en el `WHERE` decide *qué filas sobreviven* después de unir, y por eso un `WHERE` sobre la tabla derecha elimina los NULL que el LEFT JOIN acababa de conservar.

## 4. Normalización

Dependencias funcionales, claves, justificación de 3FN y de BCNF **de las 17 tablas**, más las redundancias entre tablas y su porqué: ver [`NORMALIZACION.md`](NORMALIZACION.md). Resumen: todas están en 3FN y BCNF vistas una a una; las excepciones deliberadas son datos derivados (`VENTAS.valor_total`, `PERDIDAS.valor_perdido`) y el precio histórico copiado en `DETALLES_VENTAS`.

## 5. Decisiones y compromisos

| # | Decisión | Porqué | Costo / alternativa |
|---|---|---|---|
| D-1 | Especializaciones en tablas aparte con PK = FK al supertipo. | Los atributos propios no aplican a todos los productos; evita columnas NULL. | Más reuniones para ver un producto completo. |
| D-2 | CASCADE en especializaciones/líneas; RESTRICT en historial. | Una venta o un lote son evidencia (en controlados, obligación legal). | "Borrar" un empleado exige desactivarlo, no eliminarlo. |
| D-3 | `valor_total` y `valor_perdido` guardados aunque son derivables. | El total facturado es un hecho histórico; evita recalcular en reportes. | Riesgo de desincronía; lo calculan los procedimientos y se audita con una consulta (NORMALIZACION N-1). |
| D-4 | Stock en `lotes.cantidad_disponible`, descontado por `registrar_venta` y `registrar_perdida`, **no** por trigger. | La aplicación ya descuenta stock; un trigger lo duplicaría. | Una inserción directa en DETALLES_VENTAS no descuenta (límite L-1). |
| D-5 | Reglas de receta en un **trigger**, no solo en la app ni en el procedimiento. | Cruzan 4 tablas y son obligación legal: deben cumplirse escriba quien escriba. | Unas consultas extra por línea. |
| D-6 | Ventas despachadas por **FEFO**. | Reduce pérdidas por vencimiento. | Lo sostiene el índice parcial `idx_lotes_fefo`. |
| D-7 | Bitácora de precios escrita por trigger `SECURITY DEFINER`. | La app no necesita (ni tiene) permiso sobre la bitácora. | Función con privilegios elevados: `search_path` fijo y nadie con EXECUTE directo. |
| D-8 | El analista ve solo **vistas** sin datos personales. | Mínimo privilegio. | Mantener las vistas si cambia el esquema. |

## 6. Procedimientos (`sql/03_Procedimientos.sql`)

Los tres se ejecutan con **`CALL`**, comprueban que exista lo que reciben y fallan con `RAISE EXCEPTION` y un mensaje claro. **Ningún parámetro se llama como una columna**: todos empiezan por `p_` (y las variables por `v_`), porque dentro de PL/pgSQL un parámetro llamado igual que una columna produce ambigüedades.

| Procedimiento | Qué hace | Qué comprueba antes (y falla si no) |
|---|---|---|
| `registrar_venta(p_id_empleado, p_id_cliente, p_items jsonb, INOUT p_id_venta)` | Crea la venta, elige lotes FEFO, crea las líneas, descuenta stock y fija el total. | Ítems no vacíos y sin referencia repetida; existe el empleado; existe el cliente; existe cada producto; cantidades > 0; hay stock suficiente. Las reglas de receta las impone el trigger. |
| `recibir_mercancia(p_id_pedido, p_referencia, p_cantidad, p_codigo_lote, p_fecha_vencimiento, p_id_empleado, INOUT p_id_lote)` | Crea el lote, suma lo recibido y deja el pedido en `Parcial` o `Recibido`. | Existe el pedido y no está `Cancelado`/`Recibido`; existe el empleado; el producto es del pedido; no se recibe más de lo pendiente; el lote no viene vencido; el código de lote no existe. |
| `registrar_perdida(p_id_lote, p_cantidad, p_accion, p_id_empleado, p_porcentaje_rebaja, p_fecha_fin, INOUT p_id_perdida)` | Registra la pérdida, calcula su valor y retira las unidades (salvo en rebajas). | Acción válida; existe el empleado; existe el lote; cantidad ≤ stock; una rebaja exige porcentaje (0–100) y fecha de fin futura; las demás acciones no admiten ni porcentaje ni fecha. |

```sql
CALL registrar_venta(3, 6, '[{"referencia":"MED-L01","cantidad":2},
                             {"referencia":"MED-C01","cantidad":1,"id_receta":1}]'::jsonb);
CALL recibir_mercancia(4, 'MED-L04', 60, 'L-2026-010', '2028-05-31', 4);
CALL registrar_perdida(2, 10, 'Rebaja', 4, 20, CURRENT_DATE + 15);
```

Supuesto a confirmar con la aplicación: en una **rebaja** el valor perdido se calcula como cantidad × precio × porcentaje / 100 y las unidades no salen del lote.

También hay tres funciones auxiliares: `fn_stock_disponible(referencia)` (SQL), `fn_receta_saldo(id_receta, en)` (PL/pgSQL) y `fn_lotes_por_vencer(p_dias DEFAULT 90)` (PL/pgSQL, las **alertas de vencimiento** que dan nombre al proyecto).

## 7. Disparadores (`sql/04_Triggers.sql`)

| | `trg_validar_detalle_venta` | `trg_auditar_precio` |
|---|---|---|
| Tipo | **BEFORE** INSERT OR UPDATE OF (id_venta, id_lote, cantidad, id_receta) en DETALLES_VENTAS | **AFTER** UPDATE OF precio en PRODUCTOS |
| Qué hace | **Rechaza** con `RAISE EXCEPTION`: lote vencido; controlado sin receta; receta de otro cliente o producto; receta vencida (30 días); despachar más de lo prescrito. | **Registra** en `AUDITORIA_PRECIOS` precio anterior y nuevo, usuario de BD (`session_user`), usuario de la app (opcional) y fecha. |
| ¿Por qué ese momento? | **BEFORE**: debe rechazar *antes* de que la fila se escriba; con AFTER habría que escribir y deshacer. | **AFTER**: la bitácora debe reflejar un cambio que de verdad ocurrió (la fila ya pasó sus restricciones); si luego algo falla, el registro se deshace junto con el cambio. |
| ¿Por fila o por sentencia? | **Por fila** (`FOR EACH ROW`): cada línea tiene su lote, su receta y su cantidad, y necesita `NEW`; un `INSERT` de varias líneas debe validarse línea a línea y acumulando lo despachado. Un trigger por sentencia no ve `NEW`. | **Por fila**: un `UPDATE productos SET precio = precio * 1.05` cambia muchas filas y cada una necesita su propia fila de bitácora con `OLD` y `NEW`. Además `WHEN (OLD.precio IS DISTINCT FROM NEW.precio)` evita registrar actualizaciones que no cambian el precio. |
| ¿Hay que aplazarlo? | **No.** Debe verificarse en el momento de insertar cada línea, porque la siguiente línea de la misma venta depende de lo ya despachado. (Solo los *constraint triggers* AFTER pueden aplazarse; aquí un aplazamiento retrasaría el error sin ganar nada.) | **No.** Escribe en la misma transacción, así que confirma o se deshace junto con el `UPDATE`. Aplazarlo solo serviría para registrar una vez el valor *final* si se cambia el precio varias veces en una transacción; no es un requisito. |
| Por qué no basta un CHECK/FK | Compara con otras tablas (lote, venta, receta, despachos previos); un CHECK solo ve su fila. | La historia de cambios no es expresable declarativamente. |

Detalle: el trigger de validación bloquea la receta (`FOR UPDATE`) para que dos ventas simultáneas no se repartan el mismo saldo (ver §9).

## 8. Transacciones (`tests/09_Transacciones.sql`)

| Transacción | Qué hace | Qué queda | Evidencia |
|---|---|---|---|
| **T1 — COMMIT** | `BEGIN; CALL registrar_venta(...); COMMIT;` | La venta, las líneas y el stock descontado (6 ventas, stock 190). Permanente y visible para otras sesiones. | `08_transacciones.txt` |
| **T2 — ROLLBACK** | Vende 3 unidades, se ve el efecto dentro (7 ventas, stock 187) y `ROLLBACK;` | Nada: vuelve a 6 ventas y stock 190. (La secuencia `identity` **no** se revierte: el siguiente `id_venta` saltará un número.) | ídem |
| **T3 — ROLLBACK TO SAVEPOINT** | A: recibir mercancía · `SAVEPOINT` · B: destruir 1 unidad · sentencia que **falla** · `ROLLBACK TO SAVEPOINT` · C: otra pérdida · `COMMIT` | Quedan **A y C**; **B se deshizo** (stock 190, sin la destrucción). | ídem |
| T4 (bonificación) | Una sentencia buena y otra que falla, `COMMIT` | **Nada**: tras un error la transacción queda *abortada* ("commands ignored until end of transaction block") y el `COMMIT` actúa como `ROLLBACK`. | ídem |

**Qué pasa si una sentencia falla:** en PostgreSQL, el error aborta la transacción *entera*; no se puede "seguir y confirmar lo bueno". Solo se puede volver a un `SAVEPOINT` (que deshace lo hecho desde él y rehabilita la transacción) o deshacerla toda. Un `CALL` que lanza excepción deshace todo lo que ese `CALL` había hecho.

**Sin transacción** (`tests/06_Demo_Funcionalidad.sql`, final): vender 250 unidades de un lote con 200, con sentencias sueltas, deja una venta fantasma facturada y el stock sin descontar; con `registrar_venta`, una venta cuyo segundo ítem falla no deja ni venta, ni líneas, ni stock descontado.

## 9. Dos usuarios a la vez: anomalías y aislamiento

PostgreSQL ofrece `READ COMMITTED` (por defecto), `REPEATABLE READ` y `SERIALIZABLE`. Dos anomalías reales de este sistema, **ambas reproducidas**:

### Anomalía 1 — actualización perdida (`tests/10_aislamiento.sh`)
Dos cajeros venden 1 unidad del mismo lote (stock 100; correcto: 98). Si la aplicación **lee** el stock, calcula y **escribe un valor absoluto**:

| Caso | Resultado |
|---|---|
| `READ COMMITTED` + leer/escribir absoluto | **99**: una venta se perdió. |
| `REPEATABLE READ` + mismo patrón | La 2.ª sesión falla con `could not serialize access due to concurrent update`; al reintentar queda 98. **Este nivel la evita.** |
| `READ COMMITTED` + `UPDATE ... SET cantidad_disponible = cantidad_disponible - 1` | **98**, correcto. Es lo que hacen los procedimientos (además bloquean con `FOR UPDATE`). |

### Anomalía 2 — receta sobre-despachada (escritura sesgada / fantasma) (`tests/11_receta_concurrente.sh`)
Receta 1: 3 prescritas, 1 despachada (saldo 2). Dos cajeros despachan 2 cada uno a la vez (correcto: total 3).

| Nivel | Sin el bloqueo del trigger (experimento) | Con el trigger real |
|---|---|---|
| `READ COMMITTED` | **5** (anomalía) | **3**: la 2.ª espera por el bloqueo, relee y se rechaza por saldo. |
| `REPEATABLE READ` | **5** (anomalía) | **1**: el trigger **rechaza ambas** ventas con un mensaje claro. Sin esa defensa el bloqueo no basta, porque la 2.ª sesión conserva su fotografía vieja de los datos y daría 5. |
| `SERIALIZABLE` | **3**: PostgreSQL aborta una (`could not serialize access`, reintentable) | **3** |

**Conclusión:** la anomalía 2 la evita el bloqueo del trigger en el nivel por defecto (`READ COMMITTED`) y `SERIALIZABLE` (con reintento al recibir el error 40001). En `REPEATABLE READ` el bloqueo no basta, así que el trigger **falla cerrado**: rechaza las ventas con receta en ese nivel (`feature_not_supported`) en vez de arriesgar un sobre-despacho. Las filas insertadas por cada sesión son distintas, por eso no hay conflicto de escritura que detecte `REPEATABLE READ`: es el caso clásico de *write skew*.

## 10. Seguridad (`sql/05_Seguridad.sql`)

### Roles y privilegios

| Rol | Login | Puede | No puede |
|---|---|---|---|
| `rol_aplicacion` | `app_farmasync` | CRUD de datos maestros y pedidos; INSERT/SELECT de ventas, líneas, recetas y pérdidas; modificar *solo* `lotes.cantidad_disponible` y `ventas.valor_total`; ejecutar los tres procedimientos (`CALL`) y las funciones. | Borrar ni editar historial de ventas; leer/escribir la bitácora; ejecutar funciones de trigger; crear objetos. |
| `rol_analista` | `analista_farmasync` | `SELECT` sobre `v_ventas_analisis`, `v_inventario_estado`, `v_perdidas_analisis`; ejecutar `fn_stock_disponible` y `fn_lotes_por_vencer`, que son `SECURITY DEFINER` (solo devuelven datos de producto y lote, nunca personales) porque el analista no puede leer las tablas base. | Leer cualquier tabla base; escribir; ver datos personales. |

`PUBLIC` pierde todo acceso a tablas, secuencias, funciones y a conectarse a la base. Cada afirmación de esta tabla se probó con inicios de sesión reales (`docs/evidencias/05` y `06`).

### Datos personales identificados y su protección

| Dato | Dónde | Clase | Medida |
|---|---|---|---|
| nombre, correo, teléfono | PERSONAS | Personal | Sin acceso para el analista; las vistas no los incluyen. |
| correo, teléfono | PROVEEDORES | Contacto empresarial | Igual. |
| clave_hash | EMPLEADOS | Credencial | Hash PBKDF2 con sal (nunca texto plano); sin acceso para el analista; fuera de todas las vistas. |
| registro_medico, eps, paciente–medicamento–dosis | RECETAS_MEDICAS | **Sensible (salud)** | Sin acceso para el analista; la app solo inserta y lee; en vistas el cliente es un código anónimo y la receta solo un booleano `con_receta`. |

En Colombia, los datos de salud son **datos sensibles** bajo la Ley 1581 de 2012 (habeas data); por eso se separan y se minimizan. `[Si el grupo lo desea, verificar con el docente cómo citar la norma.]`

### Credenciales fuera del repositorio

Las contraseñas de los roles se pasan por variables de entorno (`.env`, ignorado por Git; plantilla en `.env.example`) y entran a PostgreSQL con `psql -v`. Ningún script las contiene. Los datos semilla son ficticios.

## 11. Operación: respaldos

| Aspecto | Plan |
|---|---|
| Comando | `scripts/respaldo.sh` → `pg_dump --format=custom` + suma SHA-256 + verificación con `pg_restore --list`. |
| Frecuencia | Diaria a las 2:00 a. m. (cron): `0 2 * * * cd /ruta/repo && ./scripts/respaldo.sh >> respaldos/respaldo.log 2>&1`. Pérdida máxima aceptada (RPO): 24 h. Si el negocio exige menos, añadir archivado de WAL (copia continua). |
| Retención | 14 días diarios (variable `RETENCION_DIAS`); se propone conservar además una copia semanal por 8 semanas. |
| Dónde | Copia local en `BACKUP_DIR` **y** una segunda copia en otra máquina o almacenamiento en la nube. Los archivos contienen datos personales y de salud: permisos `600` (el script usa `umask 077`) y, al sacarlos del servidor, cifrarlos (p. ej. `gpg --symmetric`). |
| Roles | `pg_dump` no guarda roles. El script de restauración crea antes los dos roles de grupo; los usuarios de login se recrean con `05_Seguridad.sql` o a mano. |
| Prueba | `scripts/restaurar_prueba.sh archivo.dump`: restaura en una **base nueva y vacía** y compara el número de filas de cada tabla con la original. Debe ejecutarse al menos una vez al mes: un respaldo no probado no es un respaldo. |

**Evidencia:** `docs/evidencias/02_respaldo.txt` y `03_restauracion.txt` (17 tablas coinciden fila por fila; 8 rutinas —3 funciones, 3 procedimientos y 2 funciones de trigger—, 2 triggers y 3 vistas restauradas). Además se comprobó que restaurar en un clúster sin los roles falla con `role "rol_aplicacion" does not exist`, de ahí el paso previo del script.

> **`[COMPLETAR]` Reemplacen estas evidencias por las de su propia máquina:** ejecuten los tres scripts y guarden la salida en `docs/evidencias/`. Lo que ven hoy fue generado en un entorno de prueba.

### Límites conocidos (honestidad técnica)

- **L-1.** Si la aplicación inserta líneas de venta directamente (sin `registrar_venta`), el trigger valida las reglas de receta y vencimiento, pero el descuento de stock sigue siendo responsabilidad de la app. Recomendado: que la app llame al procedimiento.
- **L-2.** `dosis_max` y `dosis_diaria` no se comparan (la primera es texto libre como `'400 mg/día'`).
- **L-3.** `perdidas.accion` es texto libre en la tabla: la lista de acciones válidas la impone `registrar_perdida`, no un CHECK. Mejora futura: un CHECK.
- **L-7. Costo vs. precio en las mermas.** El planteamiento define la pérdida como unidades × **costo de adquisición**, pero el esquema no guarda costo: `perdidas.valor_perdido` = cantidad × **precio de venta**. Por eso las cifras de N3 son una cota superior. Solución futura: agregar `costo_unitario` a LOTES.
- **L-8. Borrar una venta no devuelve el stock** (limitación que ya señalaba su PDF): el `CASCADE` elimina las líneas pero no reintegra `cantidad_disponible`. Mitigación implementada: `rol_aplicacion` **no tiene `DELETE`** sobre VENTAS ni DETALLES_VENTAS; las ventas no se borran desde la aplicación. Trabajo futuro (el del PDF): un procedimiento de anulación que reintegre el stock y un borrado lógico (`activo`) para productos.
- **L-6.** El bloqueo de recetas protege en `READ COMMITTED` y `SERIALIZABLE`; en `REPEATABLE READ` el trigger rechaza las ventas con receta a propósito (ver §9). Una aplicación que fije ese nivel no podrá vender con receta.
- **L-4.** La aplicación usa un solo usuario de BD; la bitácora identifica al usuario de la app solo si la app ejecuta `SET app.usuario = '...'`.
- **L-5.** Los privilegios del rol de la aplicación son un supuesto de mínimo privilegio sobre lo que la app necesita; si la app requiere más, se amplía puntualmente y se documenta.

## 12. Reproducibilidad

```bash
cp .env.example .env        # completar contraseñas (no se sube a Git)
./scripts/reconstruir.sh    # recrea la base: 01 -> 05 (sobre base vacía, en orden)
psql -d farmasync -f consultas/consultas_join.sql         # §3
psql -d farmasync -f consultas/consultas_negocio_fefo.sql  # §3, preguntas FEFO
psql -d farmasync -f tests/12_Politicas_Borrado.sql        # §2, políticas de borrado
psql -d farmasync -f tests/06_Demo_Funcionalidad.sql      # procedimientos fallando, triggers actuando
PGPASSWORD=… psql -h localhost -U analista_farmasync -d farmasync -f tests/07_Demo_Seguridad_analista.sql
PGPASSWORD=… psql -h localhost -U app_farmasync      -d farmasync -f tests/08_Demo_Seguridad_app.sql
```

**Fechas de la semilla.** `02_Datos.sql` fija vencimientos absolutos (p. ej. el lote de Clonazepam vence el **2026-12-31**, otros en 2027). Las ventas y recetas usan fechas relativas a hoy, pero esos vencimientos no: después de esas fechas cambian los resultados de las alertas (N2), el stock vendible y algunas demos. **Revisen la fecha del equipo antes de sustentar.**

Los guiones `06`, `09`, `10` y `11` modifican datos: **reconstruyan la base antes de cada uno** (`./scripts/reconstruir.sh`). Para `10` y `11` hace falta ejecutar los `.sh` desde la raíz del repo; abren dos sesiones simultáneas.

## 13. Declaración de uso de inteligencia artificial `[VERIFICAR Y COMPLETAR: debe ser veraz]`

> Borrador. Cada afirmación debe corresponder a lo que el grupo realmente hizo. Conserva lo declarado en la entrega anterior (`Declaracion de IA/Declaracion del uso de la IA.pdf`).

**Herramienta:** Claude (Anthropic).

**Entregas 1 y 2** (según la declaración ya presentada): explicar conceptos (restricciones y tipos de datos) para poder justificar cada decisión; corregir errores de sintaxis en los scripts SQL; generar parte de los datos de prueba; revisar las políticas de borrado y proponer las sentencias de prueba; investigar cuándo conviene cada política `ON DELETE`.

**Entrega 3:**

| Parte | Qué se hizo con la IA | Qué es del grupo |
|---|---|---|
| `sql/03_Procedimientos.sql`, `sql/04_Triggers.sql`, `sql/05_Seguridad.sql` | Borrador de los tres procedimientos, las funciones, los dos triggers, los roles, privilegios y vistas. | El esquema y los datos (`01_Esquema.sql`, `02_Datos.sql`) y las reglas de negocio (30 días de la receta, FEFO, 90 días de alerta, controlados exigen receta). |
| `consultas/`, `tests/` | Borrador de las consultas con JOIN, las respuestas SQL a las preguntas de negocio del grupo, y los guiones de pruebas (borrado, transacciones, concurrencia). | Las preguntas de negocio y los supuestos (Entrega 1). |
| `scripts/` | Scripts de reconstrucción, respaldo y restauración de prueba. | — |
| `docs/` | Normalización de las 17 tablas, diccionario de datos (generado desde el esquema), esta documentación y la guía de sustentación. | Planteamiento, EER y esquema relacional (Entrega 1). |

**Cómo se verificó:** `[COMPLETAR con lo que realmente hicieron. Ejemplo: cada integrante reconstruyó la base con ./scripts/reconstruir.sh y ejecutó los guiones de tests/; se provocó cada error esperado de procedimientos y triggers; se comprobaron los roles con inicios de sesión reales; se restauró un respaldo en una base vacía y se compararon filas; se revisó la normalización contra el esquema; cada integrante explicó al grupo la parte que le tocó.]`

**Datos personales:** no se pegaron datos personales reales en ninguna herramienta; todos los datos son ficticios.
