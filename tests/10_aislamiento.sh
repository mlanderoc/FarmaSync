#!/usr/bin/env bash
# Demostración de concurrencia: dos cajeros venden 1 unidad del lote 1 a la vez.
# Stock inicial 100  ->  resultado correcto: 98.
# Uso (desde la raíz del repo):  ./tests/10_aislamiento.sh   (usa PGDATABASE o 'farmasync')
set -u
cd "$(dirname "$0")/.."
DB="${PGDATABASE:-farmasync}"
caso() {   # $1=título  $2=nivel  $3=absoluto
  echo; echo "=== $1 ==="
  psql -q -d "$DB" -c "UPDATE lotes SET cantidad_disponible = 100 WHERE id_lote = 1"
  psql -q -d "$DB" -v sesion=A -v nivel="$2" -v absoluto="$3" -f tests/10_aislamiento_sesion.sql 2>&1 &
  sleep 0.5
  psql -q -d "$DB" -v sesion=B -v nivel="$2" -v absoluto="$3" -f tests/10_aislamiento_sesion.sql 2>&1 &
  wait
  echo "stock final = $(psql -At -d "$DB" -c 'SELECT cantidad_disponible FROM lotes WHERE id_lote = 1')"
}
caso "1) READ COMMITTED + leer/escribir valor absoluto -> final 99: una venta se PERDIÓ (debía ser 98)" "READ COMMITTED" true
caso "2) REPEATABLE READ + mismo patrón -> final 99 y un error: la 2.ª sesión se rechaza (al reintentar queda 98)" "REPEATABLE READ" true
caso "3) READ COMMITTED + UPDATE relativo (lo que hacen los procedimientos) -> final 98: correcto" "READ COMMITTED" false
psql -q -d "$DB" -c "UPDATE lotes SET cantidad_disponible = 192 WHERE id_lote = 1"   # deja el dato como en la semilla
