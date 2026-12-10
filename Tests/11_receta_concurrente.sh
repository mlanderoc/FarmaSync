#!/usr/bin/env bash
# Dos cajeros despachan a la vez, con la MISMA receta, lo que queda de ella.
# Receta 1: prescritas 3, ya despachadas 1 -> saldo 2. Cada uno intenta 2.
# Correcto: el total despachado NUNCA supera 3.  Anomalía: total = 5.
# Esperado: READ COMMITTED -> 3 (la 2.ª se rechaza por saldo); REPEATABLE READ -> 1 (el trigger
# rechaza ambas por diseño); SERIALIZABLE -> 3 (PostgreSQL aborta una; reintentable).
# Uso (desde la raíz del repo, base recién reconstruida):  ./tests/11_receta_concurrente.sh
set -u
cd "$(dirname "$0")/.."
DB="${PGDATABASE:-farmasync}"
for nivel in "READ COMMITTED" "REPEATABLE READ" "SERIALIZABLE"; do
  psql -q -d "$DB" -c "DELETE FROM detalles_ventas WHERE id_venta >= 800; DELETE FROM ventas WHERE id_venta >= 800;"
  echo; echo "=== $nivel ==="
  psql -q -d "$DB" -v sesion=A -v vid=801 -v nivel="$nivel" -f tests/11_receta_sesion.sql 2>&1 &
  sleep 0.5
  psql -q -d "$DB" -v sesion=B -v vid=802 -v nivel="$nivel" -f tests/11_receta_sesion.sql 2>&1 &
  wait
  echo "total despachado con la receta 1 (prescritas 3): $(psql -At -d "$DB" -c 'SELECT COALESCE(sum(cantidad),0) FROM detalles_ventas WHERE id_receta = 1')"
done
psql -q -d "$DB" -c "DELETE FROM detalles_ventas WHERE id_venta >= 800; DELETE FROM ventas WHERE id_venta >= 800;"
