# FarmaSync

## Integrantes del proyecto

- Merlin Yelenis Landero Cuello
- Carlos Raúl Gómez Galvis
- Melany Piñeres Castro
- Juan Román Pedroza Hernández 
- Franco Cuello Villazón 
- Isaac Daniel Bonilla Guerra

## Sistema de Alertas Tempranas y Gestión de Inventario FEFO (first expired, first out) para Productos Farmacéuticos.

FarmaSync es un sistema de gestión de inventario orientado a una droguería, cuyo objetivo es mejorar el control de productos farmacéuticos mediante el seguimiento de lotes, fechas de vencimiento y rotación de inventario bajo el principio FEFO (First Expired, First Out).

## Descripción del proyecto

El proyecto busca solucionar problemas relacionados con el manejo manual del inventario, especialmente la falta de control sobre las fechas de vencimiento de los productos y sus respectivos lotes.

El sistema permitirá registrar y consultar información relacionada con:

- Productos.
- Lotes y fechas de vencimiento.
- Proveedores.
- Ventas.
- Empleados y sus roles
- Clientes.
- Alertas de vencimiento.
- Pérdidas por productos vencidos.

## Objetivo

Diseñar una base de datos que permita mejorar la trazabilidad de los productos, facilitar la rotación del inventario mediante FEFO y generar información útil para la toma de decisiones relacionadas con compras, ventas y productos próximos a vencer.

## Estado del proyecto: Entrega 3

La base se construye con las migraciones de `sql/`, en orden y sobre una base vacía:

| Archivo | Contenido |
|---|---|
| `Sql/01_Esquema.sql` | Tablas, claves, restricciones, políticas de borrado |
| `Sql/02_Datos.sql` | Datos de prueba ficticios |
| `Sql/03_Procedimientos.sql` | 3 procedimientos (`CALL`): `registrar_venta`, `recibir_mercancia`, `registrar_perdida`; 3 funciones, entre ellas `fn_lotes_por_vencer` (alertas de vencimiento) |
| `Sql/04_Triggers.sql` | Trigger de validación (receta, lote vencido) y de auditoría de precios |
| `Sql/05_Seguridad.sql` | Roles con privilegios mínimos y vistas sin datos personales |

## Mapa del repositorio

```
Sql/                migraciones vigentes (01 a 05)
Consultas/          consultas JOIN y preguntas de negocio FEFO
Tests/              demostraciones: funcionalidad, seguridad, transacciones, concurrencia, borrado
Scripts/            reconstruir.sh · respaldo.sh · restaurar_prueba.sh
Docs/               DOCUMENTACION_FINAL.md · diagramas/ (EER y relacional actualizados) · NORMALIZACION.md · DICCIONARIO_DATOS.md · GUIA_SUSTENTACION.md · evidencias/
Diagrama EER/       diagrama EER de la Entrega 1 + Diagrama_EER_Actualizado
Esquema relacional/ esquema de la Entrega 1 + Esquema_Relacional_Actualizado
Documentacion/      planteamiento del problema (Entregas 1 y 2)
Declaracion de IA/  declaración de uso de IA (Entrega 2)
Scripts de SQL/     scripts históricos de las Entregas 1 y 2 (ver su NOTA)
```

## Requisitos

PostgreSQL 16+ (`psql`, `pg_dump`, `pg_restore` en el PATH). Los scripts `.sh` son de Linux/macOS; en **Windows** úsenlos desde **Git Bash** (se instala con Git) o WSL. Para regenerar los diagramas: Graphviz (`dot`) y Python 3.

## Reconstruir y probar

```bash
cp .env.example .env     # completar contraseñas; .env NO se sube a Git
./scripts/reconstruir.sh
psql -d farmasync -f tests/06_Demo_Funcionalidad.sql
```

Documento principal: [`Docs/DOCUMENTACION_FINAL.md`](Docs/DOCUMENTACION_FINAL.md).

## Reglas del repositorio

- Una migración aplicada no se edita: se corrige con la siguiente.
- Sin credenciales ni datos personales reales en el repositorio.

## Link del repositorio

[`https://github.com/mlanderoc/FarmaSync/edit/main/README.md`](https://github.com/mlanderoc/FarmaSync/edit/main/README.md).
