-- Una "sesión de cajero" que vende 1 unidad del lote 1. La usa 10_aislamiento.sh
-- Variables: sesion (A/B), nivel (nivel de aislamiento), absoluto (true/false)
BEGIN ISOLATION LEVEL :nivel;
\if :absoluto
  -- Patrón PELIGROSO (leer, calcular en la app, escribir un valor absoluto)
  SELECT cantidad_disponible AS leido FROM LOTES WHERE id_lote = 1 \gset
  \echo [sesion :sesion] leyó stock = :leido
  SELECT pg_sleep(2) AS dormido \gset
  UPDATE LOTES SET cantidad_disponible = :leido - 1 WHERE id_lote = 1;
\else
  -- Patrón SEGURO (actualización relativa, como hacen los procedimientos)
  UPDATE LOTES SET cantidad_disponible = cantidad_disponible - 1 WHERE id_lote = 1;
  \echo [sesion :sesion] descontó 1 unidad con UPDATE relativo
  SELECT pg_sleep(2) AS dormido \gset
\endif
COMMIT;
\echo [sesion :sesion] terminó
