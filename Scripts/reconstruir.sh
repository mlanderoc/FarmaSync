#!/usr/bin/env bash
# Reconstruye la base desde cero con las migraciones, en orden.
# Uso: cp .env.example .env  (llenar valores)  &&  ./scripts/reconstruir.sh
# ADVERTENCIA: borra y recrea la base PGDATABASE.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a

: "${PGDATABASE:?Defina PGDATABASE (ver .env.example)}"
: "${APP_DB_PASSWORD:?Defina APP_DB_PASSWORD}"
: "${ANALISTA_DB_PASSWORD:?Defina ANALISTA_DB_PASSWORD}"
ADMIN_DB="${ADMIN_DB:-postgres}"
PSQL="psql -v ON_ERROR_STOP=1 -q"

echo ">> Recreando la base $PGDATABASE"
$PSQL -d "$ADMIN_DB" -c "DROP DATABASE IF EXISTS \"$PGDATABASE\"" -c "CREATE DATABASE \"$PGDATABASE\""

for f in sql/01_Esquema.sql sql/02_Datos.sql sql/03_Procedimientos.sql sql/04_Triggers.sql; do
  echo ">> $f"; $PSQL -d "$PGDATABASE" -f "$f" >/dev/null
done
echo ">> sql/05_Seguridad.sql"
$PSQL -d "$PGDATABASE" -v app_password="$APP_DB_PASSWORD" \
      -v analista_password="$ANALISTA_DB_PASSWORD" -f sql/05_Seguridad.sql
echo ">> Listo: base $PGDATABASE reconstruida."
