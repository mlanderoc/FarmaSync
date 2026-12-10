#!/usr/bin/env python3
"""Genera el diagrama EER conceptual de FarmaSync (notación tipo Chen con atributos
dentro de la entidad, cardinalidades (mín,máx), entidades débiles y especializaciones).
Salida: docs/diagramas/eer_farmasync.{dot,png,svg}   Requisito: Graphviz (dot).
El modelo está escrito aquí, a mano: si cambia el esquema, edite ENTIDADES/RELACIONES.
Uso:  python3 scripts/generar_eer.py
"""
import subprocess, pathlib
OUT = pathlib.Path(__file__).resolve().parent.parent / "docs" / "diagramas"
OUT.mkdir(parents=True, exist_ok=True)

# (nombre, [atributos]) — "*" al inicio = clave (subrayada), "~" = clave parcial de entidad débil,
# "/" = derivado (cursiva), "?" al final = opcional
ENT = {
 "PERSONAS": ["*id_persona", "nombre", "correo?", "telefono?"],
 "EMPLEADOS": ["cargo", "clave_hash?"],
 "CLIENTES": [],
 "PROVEEDORES": ["*nit", "nombre", "direccion?", "correo?", "telefono?"],
 "PRODUCTOS": ["*referencia", "nombre_comercial (único)", "precio", "presentacion?"],
 "MEDICAMENTOS": ["principio_activo"],
 "INSUMOS_MEDICOS": ["material?"],
 "MEDICAMENTOS_CONTROLADOS": ["dosis_max"],
 "MEDICAMENTOS_LIBRES": ["contraindicaciones?"],
 "PEDIDOS": ["*id_pedido", "estado", "fecha"],
 "DETALLES_PEDIDOS": ["cantidad", "cantidad_recibida"],
 "LOTES": ["*id_lote", "codigo_lote (único)", "cantidad_disponible", "fecha_vencimiento", "fecha_recepcion"],
 "RECETAS_MEDICAS": ["*id_receta_medica", "registro_medico (único)", "eps?", "cantidad_prescrita", "dosis_diaria", "fecha"],
 "VENTAS": ["*id_venta", "fecha", "/valor_total"],
 "DETALLES_VENTAS": ["cantidad", "precio_unitario"],
 "PERDIDAS": ["*id_perdida", "accion", "cantidad_perdida", "/valor_perdido", "fecha", "porcentaje_rebaja", "fecha_fin?"],
 "AUDITORIA_PRECIOS": ["*id_auditoria", "precio_anterior", "precio_nuevo", "usuario_bd", "usuario_app?", "fecha"],
}
DEBILES = {"DETALLES_PEDIDOS", "DETALLES_VENTAS"}
# (id, verbo, entidadA, cardA, entidadB, cardB, identificadora?)
REL = [
 ("r1", "recibe", "PROVEEDORES", "(0,N)", "PEDIDOS", "(1,1)", False),
 ("r2", "hace", "EMPLEADOS", "(0,N)", "PEDIDOS", "(1,1)", False),
 ("r3", "incluye", "PEDIDOS", "(1,N)", "DETALLES_PEDIDOS", "(1,1)", True),
 ("r4", "se pide en", "PRODUCTOS", "(0,N)", "DETALLES_PEDIDOS", "(1,1)", False),
 ("r5", "suministra", "PROVEEDORES", "(0,N)", "LOTES", "(1,1)", False),
 ("r6", "se almacena en", "PRODUCTOS", "(0,N)", "LOTES", "(1,1)", False),
 ("r7", "recepciona", "EMPLEADOS", "(0,N)", "LOTES", "(1,1)", False),
 ("r8", "origina", "PEDIDOS", "(0,N)", "LOTES", "(0,1)", False),
 ("r9", "es paciente de", "CLIENTES", "(0,N)", "RECETAS_MEDICAS", "(1,1)", False),
 ("r10", "prescribe", "PRODUCTOS", "(0,N)", "RECETAS_MEDICAS", "(1,1)", False),
 ("r11", "compra", "CLIENTES", "(0,N)", "VENTAS", "(1,1)", False),
 ("r12", "vende", "EMPLEADOS", "(0,N)", "VENTAS", "(1,1)", False),
 ("r13", "contiene", "VENTAS", "(1,N)", "DETALLES_VENTAS", "(1,1)", True),
 ("r14", "se despacha en", "LOTES", "(0,N)", "DETALLES_VENTAS", "(1,1)", False),
 ("r15", "respalda", "RECETAS_MEDICAS", "(0,N)", "DETALLES_VENTAS", "(0,1)", False),
 ("r16", "sufre", "LOTES", "(0,N)", "PERDIDAS", "(1,1)", False),
 ("r17", "registra", "EMPLEADOS", "(0,N)", "PERDIDAS", "(1,1)", False),
 ("r18", "historial de precio", "PRODUCTOS", "(0,N)", "AUDITORIA_PRECIOS", "(1,1)", False),
]
# (id, tipo 'd' disjunta / 'o' solapada, supertipo, [subtipos])  — todas con participación total del supertipo
ESP = [
 ("e1", "o", "PERSONAS", ["EMPLEADOS", "CLIENTES"]),
 ("e2", "d", "PRODUCTOS", ["MEDICAMENTOS", "INSUMOS_MEDICOS"]),
 ("e3", "d", "MEDICAMENTOS", ["MEDICAMENTOS_CONTROLADOS", "MEDICAMENTOS_LIBRES"]),
]

def attr_html(a):
    opt = a.endswith("?"); a = a.rstrip("?")
    if a.startswith("*"): t = f"<U><B>{a[1:]}</B></U>"
    elif a.startswith("/"): t = f"<I>/{a[1:]}</I>"
    else: t = a
    return t + (" <FONT COLOR='#777777'>(opc.)</FONT>" if opt else "")

dot = ['graph EER {', 'layout=dot; rankdir=TB; nodesep=0.6; ranksep=1.0; splines=true; bgcolor=white; pad=0.3;',
       'node [fontname="DejaVu Sans", fontsize=10]; edge [fontname="DejaVu Sans", fontsize=9];',
       'labelloc=t; fontsize=20; fontname="DejaVu Sans Bold";',
       'label="FarmaSync — Diagrama EER conceptual (esquema vigente, Entrega 3)";']
for n, atts in ENT.items():
    deb = n in DEBILES
    filas = "".join(f'<TR><TD ALIGN="LEFT">{attr_html(a)}</TD></TR>' for a in atts) or '<TR><TD><FONT COLOR="#777777"><I>(sin atributos propios)</I></FONT></TD></TR>'
    cab = f'<TR><TD BGCOLOR="{"#fed7d7" if deb else "#bee3f8"}"><B>{n}</B>{"<BR/><FONT POINT-SIZE=\'8\'>entidad débil</FONT>" if deb else ""}</TD></TR>'
    dot.append(f'"{n}" [shape=box, peripheries={2 if deb else 1}, margin=0, '
               f'label=<<TABLE BORDER="0" CELLBORDER="0" CELLSPACING="0" CELLPADDING="4">{cab}<HR/>{filas}</TABLE>>];')
for rid, verbo, a, ca, b, cb, ident in REL:
    dot.append(f'"{rid}" [shape=diamond, peripheries={2 if ident else 1}, style=filled, fillcolor="#fefcbf", label="{verbo}", fontsize=9, width=1.1, height=0.6];')
    dot.append(f'"{a}" -- "{rid}" [taillabel="{ca}", labeldistance=3.2, labelfontcolor="#2b6cb0", fontcolor="#2b6cb0"];')
    dot.append(f'"{rid}" -- "{b}" [headlabel="{cb}", labeldistance=3.2, fontcolor="#2b6cb0"{", color=\"black:black\"" if ident else ""}];')
for eid, tipo, sup, subs in ESP:
    dot.append(f'"{eid}" [shape=circle, width=0.35, fixedsize=true, style=filled, fillcolor="#c6f6d5", label="{tipo}", fontsize=10];')
    dot.append(f'"{sup}" -- "{eid}" [color="black:black"];')       # línea doble = participación total
    for s in subs:
        dot.append(f'"{eid}" -- "{s}";')
dot.append('subgraph cluster_ley { label="Leyenda"; fontsize=10; style=rounded; color="#aaaaaa";'
 ' l1 [shape=plaintext, fontsize=9, label=<<TABLE BORDER="0" CELLBORDER="0"><TR><TD ALIGN="LEFT">(mín,máx): participación de la entidad en la relación (N = muchos)</TD></TR>'
 '<TR><TD ALIGN="LEFT"><U><B>subrayado</B></U> = clave · <I>/cursiva</I> = atributo derivado · (opc.) = admite NULL</TD></TR>'
 '<TR><TD ALIGN="LEFT">doble borde = entidad débil / relación identificadora (línea doble)</TD></TR>'
 '<TR><TD ALIGN="LEFT">círculo d = especialización disjunta · o = solapada · línea doble = total</TD></TR>'
 '<TR><TD ALIGN="LEFT">Regla de negocio: un medicamento CONTROLADO solo se vende con receta (trigger)</TD></TR></TABLE>>]; }')
dot.append("}")
(OUT / "eer_farmasync.dot").write_text("\n".join(dot), encoding="utf-8")
for fmt in ("png", "svg"):
    extra = ["-Gdpi=120"] if fmt == "png" else []
    subprocess.run(["dot", f"-T{fmt}", *extra, str(OUT / "eer_farmasync.dot"), "-o", str(OUT / f"eer_farmasync.{fmt}")], check=True)
print("OK ->", OUT)
