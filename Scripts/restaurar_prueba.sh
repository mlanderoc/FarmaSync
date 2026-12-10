#!/usr/bin/env bash
# Prueba de restauración: restaura un respaldo en una base NUEVA y VACÍA y
# compara el número de filas de cada tabla contra la base original.
# Uso: ./scripts/restaurar_prueba.sh respaldos/farmasync_YYYYMMDD_HHMMSS.dump
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a

ARCHIVO="${1:?Uso: $0 <archivo.dump>}"
: "${PGDATABASE:?Defina PGDATABASE}"
ADMIN_DB="${ADMIN_DB:-postgres}"
RESTAURADA="${PGDATABASE}_restauracion"

( cd "$(dirname "$ARCHIVO")" && sha256sum -c "$(basename "$ARCHIVO").sha256" )

echo ">> Creando base vacía $RESTAURADA"
psql -q -d "$ADMIN_DB" -c "DROP DATABASE IF EXISTS \"$RESTAURADA\"" -c "CREATE DATABASE \"$RESTAURADA\""
# pg_dump no guarda los roles (son del clúster). Los privilegios del respaldo se
# conceden a estos dos roles de grupo: si el clúster es nuevo, hay que crearlos antes.
psql -q -d "$ADMIN_DB" <<'SQL'
SELECT 'CREATE ROLE rol_aplicacion NOLOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='rol_aplicacion') \gexec
SELECT 'CREATE ROLE rol_analista NOLOGIN'   WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='rol_analista')   \gexec
SQL
echo ">> Restaurando"
pg_restore --no-owner --exit-on-error -d "$RESTAURADA" "$ARCHIVO"

echo ">> Comparando filas (original vs restaurada)"
TABLAS=$(psql -At -d "$PGDATABASE" -c "SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY 1")
FALLOS=0
printf '%-26s %10s %10s  %s\n' TABLA ORIGINAL RESTAURADA ESTADO
for t in $TABLAS; do
  a=$(psql -At -d "$PGDATABASE" -c "SELECT count(*) FROM \"$t\"")
  b=$(psql -At -d "$RESTAURADA" -c "SELECT count(*) FROM \"$t\"")
  [ "$a" = "$b" ] && est=OK || { est=DIFERENTE; FALLOS=1; }
  printf '%-26s %10s %10s  %s\n' "$t" "$a" "$b" "$est"
done
echo ">> Objetos de lógica restaurados:"
psql -At -d "$RESTAURADA" -c "SELECT count(*)||' rutinas (funciones y procedimientos), '||(SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal)||' triggers, '||(SELECT count(*) FROM pg_views WHERE schemaname='public')||' vistas' FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'"
[ "$FALLOS" = 0 ] && echo "RESTAURACIÓN VERIFICADA" || { echo "FALLÓ LA VERIFICACIÓN"; exit 1; }
