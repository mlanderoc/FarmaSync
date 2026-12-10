#!/usr/bin/env bash
# Respaldo lógico de la base: formato personalizado (comprimido, permite restaurar
# tablas sueltas), con suma de verificación y rotación de copias antiguas.
# Autenticación: ~/.pgpass o PGPASSWORD en el entorno. NUNCA la contraseña aquí.
# Programación sugerida (cron, 2:00 a.m. todos los días):
#   0 2 * * *  cd /ruta/al/repo && ./scripts/respaldo.sh >> respaldos/respaldo.log 2>&1
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a

: "${PGDATABASE:?Defina PGDATABASE}"
DESTINO="${BACKUP_DIR:-./respaldos}"      # en producción: disco/servidor distinto al de la base
RETENCION_DIAS="${RETENCION_DIAS:-14}"
mkdir -p "$DESTINO"; umask 077            # solo el dueño lee las copias (contienen datos personales)

ARCHIVO="$DESTINO/${PGDATABASE}_$(date +%Y%m%d_%H%M%S).dump"
echo "[$(date -Is)] Respaldando $PGDATABASE -> $ARCHIVO"
pg_dump --format=custom --no-owner --file="$ARCHIVO" "$PGDATABASE"
( cd "$DESTINO" && sha256sum "$(basename "$ARCHIVO")" > "$(basename "$ARCHIVO").sha256" )

# Verificación inmediata: pg_restore --list falla si el archivo está corrupto.
pg_restore --list "$ARCHIVO" >/dev/null
echo "[$(date -Is)] OK ($(du -h "$ARCHIVO" | cut -f1)); sha256 guardado."

# Rotación
find "$DESTINO" -name "${PGDATABASE}_*.dump*" -mtime +"$RETENCION_DIAS" -delete
