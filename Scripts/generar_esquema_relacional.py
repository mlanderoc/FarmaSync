#!/usr/bin/env python3
"""Genera el diagrama del esquema relacional LEYENDO EL CATÁLOGO de la base:
nunca se desactualiza. Salida: docs/diagramas/esquema_relacional.{dot,png,svg}
Requisitos: PostgreSQL (psql) y Graphviz (dot).
Uso:  PGDATABASE=farmasync python3 scripts/generar_esquema_relacional.py
"""
import os, subprocess, collections, pathlib

DB = os.environ.get("PGDATABASE", "farmasync")
OUT = pathlib.Path(__file__).resolve().parent.parent / "docs" / "diagramas"
OUT.mkdir(parents=True, exist_ok=True)

def q(sql):
    r = subprocess.run(["psql", "-d", DB, "-At", "-F", "\t", "-c", sql],
                       capture_output=True, text=True, check=True)
    return [l.split("\t") for l in r.stdout.strip().split("\n") if l]

cols = q("""SELECT c.table_name, c.column_name, c.data_type,
  coalesce(c.character_maximum_length::text,''), coalesce(c.numeric_precision::text,''),
  coalesce(c.numeric_scale::text,''), c.is_nullable
  FROM information_schema.columns c JOIN pg_tables t ON t.tablename=c.table_name AND t.schemaname='public'
  WHERE c.table_schema='public' ORDER BY c.table_name, c.ordinal_position""")
pks = collections.defaultdict(set)
for t, c in q("""SELECT tc.table_name, kcu.column_name FROM information_schema.table_constraints tc
  JOIN information_schema.key_column_usage kcu USING (constraint_name, table_schema, table_name)
  WHERE tc.constraint_type='PRIMARY KEY' AND tc.table_schema='public'"""):
    pks[t].add(c)
fks = q("""SELECT cl.relname, a.attname, rl.relname, ra.attname,
  CASE c.confdeltype WHEN 'c' THEN 'CASCADE' WHEN 'r' THEN 'RESTRICT' WHEN 'n' THEN 'SET NULL' ELSE 'NO ACTION' END
  FROM pg_constraint c JOIN pg_class cl ON cl.oid=c.conrelid JOIN pg_class rl ON rl.oid=c.confrelid
  JOIN pg_attribute a ON a.attrelid=c.conrelid AND a.attnum=c.conkey[1]
  JOIN pg_attribute ra ON ra.attrelid=c.confrelid AND ra.attnum=c.confkey[1]
  WHERE c.contype='f' ORDER BY 1,2""")
fkcols = collections.defaultdict(set)
for t, c, *_ in fks: fkcols[t].add(c)

def tipo(dt, ln, p, s):
    return {"character varying": f"varchar({ln})", "numeric": f"numeric({p},{s})",
            "timestamp without time zone": "timestamp"}.get(dt, dt)

tablas = collections.OrderedDict()
for t, c, dt, ln, p, s, nul in cols:
    tablas.setdefault(t, []).append((c, tipo(dt, ln, p, s), nul == "YES"))

AZUL, ROJO = "#2b6cb0", "#c53030"
dot = ['digraph G {', 'rankdir=LR; nodesep=0.35; ranksep=1.1; splines=true; bgcolor="white";',
       'node [shape=plain, fontname="DejaVu Sans", fontsize=10];',
       'edge [fontname="DejaVu Sans", fontsize=9];',
       'labelloc=t; fontsize=18; fontname="DejaVu Sans Bold";',
       'label="FarmaSync — Esquema relacional (generado del catálogo de PostgreSQL)";']
for t, cs in tablas.items():
    filas = [f'<TR><TD COLSPAN="3" BGCOLOR="#2d3748"><FONT COLOR="white"><B>{t.upper()}</B></FONT></TD></TR>']
    for c, ty, nul in cs:
        marca = ("PK" if c in pks[t] else "") + (", FK" if c in fkcols[t] and c in pks[t] else ("FK" if c in fkcols[t] else ""))
        nombre = f"<U>{c}</U>" if c in pks[t] else c
        if nul and c not in pks[t]: ty += " ?"
        fondo = ' BGCOLOR="#fefcbf"' if c in pks[t] else (' BGCOLOR="#e6fffa"' if c in fkcols[t] else "")
        marca_html = f'<FONT POINT-SIZE="8">{marca}</FONT>' if marca else "&nbsp;&nbsp;"
        filas.append(f'<TR><TD ALIGN="LEFT"{fondo}>{marca_html}</TD>'
                     f'<TD ALIGN="LEFT"{fondo}>{nombre}</TD><TD ALIGN="LEFT"{fondo}><FONT COLOR="#555555">{ty}</FONT></TD></TR>')
    dot.append(f'"{t}" [label=<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" CELLPADDING="3">{"".join(filas)}</TABLE>>];')
for t, c, rt, rc, dl in fks:
    color = AZUL if dl == "CASCADE" else ROJO
    estilo = "solid" if dl == "CASCADE" else "dashed"
    cola = "tee" if pks[t] == {c} else "crow"      # PK = FK -> relación 1 a 1 (especialización): sin pata de gallo
    dot.append(f'"{t}" -> "{rt}" [arrowtail={cola}, arrowhead=tee, dir=both, color="{color}", style={estilo}, '
               f'label="{c}\\n{dl}", fontcolor="{color}"];')
dot.append('subgraph cluster_leyenda { label="Leyenda"; fontsize=10; style=rounded; color="#aaaaaa";'
           ' k1 [shape=plaintext, label="PK subrayada, fondo amarillo   ·   FK fondo verde   ·   ? = admite NULL"];'
           ' k2 [shape=plaintext, fontcolor="'+AZUL+'", label="línea azul continua = ON DELETE CASCADE   ·   pata de gallo = lado \'muchos\'; barra = lado \'uno\'"];'
           ' k3 [shape=plaintext, fontcolor="'+ROJO+'", label="línea roja discontinua = ON DELETE RESTRICT"]; k1->k2->k3 [style=invis]; }')
dot.append("}")
(OUT / "esquema_relacional.dot").write_text("\n".join(dot), encoding="utf-8")
for fmt in ("png", "svg"):
    extra = ["-Gdpi=130"] if fmt == "png" else []
    subprocess.run(["dot", f"-T{fmt}", *extra, str(OUT / "esquema_relacional.dot"),
                    "-o", str(OUT / f"esquema_relacional.{fmt}")], check=True)
print(f"OK: {len(tablas)} tablas, {len(fks)} claves foráneas -> {OUT}")
