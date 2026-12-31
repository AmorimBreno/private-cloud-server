#!/usr/bin/env python3
"""
Bateria Intensiva v0.6 — PersonalDrive Full Backend Benchmark & Functional Suite
Executada a partir do container cliente com POUCA RAM (256 MB / 1 vCPU) contra a stack
completa em limites realistas de notebook Debian (PG 512m, API 1024m, tusd 256m, Caddy 128m).

Suites:
  0. Contrato funcional completo v0.6 (Cadernos/Fichários/Divisórias, Notas Rápidas + Promote,
     Bases estilo Notion + Conversão de Coluna + Agregações, Calendário Unificado com Viagens/
     Aniversários/Recorrências/Feriados BR/NLP PT-BR/Checklist auto-complete, Relação bidirecional
     Calendário Filme <-> Entretenimento, Sino Entretenimento <-> Calendário Lançamentos,
     Estante 1-based + Reorder, Offline Sync v2)
  1. Árvore Profunda (10.000+ nós): Keyset List, Breadcrumbs, Folder Stats
  2. Busca Global PT-BR (acentos, prefixo 1-2 chars, typos pg_trgm, 6 tipos de entidade / @ menções)
  3. Estresse do Calendário (500+ linhas de tabela + recorrências + viagens + aniversários +
     lançamentos + feriados -> expansão mensal e anual, /next, /pending)
  4. Estresse de Bases Notion & Notas (300 linhas com agregações, toggles de tarefas, lousas)
  5. Estresse da Estante Infinita 1-based (200 obras -> pointers, window jumps, reorder)
  6. Rajada de Sync Offline v2 (1.000 ops mistas + 8 writers concorrentes com retries duplicados)
  7. RAJADA REAL DE 1.00 GiB DE FOTOS (256 fotos 12MP ~4 MB via tus em 6 streams paralelos:
     240 únicas + 16 duplicadas) + TRÁFEGO COTIDIANO CONCORRENTE durante o upload e drenagem!
  8. Scroll da Galeria (Keyset O(1)) + Tempestade de 200 Thumbnails (cold/warm/304) + 40 Previews 1080p
  9. Renderização de Páginas de PDF sob demanda (frio vs cache) + Streaming Range 206 (100 MB)
 10. Carga Cotidiana Sustentada (45s multi-dispositivo: celular + PC navegando, editando e sincronizando)
"""

import base64
import concurrent.futures
import gzip
import http.client
import json
import os
import statistics
import struct
import sys
import threading
import time
import urllib.parse
import uuid
import zlib
from pathlib import Path

BASE_URL = os.environ.get("API_BASE_URL", "http://caddy:8080")
PARSED = urllib.parse.urlparse(BASE_URL)
HOST = PARSED.hostname or "caddy"
PORT = PARSED.port or 8080
ARTIFACTS_DIR = Path("/bench-artifacts")


def pct(values, p):
    if not values:
        return 0.0
    s = sorted(values)
    k = (len(s) - 1) * (p / 100.0)
    f = int(k)
    c = min(f + 1, len(s) - 1)
    return s[f] + (s[c] - s[f]) * (k - f)


def summarize(latencies_ms):
    return {
        "n": len(latencies_ms),
        "p50_ms": round(pct(latencies_ms, 50), 2),
        "p95_ms": round(pct(latencies_ms, 95), 2),
        "p99_ms": round(pct(latencies_ms, 99), 2),
        "avg_ms": round(statistics.mean(latencies_ms), 2) if latencies_ms else 0.0,
        "max_ms": round(max(latencies_ms), 2) if latencies_ms else 0.0,
    }


def req(method, path, body=None, headers=None, timeout=90, raw_body=False):
    hdrs = dict(headers or {})
    payload = None
    if body is not None:
        if raw_body:
            payload = body
        else:
            payload = json.dumps(body).encode("utf-8")
            hdrs.setdefault("Content-Type", "application/json")
    conn = http.client.HTTPConnection(HOST, PORT, timeout=timeout)
    t0 = time.perf_counter()
    try:
        conn.request(method, path, body=payload, headers=hdrs)
        resp = conn.getresponse()
        data = resp.read()
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        resp_hdrs = {k.lower(): v for k, v in resp.getheaders()}
        return resp.status, resp_hdrs, data, elapsed_ms
    finally:
        conn.close()


def req_json(method, path, body=None, headers=None, timeout=90):
    status, hdrs, data, ms = req(method, path, body=body, headers=headers, timeout=timeout)
    if hdrs.get("content-encoding") == "gzip":
        data = gzip.decompress(data)
    try:
        parsed = json.loads(data.decode("utf-8")) if data else None
    except Exception:
        parsed = data.decode("utf-8", errors="replace")
    return status, hdrs, parsed, len(data), ms


def generate_multipage_pdf(num_pages=20):
    objs = [b"", b"", b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    font_id = 3
    page_ids = []
    for p in range(1, num_pages + 1):
        content = f"BT /F1 22 Tf 72 720 Td (PersonalDrive Nota PDF - Pagina {p} de {num_pages}) Tj ET\n".encode("ascii")
        content_id = len(objs) + 1
        objs.append(f"<< /Length {len(content)} >>\nstream\n".encode("ascii") + content + b"endstream")
        page_id = len(objs) + 1
        page_ids.append(page_id)
        objs.append(
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 {font_id} 0 R >> >> /Contents {content_id} 0 R >>".encode("ascii")
        )
    kids = " ".join(f"{pid} 0 R" for pid in page_ids)
    objs[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
    objs[1] = f"<< /Type /Pages /Kids [{kids}] /Count {num_pages} >>".encode("ascii")
    out = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for idx, obj in enumerate(objs, start=1):
        offsets.append(len(out))
        out.extend(f"{idx} 0 obj\n".encode("ascii"))
        out.extend(obj)
        out.extend(b"\nendobj\n")
    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode("ascii"))
    for off in offsets[1:]:
        out.extend(f"{off:010d} 00000 n \n".encode("ascii"))
    out.extend(f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode("ascii"))
    return bytes(out)


def inject_jpeg_comment(jpeg_bytes, tag_str):
    """Injeta marcador JPEG COM (0xFF 0xFE) logo após SOI (0xFF 0xD8) para tornar o BLAKE3 único mantendo JPEG 100% válido."""
    assert jpeg_bytes[:2] == b"\xff\xd8", "JPEG inválido"
    comment = tag_str.encode("utf-8")
    seg = b"\xff\xfe" + struct.pack(">H", len(comment) + 2) + comment
    return jpeg_bytes[:2] + seg + jpeg_bytes[2:]


def tus_upload(token, device_id, filename, mime_type, data_bytes, parent_id=None, node_id=None, chunk_size=4 * 1024 * 1024):
    meta_pairs = [("filename", filename), ("filetype", mime_type)]
    if parent_id:
        meta_pairs.append(("parent_id", str(parent_id)))
    if node_id:
        meta_pairs.append(("node_id", str(node_id)))
    meta_header = ",".join(
        f"{k} {base64.b64encode(v.encode('utf-8')).decode('ascii')}" for k, v in meta_pairs
    )
    base_headers = {
        "Authorization": f"Bearer {token}",
        "X-Device-Id": str(device_id),
        "Tus-Resumable": "1.0.0",
    }
    st, hdrs, body, create_ms = req(
        "POST",
        "/uploads/",
        headers={**base_headers, "Upload-Length": str(len(data_bytes)), "Upload-Metadata": meta_header},
        timeout=90,
    )
    if st != 201:
        raise RuntimeError(f"tus pre-create falhou: HTTP {st} {body[:200]}")

    upload_path = urllib.parse.urlparse(hdrs.get("location", "")).path
    offset = 0
    total = len(data_bytes)
    t0 = time.perf_counter()
    while offset < total:
        end = min(offset + chunk_size, total)
        st, hdrs, body, _ = req(
            "PATCH",
            upload_path,
            body=data_bytes[offset:end],
            headers={
                **base_headers,
                "Upload-Offset": str(offset),
                "Content-Type": "application/offset+octet-stream",
            },
            raw_body=True,
            timeout=180,
        )
        if st not in (200, 204):
            raise RuntimeError(f"tus PATCH falhou: HTTP {st} {body[:200]}")
        offset = int(hdrs.get("upload-offset", end))
    secs = max(time.perf_counter() - t0, 0.001)
    return {
        "create_ms": round(create_ms, 2),
        "upload_ms": round(secs * 1000.0, 2),
        "mb_s": round((total / (1024 * 1024)) / secs, 2),
    }


def wait_node_ready(auth_hdr, node_id, timeout_s=90.0):
    t0 = time.perf_counter()
    conn = http.client.HTTPConnection(HOST, PORT, timeout=30)
    try:
        while (time.perf_counter() - t0) < timeout_s:
            conn.request("GET", f"/api/v1/nodes/{node_id}", headers=auth_hdr)
            resp = conn.getresponse()
            raw = resp.read()
            if resp.status == 200:
                data = json.loads(raw.decode("utf-8"))
                if data.get("processing_state") in ("ready", "failed"):
                    return data, round((time.perf_counter() - t0) * 1000.0, 2)
            time.sleep(0.05)
    finally:
        conn.close()
    return None, round((time.perf_counter() - t0) * 1000.0, 2)


def run_suite_0_functional(auth_hdr):
    print("\n[Suite 0] Verificação funcional completa v0.6 (Anotações v2 + Calendário + Relações + Estante 1-based)...")
    checks = {}

    # 1. Cadernos, Fichários e Divisórias
    st, _, facul, _, _ = req_json(
        "POST", "/api/v1/note-folders",
        body={"name": "Faculdade", "style": "fichario", "color": "amarelo"},
        headers=auth_hdr,
    )
    assert st == 200, f"create note-folder falhou: {st} {facul}"
    st, _, div_tcc, _, _ = req_json(
        "POST", "/api/v1/note-folders",
        body={"name": "TCC", "style": "divisoria", "color": "verde", "parent_id": facul["id"]},
        headers=auth_hdr,
    )
    assert st == 200, f"create divisoria falhou: {st} {div_tcc}"

    # Nota com Lousa + Menção dentro da divisória
    doc_whiteboard = [
        {"type": "paragraph", "content": [{"type": "text", "text": "O caminho entre as telas do PersonalDrive."}]},
        {"type": "lousa", "attrs": {"itens": [
            {"t": "post", "x": 0, "y": 0, "w": 150, "h": 130, "c": "amarelo", "txt": "Arquitetura Modular"},
            {"t": "txt", "x": 200, "y": 20, "txt": "Calendario Unificado", "c": "#22252d", "s": 24},
        ]}},
    ]
    st, _, n_wb, _, _ = req_json(
        "POST", "/api/v1/notes",
        body={"title": "Ideias do app", "folder_id": div_tcc["id"], "doc_json": doc_whiteboard},
        headers=auth_hdr,
    )
    assert st == 200 and "Arquitetura Modular" in n_wb["plain_text"], f"lousa plain_text falhou: {n_wb}"

    # Nota rápida + promover para nota completa
    st, _, qn, _, _ = req_json(
        "POST", "/api/v1/notes",
        body={
            "kind": "quick", "color": "amarelo",
            "doc_json": [
                {"type": "paragraph", "content": [{"type": "text", "text": "Ligar para o orientador"}]},
                {"type": "taskList", "content": [
                    {"type": "taskItem", "attrs": {"checked": False}, "content": [{"type": "paragraph", "content": [{"type": "text", "text": "Capítulo 3"}]}]},
                ]},
            ],
        },
        headers=auth_hdr,
    )
    assert st == 200 and qn["kind"] == "quick"
    st, _, tgl, _, _ = req_json("POST", f"/api/v1/notes/{qn['id']}/tasks/0/toggle", headers=auth_hdr)
    assert st == 200 and tgl["checked"] is True
    st, _, promoted, _, _ = req_json(
        "POST", f"/api/v1/notes/{qn['id']}/promote",
        body={"folder_id": facul["id"]},
        headers=auth_hdr,
    )
    assert st == 200 and promoted["kind"] == "notion" and promoted["title"] == "Ligar para o orientador"

    # Verificar contadores no list_note_folders (Faculdade deve ver nota da divisória + promovida = 2)
    st, _, nf_list, _, _ = req_json("GET", "/api/v1/note-folders", headers=auth_hdr)
    facul_row = next(x for x in nf_list if x["id"] == facul["id"])
    assert facul_row["note_count"] == 2 and facul_row["divider_count"] == 1, f"folder counts incorretos: {facul_row}"
    checks["note_folders_and_quick_promote"] = True

    # 2. Base de Dados estilo Notion ("Carros" com coluna Data -> aparece automaticamente no Calendário!)
    carros_cols = [
        {"id": "nome", "nome": "Modelo", "tipo": "nome", "w": 230},
        {"id": "preco", "nome": "Preço", "tipo": "numero", "fmt": "real", "w": 130},
        {"id": "st", "nome": "Situação", "tipo": "status", "w": 150, "opc": [
            {"id": "marc", "nome": "Visita marcada", "cor": "azul"},
            {"id": "fav", "nome": "Favorito", "cor": "verde"},
        ]},
        {"id": "vis", "nome": "Visita", "tipo": "data", "w": 120},
    ]
    st, _, db_carros, _, _ = req_json(
        "POST", "/api/v1/databases",
        body={
            "name": "Carros", "color": "turquesa", "default_view": "galeria",
            "columns": carros_cols, "calculations": {"preco": "media", "nome": "cont"},
        },
        headers=auth_hdr,
    )
    assert st == 200 and db_carros["has_date_column"] is True, f"create db falhou: {st} {db_carros}"

    st, _, row1, _, _ = req_json(
        "POST", f"/api/v1/databases/{db_carros['id']}/rows",
        body={"title": "Argo Drive", "custom_props": {"preco": 64500, "st": "marc", "vis": "2027-01-05"}},
        headers=auth_hdr,
    )
    assert st == 200 and row1["event_start_date"] == "2027-01-05"
    st, _, row2, _, _ = req_json(
        "POST", f"/api/v1/databases/{db_carros['id']}/rows",
        body={"title": "HB20 Comfort", "custom_props": {"preco": 71500, "st": "fav", "vis": "2027-01-06"}},
        headers=auth_hdr,
    )
    assert st == 200
    st, _, db_det, _, _ = req_json("GET", f"/api/v1/databases/{db_carros['id']}", headers=auth_hdr)
    assert st == 200 and db_det["aggregates"]["preco"] == 68000.0 and db_det["aggregates"]["nome"] == 2
    checks["notion_database_aggregates_and_calendar_projection"] = True

    # 3. Relações Cruzadas: Filme no Entretenimento <-> Evento 'filme' no Calendário + Sino <-> Lançamentos
    st, _, movie, _, _ = req_json(
        "POST", "/api/v1/entertainment",
        body={
            "kind": "movie", "title": "Última Órbita", "user_status": "watching",
            "episode_runtime_min": 128, "release_year": 2026,
        },
        headers=auth_hdr,
    )
    assert st == 200
    st, _, upcoming_anime, _, _ = req_json(
        "POST", "/api/v1/entertainment",
        body={
            "kind": "anime", "title": "Nuvem de Papel", "user_status": "suggestion",
            "notify_releases": False,
            "next_release_at": "2027-01-15T12:00:00Z",
            "next_release_label": "2ª temporada",
        },
        headers=auth_hdr,
    )
    assert st == 200

    # Antes de ligar o sino, Nuvem de Papel (suggestion) está em `also_releasing`, NÃO no Calendário
    st, _, ent_cal_before, _, _ = req_json("GET", "/api/v1/entertainment/calendar?month=2027-01", headers=auth_hdr)
    assert any(x["id"] == upcoming_anime["id"] for x in ent_cal_before["also_releasing"])
    st, _, cal_jan_before, _, _ = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
    assert not any(e["id"] == f"ent:{upcoming_anime['id']}" for e in cal_jan_before["events"])

    # Liga o sino -> imediatamente entra em `my_releases` E aparece no Calendário!
    st, _, notif, _, _ = req_json("POST", f"/api/v1/entertainment/{upcoming_anime['id']}/notify", body={"notify_releases": True}, headers=auth_hdr)
    assert st == 200 and notif["notify_releases"] is True
    st, _, cal_jan_after, _, _ = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
    assert any(e["id"] == f"ent:{upcoming_anime['id']}" for e in cal_jan_after["events"])
    # Também verifica feriado Ano-novo + carro Argo Drive no mesmo range!
    assert any(e["id"] == "fer:2027-01-01" and e["title"] == "Ano-novo" for e in cal_jan_after["events"])
    assert any(e["title"] == "Argo Drive" and len(e["extra_props"]) >= 2 for e in cal_jan_after["events"])
    checks["entertainment_bell_live_calendar_sync"] = True

    # Evento de filme ligado a "Última Órbita": concluir -> filme vira completed; reabrir -> volta para watching!
    st, _, ev_film, _, _ = req_json(
        "POST", "/api/v1/calendar/events",
        body={
            "event_type": "filme", "title": "Última Órbita",
            "d": "2026-12-29", "h": "20:10", "hf": "22:20",
            "linked_media_entry_id": movie["id"],
            "event_fields": {"local": "Cine Central", "sala": "4", "lugar": "F12"},
        },
        headers=auth_hdr,
    )
    assert st == 200
    st, _, comp1, _, _ = req_json("POST", f"/api/v1/calendar/events/{ev_film['id']}/complete", body={"completed": True}, headers=auth_hdr)
    assert st == 200 and comp1["is_completed"] is True and comp1["linked_media_update"]["user_status"] == "completed"
    st, _, comp2, _, _ = req_json("POST", f"/api/v1/calendar/events/{ev_film['id']}/complete", body={"completed": False}, headers=auth_hdr)
    assert st == 200 and comp2["is_completed"] is False and comp2["linked_media_update"]["user_status"] == "watching"
    checks["calendar_movie_bidirectional_completion"] = True

    # Viagem (ida + volta + stay), Aniversário (idade automática), Recorrência + Lista de compras auto-conclui + NLP PT-BR
    st, _, ev_trip, _, _ = req_json(
        "POST", "/api/v1/calendar/events",
        body={
            "event_type": "viagem", "title": "Recife",
            "d": "2027-01-08", "h": "08:35", "df": "2027-01-15", "hf": "18:20",
            "event_fields": {"de": "São Paulo", "deSigla": "GRU", "para": "Recife", "paraSigla": "REC", "chega": "11:45", "voltaChega": "21:40"},
        },
        headers=auth_hdr,
    )
    assert st == 200
    st, _, ev_bday, _, _ = req_json(
        "POST", "/api/v1/calendar/events",
        body={"event_type": "aniversario", "title": "Lívia", "d": "2026-01-02", "event_fields": {"nasceu": 2001}},
        headers=auth_hdr,
    )
    assert st == 200
    st, _, ev_shop, _, _ = req_json(
        "POST", "/api/v1/calendar/events",
        body={
            "event_type": "compras", "title": "Mercado", "d": "2026-12-29",
            "recurrence_freq": "semana",
            "doc_json": [{"type": "taskList", "content": [
                {"type": "taskItem", "attrs": {"checked": False}, "content": [{"type": "paragraph", "content": [{"type": "text", "text": "Café"}]}]},
                {"type": "taskItem", "attrs": {"checked": False}, "content": [{"type": "paragraph", "content": [{"type": "text", "text": "Ovos"}]}]},
            ]}],
        },
        headers=auth_hdr,
    )
    assert st == 200
    # Marca os 2 itens só na ocorrência 2027-01-05 -> auto-conclui SOMENTE 2027-01-05!
    occ_id = f"{ev_shop['note_id']}:2027-01-05"
    st, _, t0, _, _ = req_json("POST", f"/api/v1/calendar/events/{occ_id}/tasks/0/toggle", headers=auth_hdr)
    assert st == 200 and t0["is_completed"] is False
    st, _, t1, _, _ = req_json("POST", f"/api/v1/calendar/events/{occ_id}/tasks/1/toggle", headers=auth_hdr)
    assert st == 200 and t1["is_completed"] is True

    # Verifica range Jan/2027: ida + volta + stay + Lívia (26 anos!) + Mercado 05/01 concluído e 12/01 aberto!
    st, _, jan, _, _ = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
    assert any(e["id"] == f"{ev_trip['note_id']}:ida" and e["leg"] == "ida" for e in jan["events"])
    assert any(e["id"] == f"{ev_trip['note_id']}:volta" and e["leg"] == "volta" for e in jan["events"])
    assert any(s["note_id"] == ev_trip["note_id"] for s in jan["stays"])
    assert any(e["id"] == f"{ev_bday['note_id']}:2027" and e["age"] == 26 for e in jan["events"])
    m05 = next(e for e in jan["events"] if e["id"] == f"{ev_shop['note_id']}:2027-01-05")
    m12 = next(e for e in jan["events"] if e["id"] == f"{ev_shop['note_id']}:2027-01-12")
    assert m05["is_completed"] is True and m12["is_completed"] is False

    # Pula ocorrência 2027-01-12 (delete single) e restaura (undo)
    st, _, _, _, _ = req_json("DELETE", f"/api/v1/calendar/events/{ev_shop['note_id']}:2027-01-12?scope=single", headers=auth_hdr)
    assert st == 200
    st, _, jan_skip, _, _ = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
    assert not any(e["id"] == f"{ev_shop['note_id']}:2027-01-12" for e in jan_skip["events"])
    st, _, _, _, _ = req_json("POST", f"/api/v1/calendar/events/{ev_shop['note_id']}:2027-01-12/restore", headers=auth_hdr)
    assert st == 200

    # NLP PT-BR
    st, _, nlp, _, _ = req_json("POST", "/api/v1/calendar/parse", body={"text": "amanhã 15h dentista", "today": "2026-12-29"}, headers=auth_hdr)
    assert st == 200 and nlp["d"] == "2026-12-30" and nlp["h"] == "15:00" and nlp["tipo"] == "consulta"
    checks["calendar_trip_birthday_recurrence_shopping_nlp"] = True

    # Storage overview v0.6 (Carros + Agenda = >= 2 bases distintas!)
    st, _, stor, _, _ = req_json("GET", "/api/v1/system/storage", headers=auth_hdr)
    assert st == 200 and stor["notes"]["folder_count"] >= 2 and stor["notes"]["database_count"] >= 2 and stor["notes"]["calendar_event_count"] >= 4
    checks["storage_overview_v6"] = stor["notes"]

    print("  -> Suite 0: 100% PASSOU!", checks)
    return checks


def main():
    results = {
        "meta": {
            "version": "0.6.0",
            "base_url": BASE_URL,
            "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
    }

    # Auth setup / login
    st, _, auth_data, _, setup_ms = req_json(
        "POST", "/api/v1/auth/setup",
        body={
            "username": "breno", "password": "BenchPassword2026!",
            "device_name": "Cliente Bench 256MB", "platform": "linux", "app_version": "0.6.0",
        },
    )
    if st == 409:
        st, _, auth_data, _, setup_ms = req_json(
            "POST", "/api/v1/auth/login",
            body={
                "username": "breno", "password": "BenchPassword2026!",
                "device_name": "Cliente Bench 256MB", "platform": "linux", "app_version": "0.6.0",
            },
        )
    assert st == 200, f"Auth falhou: {st} {auth_data}"
    token = auth_data["access_token"]
    device_id = auth_data["device_id"]
    auth_hdr = {"Authorization": f"Bearer {token}"}
    results["auth"] = {"setup_or_login_ms": round(setup_ms, 2)}

    # Suite 0: Functional + Relational verification
    results["suite_0_functional"] = run_suite_0_functional(auth_hdr)

    # Suite 1: Deep Tree 10k items
    print("\n[Suite 1] Árvore profunda (10.000 itens): keyset list + breadcrumbs + stats...")
    folder_10k = os.environ.get("BENCH_FOLDER_10K")
    list_10k_ms, stats_ms = [], []
    if folder_10k:
        for _ in range(25):
            st, _, _, _, ms = req_json("GET", f"/api/v1/nodes?parent_id={folder_10k}&limit=200", headers=auth_hdr)
            assert st == 200
            list_10k_ms.append(ms)
        for _ in range(15):
            st, _, _, _, ms = req_json("GET", f"/api/v1/nodes/{folder_10k}/stats", headers=auth_hdr)
            assert st == 200
            stats_ms.append(ms)
    results["suite_1_tree_10k"] = {
        "list_200_of_10k": summarize(list_10k_ms),
        "folder_stats_10k": summarize(stats_ms),
    }
    print("  -> Tree 10k:", results["suite_1_tree_10k"])

    # Suite 2: Global PT-BR Search across all 6 entity types
    print("\n[Suite 2] Busca Global PT-BR (acentos, prefixos 1-2 chars, typos, 6 entidades)...")
    search_terms = ["relatorio", "re", "arquitetura", "carros", "recife", "ultima orbita", "faculdade", "japao"]
    search_ms = []
    hits_by_term = {}
    for term in search_terms:
        for _ in range(10):
            st, _, data, _, ms = req_json("GET", f"/api/v1/search?q={urllib.parse.quote(term)}", headers=auth_hdr)
            assert st == 200
            search_ms.append(ms)
            hits_by_term[term] = len(data.get("results", []))
    results["suite_2_search_ptbr"] = {**summarize(search_ms), "hits_by_term": hits_by_term}
    print("  -> Search PT-BR:", results["suite_2_search_ptbr"])

    # Suite 3: Calendar Stress (500+ rows + recurrences -> month & full-year range)
    print("\n[Suite 3] Estresse do Calendário (semeando 500 eventos + recorrências e medindo Mês/Ano/Next/Pending)...")
    st, _, cal_db, _, _ = req_json(
        "POST", "/api/v1/databases",
        body={
            "name": "Agenda Stress", "color": "azul",
            "columns": [
                {"id": "nome", "nome": "Nome", "tipo": "nome", "w": 240},
                {"id": "quando", "nome": "Quando", "tipo": "data", "w": 200},
                {"id": "tipo", "nome": "Tipo de evento", "tipo": "evento", "w": 160},
            ],
        },
        headers=auth_hdr,
    )
    assert st == 200
    cal_db_id = cal_db["id"]

    # Insere 500 eventos via /sync/push em 1 lote ultrarrápido!
    ev_types = ["evento", "reuniao", "treino", "conta", "prazo", "consulta", "lembrete", "restaurante", "encomenda"]
    cal_ops = []
    for i in range(500):
        day_off = i % 360
        m = (day_off // 30) + 1
        d_num = (day_off % 28) + 1
        date_str = f"2027-{m:02d}-{d_num:02d}"
        et = ev_types[i % len(ev_types)]
        has_time = et in ("reuniao", "treino", "consulta", "restaurante", "evento")
        raw_d = f"{date_str}T{(8 + (i % 10)):02d}:00/{date_str}T{(9 + (i % 10)):02d}:00" if has_time else date_str
        rec = {"q": "semana"} if i < 20 else ({"q": "mes"} if i < 40 else None)
        cal_ops.append({
            "op_id": str(uuid.uuid4()),
            "entity_type": "note",
            "entity_id": str(uuid.uuid4()),
            "action": "upsert",
            "schema_version": 2,
            "base_version": None,
            "client_timestamp": "2026-12-30T23:00:00Z",
            "payload": {
                "database_id": cal_db_id,
                "title": f"Compromisso Stress #{i}",
                "event_type": et,
                "event_date_raw": raw_d,
                "event_fields": {"local": f"Sala {i % 15}"},
                "recurrence": rec,
                "is_completed": (i % 5 == 0),
            },
        })
    st, _, _, _, seed_cal_ms = req_json("POST", "/api/v1/sync/push", body={"ops": cal_ops}, headers=auth_hdr, timeout=120)
    assert st == 200

    cal_month_ms, cal_year_ms, cal_next_ms, cal_pend_ms = [], [], [], []
    year_occ_count = 0
    month_occ_count = 0
    for _ in range(30):
        st, _, d_m, _, ms = req_json("GET", "/api/v1/calendar/range?start=2027-03-01&end=2027-03-31", headers=auth_hdr)
        assert st == 200
        month_occ_count = len(d_m["events"])
        cal_month_ms.append(ms)
    for _ in range(15):
        st, _, d_y, _, ms = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-12-31", headers=auth_hdr)
        assert st == 200
        year_occ_count = len(d_y["events"])
        cal_year_ms.append(ms)
    for _ in range(25):
        st, _, _, _, ms = req_json("GET", "/api/v1/calendar/next?today=2027-03-05&now_min=600", headers=auth_hdr)
        assert st == 200
        cal_next_ms.append(ms)
    for _ in range(25):
        st, _, _, _, ms = req_json("GET", "/api/v1/calendar/pending?today=2027-04-15", headers=auth_hdr)
        assert st == 200
        cal_pend_ms.append(ms)

    results["suite_3_calendar_stress"] = {
        "seed_500_events_ms": round(seed_cal_ms, 2),
        "month_occurrences": month_occ_count,
        "month_range": summarize(cal_month_ms),
        "year_occurrences": year_occ_count,
        "year_range": summarize(cal_year_ms),
        "next_event": summarize(cal_next_ms),
        "pending_events": summarize(cal_pend_ms),
    }
    print("  -> Calendar Stress:", results["suite_3_calendar_stress"])

    # Suite 4: Notion Databases & Notes (300 rows + aggregations)
    print("\n[Suite 4] Estresse de Tabelas Notion (300 linhas + agregações + edição)...")
    st, _, big_db, _, _ = req_json(
        "POST", "/api/v1/databases",
        body={
            "name": "Despesas & Projetos 300", "color": "verde",
            "columns": [
                {"id": "nome", "nome": "Item", "tipo": "nome", "w": 220},
                {"id": "val", "nome": "Valor", "tipo": "numero", "fmt": "real", "w": 130},
                {"id": "cat", "nome": "Categoria", "tipo": "selecao", "w": 140, "opc": [
                    {"id": "c1", "nome": "Casa", "cor": "azul"}, {"id": "c2", "nome": "Viagem", "cor": "coral"},
                ]},
            ],
            "calculations": {"val": "soma", "nome": "cont"},
        },
        headers=auth_hdr,
    )
    assert st == 200
    db_ops = [
        {
            "op_id": str(uuid.uuid4()), "entity_type": "note", "entity_id": str(uuid.uuid4()),
            "action": "upsert", "schema_version": 2, "base_version": None,
            "client_timestamp": "2026-12-30T23:05:00Z",
            "payload": {"database_id": big_db["id"], "title": f"Item {i}", "custom_props": {"val": 100.5 + i, "cat": "c1" if i % 2 == 0 else "c2"}},
        }
        for i in range(300)
    ]
    st, _, _, _, _ = req_json("POST", "/api/v1/sync/push", body={"ops": db_ops}, headers=auth_hdr, timeout=120)
    assert st == 200

    db_get_ms = []
    for _ in range(25):
        st, _, d_db, _, ms = req_json("GET", f"/api/v1/databases/{big_db['id']}", headers=auth_hdr)
        assert st == 200 and len(d_db["rows"]) == 300 and d_db["aggregates"]["nome"] == 300
        db_get_ms.append(ms)
    results["suite_4_databases_300"] = {"get_detail_300_rows_and_aggregates": summarize(db_get_ms)}
    print("  -> Databases 300:", results["suite_4_databases_300"])

    # Suite 5: Infinite 1-Based Bookshelf (200 books/mangas)
    print("\n[Suite 5] Estresse da Estante Infinita 1-based (200 obras -> pointers, window jumps, reorder)...")
    book_ids = [str(uuid.uuid4()) for _ in range(200)]
    book_ops = [
        {
            "op_id": str(uuid.uuid4()), "entity_type": "media_entry", "entity_id": bid,
            "action": "upsert", "schema_version": 2, "base_version": None,
            "client_timestamp": "2026-12-30T23:06:00Z",
            "payload": {
                "kind": "book" if i % 2 == 0 else "manga",
                "title": f"Obra Estante #{i + 1}",
                "user_status": ["watching", "plan_to_watch", "completed"][i % 3],
                "total_pages": 180 + (i % 400),
                "shelf_order": i,
                "spine_style": {"color": "#2f76ba"},
            },
        }
        for i, bid in enumerate(book_ids)
    ]
    st, _, _, _, _ = req_json("POST", "/api/v1/sync/push", body={"ops": book_ops}, headers=auth_hdr, timeout=120)
    assert st == 200

    ptr_ms, win_ms = [], []
    for _ in range(25):
        st, _, ptrs, _, ms = req_json("GET", "/api/v1/entertainment/shelf/pointers?group=shelf&per_shelf=8", headers=auth_hdr)
        assert st == 200 and ptrs["first_shelf"] == 1 and ptrs["total_items"] >= 200 and ptrs["pointers"][0]["shelf_index"] == 1
        ptr_ms.append(ms)
    for s_idx in [1, 5, 12, 20, 25]:
        for _ in range(5):
            st, _, win, _, ms = req_json(
                "GET", f"/api/v1/entertainment/shelf/window?group=shelf&per_shelf=8&shelf_start={s_idx}&shelf_end={s_idx + 1}",
                headers=auth_hdr,
            )
            assert st == 200 and win["paging"]["first_shelf"] == 1 and (s_idx > 1 or win["paging"]["has_prev"] is False)
            win_ms.append(ms)
    st, _, reord, _, reord_ms = req_json("POST", "/api/v1/entertainment/reorder", body={"ids": list(reversed(book_ids[:30]))}, headers=auth_hdr)
    assert st == 200 and reord["reordered"] == 30

    results["suite_5_shelf_1based_200"] = {
        "pointers_200": summarize(ptr_ms),
        "window_jumps": summarize(win_ms),
        "reorder_30_ms": round(reord_ms, 2),
    }
    print("  -> Shelf 1-based:", results["suite_5_shelf_1based_200"])

    # Suite 6: Sync v2 Burst (1,000 mixed ops + 8 concurrent writers with duplicate retries)
    print("\n[Suite 6] Rajada Sync Offline v2 (1.000 ops mistas + 8 writers concorrentes com retries)...")
    def make_mixed_ops(n, prefix):
        ops = []
        for i in range(n):
            mod = i % 4
            if mod == 0:
                ops.append({"op_id": str(uuid.uuid4()), "entity_type": "node", "entity_id": str(uuid.uuid4()),
                            "action": "upsert", "schema_version": 2, "base_version": None, "client_timestamp": "2026-12-30T23:10:00Z",
                            "payload": {"kind": "folder", "name": f"{prefix}_dir_{i}"}})
            elif mod == 1:
                ops.append({"op_id": str(uuid.uuid4()), "entity_type": "note_folder", "entity_id": str(uuid.uuid4()),
                            "action": "upsert", "schema_version": 2, "base_version": None, "client_timestamp": "2026-12-30T23:10:00Z",
                            "payload": {"name": f"{prefix}_cad_{i}", "style": "caderno", "color": "azul"}})
            elif mod == 2:
                ops.append({"op_id": str(uuid.uuid4()), "entity_type": "note", "entity_id": str(uuid.uuid4()),
                            "action": "upsert", "schema_version": 2, "base_version": None, "client_timestamp": "2026-12-30T23:10:00Z",
                            "payload": {"kind": "quick", "color": "amarelo", "title": f"{prefix}_q_{i}"}})
            else:
                ops.append({"op_id": str(uuid.uuid4()), "entity_type": "media_entry", "entity_id": str(uuid.uuid4()),
                            "action": "upsert", "schema_version": 2, "base_version": None, "client_timestamp": "2026-12-30T23:10:00Z",
                            "payload": {"kind": "anime", "title": f"{prefix}_an_{i}", "user_status": "plan_to_watch"}})
        return ops

    t_1k = time.perf_counter()
    for b in range(2):
        st, _, _, _, _ = req_json("POST", "/api/v1/sync/push", body={"ops": make_mixed_ops(500, f"b{b}")}, headers=auth_hdr, timeout=180)
        assert st == 200
    sync_1k_ms = (time.perf_counter() - t_1k) * 1000.0

    shared_dups = make_mixed_ops(20, "dupv6")
    batches = [make_mixed_ops(40, f"cw{w}") + shared_dups[:15] for w in range(8)]
    applied_c, dup_c, quar_c = 0, 0, 0
    def push_w(batch):
        st_w, _, d_w, _, _ = req_json("POST", "/api/v1/sync/push", body={"ops": batch}, headers=auth_hdr, timeout=120)
        assert st_w == 200
        return d_w["results"]
    t_cw = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        for res_list in ex.map(push_w, batches):
            for it in res_list:
                if it["status"] == "applied": applied_c += 1
                elif it["status"] == "duplicate": dup_c += 1
                elif it["status"] == "quarantined": quar_c += 1
    cw_ms = (time.perf_counter() - t_cw) * 1000.0
    assert applied_c == 8 * 40 + 15 and quar_c == 0, f"Sync stress mismatch: applied={applied_c} quar={quar_c}"

    results["suite_6_sync_v2_burst"] = {
        "push_1000_mixed_ms": round(sync_1k_ms, 2),
        "push_1000_ops_s": round(1000.0 / (sync_1k_ms / 1000.0), 1),
        "concurrent_8_writers_ms": round(cw_ms, 2),
        "applied": applied_c,
        "duplicates": dup_c,
        "false_quarantines": quar_c,
    }
    print("  -> Sync v2 Burst:", results["suite_6_sync_v2_burst"])

    # Suite 7: 1.00 GiB REAL PHOTO ALBUM BURST (256 x ~4 MB real 12MP JPEGs) + CONCURRENT EVERYDAY LOAD!
    print("\n[Suite 7] RAJADA REAL DE 1.00 GiB DE FOTOS (256 fotos 12MP ~4 MB via tus + tráfego cotidiano paralelo)...")
    photo_templates = sorted(ARTIFACTS_DIR.glob("photo_tpl_*.jpg"))
    assert len(photo_templates) >= 1, "Templates photo_tpl_*.jpg não encontrados em /bench-artifacts!"
    tpl_bytes_list = [p.read_bytes() for p in photo_templates]
    avg_tpl_mb = sum(len(b) for b in tpl_bytes_list) / len(tpl_bytes_list) / (1024 * 1024)
    target_bytes = 1024 * 1024 * 1024  # 1.00 GiB exact!
    total_photos = max(128, int(round(target_bytes / (avg_tpl_mb * 1024 * 1024))))
    dup_photos_count = 16
    unique_photos_count = total_photos - dup_photos_count
    print(f"  -> Templates carregados: {len(tpl_bytes_list)} (média {avg_tpl_mb:.2f} MB/foto) -> enviando {total_photos} fotos ({unique_photos_count} únicas + {dup_photos_count} duplicadas ≈ 1.00 GiB)!")

    st, _, album_folder, _, _ = req_json("POST", "/api/v1/nodes/folders", body={"name": "Álbum Viagem 1GB"}, headers=auth_hdr)
    assert st == 200
    album_id = album_folder["id"]

    # Background everyday user traffic thread running DURING the entire 1 GB upload & worker drain!
    stop_bg = threading.Event()
    bg_latencies = {"folder": [], "calendar": [], "search": [], "gallery": []}
    bg_errors = []

    def everyday_user_loop():
        idx = 0
        while not stop_bg.is_set():
            try:
                k = idx % 4
                if k == 0 and folder_10k:
                    st_b, _, _, _, ms_b = req_json("GET", f"/api/v1/nodes?parent_id={folder_10k}&limit=100", headers=auth_hdr)
                    if st_b == 200: bg_latencies["folder"].append(ms_b)
                    else: bg_errors.append(f"folder:{st_b}")
                elif k == 1:
                    st_b, _, _, _, ms_b = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
                    if st_b == 200: bg_latencies["calendar"].append(ms_b)
                    else: bg_errors.append(f"cal:{st_b}")
                elif k == 2:
                    st_b, _, _, _, ms_b = req_json("GET", "/api/v1/search?q=relatorio", headers=auth_hdr)
                    if st_b == 200: bg_latencies["search"].append(ms_b)
                    else: bg_errors.append(f"search:{st_b}")
                else:
                    st_b, _, _, _, ms_b = req_json("GET", f"/api/v1/nodes?parent_id={album_id}&media_only=true&limit=50", headers=auth_hdr)
                    if st_b == 200: bg_latencies["gallery"].append(ms_b)
                    else: bg_errors.append(f"gallery:{st_b}")
            except Exception as exc:
                bg_errors.append(str(exc))
            idx += 1
            time.sleep(0.06)

    bg_thread = threading.Thread(target=everyday_user_loop, daemon=True)
    bg_thread.start()

    uploaded_ids = []
    uploaded_bytes = 0
    upload_lock = threading.Lock()
    per_photo_up_ms = []

    # Primeiro cria 1 foto base para usar como alvo de dedup nas 16 duplicadas
    dup_source_bytes = inject_jpeg_comment(tpl_bytes_list[0], "Album_Viagem_1GB_DupSource")

    def upload_one_photo(i):
        nonlocal uploaded_bytes
        nid = str(uuid.uuid4())
        if i < unique_photos_count:
            base = tpl_bytes_list[i % len(tpl_bytes_list)]
            payload = inject_jpeg_comment(base, f"Album_Viagem_1GB_Foto_{i:04d}_{nid}")
        else:
            payload = dup_source_bytes
        up = tus_upload(
            token, device_id, f"IMG_20261230_{i:04d}.jpg", "image/jpeg",
            payload, parent_id=album_id, node_id=nid, chunk_size=4 * 1024 * 1024,
        )
        with upload_lock:
            uploaded_ids.append(nid)
            uploaded_bytes += len(payload)
            per_photo_up_ms.append(up["upload_ms"])

    t_burst_start = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
        list(ex.map(upload_one_photo, range(total_photos)))
    ingest_secs = max(time.perf_counter() - t_burst_start, 0.001)
    ingest_mb = uploaded_bytes / (1024 * 1024)
    ingest_mb_s = ingest_mb / ingest_secs
    print(f"  -> Upload HTTP/tusd concluído: {ingest_mb:.1f} MiB ({total_photos} fotos) em {ingest_secs:.2f}s ({ingest_mb_s:.1f} MB/s)!")

    # Aguarda o media_worker drenar 100% das fotos (gerando thumb + preview 1080p + ThumbHash + EXIF)
    t_drain_poll = time.perf_counter()
    ready_count = 0
    failed_count = 0
    drain_timeout = 300.0
    sample_hashes = []
    while (time.perf_counter() - t_drain_poll) < drain_timeout:
        cur_cursor = None
        rc, fc, total_seen = 0, 0, 0
        hashes_now = []
        while True:
            url = f"/api/v1/nodes?parent_id={album_id}&media_only=true&limit=500"
            if cur_cursor:
                url += f"&cursor={urllib.parse.quote(cur_cursor)}"
            st_g, _, page_g, _, _ = req_json("GET", url, headers=auth_hdr)
            assert st_g == 200
            for it in page_g["items"]:
                total_seen += 1
                ps = it["processing_state"]
                if ps == "ready":
                    rc += 1
                    if it.get("blake3_hash") and len(hashes_now) < 50:
                        hashes_now.append(it["blake3_hash"])
                elif ps == "failed":
                    fc += 1
            if not page_g["has_more"]:
                break
            cur_cursor = page_g["next_cursor"]
        ready_count, failed_count = rc, fc
        sample_hashes = hashes_now
        if rc + fc >= total_photos:
            break
        time.sleep(0.5)

    total_e2e_secs = max(time.perf_counter() - t_burst_start, 0.001)
    drain_extra_secs = max(time.perf_counter() - t_drain_poll, 0.001)
    stop_bg.set()
    bg_thread.join(timeout=5)

    results["suite_7_1gb_photo_burst"] = {
        "total_photos": total_photos,
        "unique_photos": unique_photos_count,
        "duplicate_photos": dup_photos_count,
        "total_mib": round(ingest_mb, 2),
        "ingest_secs": round(ingest_secs, 2),
        "ingest_throughput_mb_s": round(ingest_mb_s, 2),
        "per_photo_upload_ms": summarize(per_photo_up_ms),
        "worker_drain_after_ingest_secs": round(drain_extra_secs, 2),
        "end_to_end_1gb_ready_secs": round(total_e2e_secs, 2),
        "worker_photos_per_sec": round(ready_count / total_e2e_secs, 2),
        "ready_count": ready_count,
        "failed_count": failed_count,
        "concurrent_everyday_traffic_during_burst": {
            "errors": len(bg_errors),
            "folder_list": summarize(bg_latencies["folder"]),
            "calendar_month": summarize(bg_latencies["calendar"]),
            "search_ptbr": summarize(bg_latencies["search"]),
            "gallery_keyset": summarize(bg_latencies["gallery"]),
        },
    }
    print("  -> 1 GB Photo Burst:", json.dumps(results["suite_7_1gb_photo_burst"], indent=2))
    del tpl_bytes_list
    del dup_source_bytes

    # Suite 8: Gallery Keyset Scroll + 200 Thumbs Storm (cold/warm/304) + 40 Previews 1080p
    print("\n[Suite 8] Scroll da Galeria (Keyset O(1)) + 200 Thumbs (cold/warm/304) + 40 Previews 1080p...")
    gal_page_ms = []
    for _ in range(10):
        cur = None
        seen_ids = set()
        while True:
            u = f"/api/v1/nodes?parent_id={album_id}&media_only=true&limit=60"
            if cur:
                u += f"&cursor={urllib.parse.quote(cur)}"
            st_g, _, pg, _, ms_g = req_json("GET", u, headers=auth_hdr)
            assert st_g == 200
            gal_page_ms.append(ms_g)
            for it in pg["items"]:
                assert it["id"] not in seen_ids, "Duplicata no cursor da galeria!"
                seen_ids.add(it["id"])
            if not pg["has_more"]:
                break
            cur = pg["next_cursor"]
        assert len(seen_ids) == total_photos

    cold_thumb_ms, warm_thumb_ms, notmod_thumb_ms, preview_1080_ms = [], [], [], []
    unique_hashes = list(dict.fromkeys(sample_hashes))[:40]
    etags = {}
    for h in unique_hashes:
        st_t, hdr_t, _, ms_t = req("GET", f"/api/v1/thumbnails/{h}/thumb", headers=auth_hdr)
        assert st_t == 200
        cold_thumb_ms.append(ms_t)
        if hdr_t.get("etag"):
            etags[h] = hdr_t["etag"]
    # 200 warm thumbs via 4 keep-alive connections
    def warm_batch(hashes_sub, with_etag=False):
        conn = http.client.HTTPConnection(HOST, PORT, timeout=30)
        out = []
        try:
            for _ in range(5):
                for h in hashes_sub:
                    hdr = dict(auth_hdr)
                    if with_etag and h in etags:
                        hdr["If-None-Match"] = etags[h]
                    t0 = time.perf_counter()
                    conn.request("GET", f"/api/v1/thumbnails/{h}/thumb", headers=hdr)
                    r = conn.getresponse()
                    _ = r.read()
                    assert r.status == (304 if with_etag else 200)
                    out.append((time.perf_counter() - t0) * 1000.0)
        finally:
            conn.close()
        return out

    chunks_h = [unique_hashes[i::4] for i in range(4)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        for res_t in ex.map(lambda sub: warm_batch(sub, False), chunks_h):
            warm_thumb_ms.extend(res_t)
        for res_t in ex.map(lambda sub: warm_batch(sub, True), chunks_h):
            notmod_thumb_ms.extend(res_t)

    for h in unique_hashes:
        st_p, _, d_p, ms_p = req("GET", f"/api/v1/thumbnails/{h}/preview", headers=auth_hdr)
        assert st_p == 200 and len(d_p) > 5000
        preview_1080_ms.append(ms_p)

    results["suite_8_gallery_and_thumbs"] = {
        "gallery_keyset_page_60": summarize(gal_page_ms),
        "cold_thumbs_40": summarize(cold_thumb_ms),
        "warm_thumbs_200": summarize(warm_thumb_ms),
        "etag_304_thumbs_200": summarize(notmod_thumb_ms),
        "previews_1080p_40": summarize(preview_1080_ms),
    }
    print("  -> Gallery & Thumbs:", results["suite_8_gallery_and_thumbs"])

    # Suite 9: PDF On-Demand Page Rendering + 100 MB Range 206 Streaming
    print("\n[Suite 9] Renderização de PDF sob demanda (frio vs cache) + Streaming Range 206 (100 MB)...")
    pdf_bytes = generate_multipage_pdf(20)
    pdf_nid = str(uuid.uuid4())
    tus_upload(token, device_id, "Apostila_20p.pdf", "application/pdf", pdf_bytes, parent_id=album_id, node_id=pdf_nid)
    pdf_node, pdf_pipe_ms = wait_node_ready(auth_hdr, pdf_nid, timeout_s=60.0)
    assert pdf_node and pdf_node.get("page_count") == 20

    pdf_cold_ms, pdf_warm_ms = [], []
    for p in range(1, 6):
        st_p, _, d_p, ms_p = req("GET", f"/api/v1/nodes/{pdf_nid}/pages/{p}", headers=auth_hdr)
        assert st_p == 200 and d_p[:4] == b"RIFF", f"PDF page {p} inválida: {st_p}"
        pdf_cold_ms.append(ms_p)
    for _ in range(4):
        for p in range(1, 6):
            st_p, _, _, ms_p = req("GET", f"/api/v1/nodes/{pdf_nid}/pages/{p}", headers=auth_hdr)
            assert st_p == 200
            pdf_warm_ms.append(ms_p)

    # 100 MB streaming (enviado em chunks de 8 MB sem alocar 100 MB de uma vez no cliente 256MB!)
    chunk_8mb = os.urandom(1024 * 1024) * 8
    blob_100mb_nid = str(uuid.uuid4())
    total_100mb = 96 * 1024 * 1024  # 12 x 8 MiB = 96 MiB
    meta_hdr = ",".join([
        f"filename {base64.b64encode(b'Video_Stream_96MB.bin').decode('ascii')}",
        f"filetype {base64.b64encode(b'application/octet-stream').decode('ascii')}",
        f"parent_id {base64.b64encode(album_id.encode('ascii')).decode('ascii')}",
        f"node_id {base64.b64encode(blob_100mb_nid.encode('ascii')).decode('ascii')}",
    ])
    base_tus = {"Authorization": f"Bearer {token}", "X-Device-Id": str(device_id), "Tus-Resumable": "1.0.0"}
    st_c, hdr_c, _, _ = req("POST", "/uploads/", headers={**base_tus, "Upload-Length": str(total_100mb), "Upload-Metadata": meta_hdr})
    assert st_c == 201
    up_path = urllib.parse.urlparse(hdr_c["location"]).path
    t_up96 = time.perf_counter()
    off = 0
    while off < total_100mb:
        st_p, hdr_p, _, _ = req("PATCH", up_path, body=chunk_8mb, headers={**base_tus, "Upload-Offset": str(off), "Content-Type": "application/offset+octet-stream"}, raw_body=True, timeout=180)
        assert st_p in (200, 204)
        off = int(hdr_p.get("upload-offset", off + len(chunk_8mb)))
    up96_mb_s = 96.0 / max(time.perf_counter() - t_up96, 0.001)
    del chunk_8mb

    # Aguarda o hook assíncrono post-finish do tusd registrar o nó de 96 MB no Postgres
    t_pf = time.perf_counter()
    node_exists = False
    while (time.perf_counter() - t_pf) < 15.0:
        st_chk, _, _, _, _ = req_json("GET", f"/api/v1/nodes/{blob_100mb_nid}", headers=auth_hdr)
        if st_chk == 200:
            node_exists = True
            break
        time.sleep(0.02)
    assert node_exists, "post-finish do upload de 96 MB não registrou o nó a tempo"
    post_finish_wait_ms = round((time.perf_counter() - t_pf) * 1000.0, 2)

    range_206_ms = []
    for i in range(30):
        s_off = i * 2 * 1024 * 1024
        e_off = s_off + 1024 * 1024 - 1
        st_r, _, d_r, ms_r = req("GET", f"/api/v1/nodes/{blob_100mb_nid}/content", headers={**auth_hdr, "Range": f"bytes={s_off}-{e_off}"})
        assert st_r == 206 and len(d_r) == 1024 * 1024, f"Range 206 falhou: st={st_r} len={len(d_r)}"
        range_206_ms.append(ms_r)

    # Full stream download reading in chunks (sem estourar 256MB no cliente!)
    conn = http.client.HTTPConnection(HOST, PORT, timeout=180)
    t_dl96 = time.perf_counter()
    conn.request("GET", f"/api/v1/nodes/{blob_100mb_nid}/content", headers=auth_hdr)
    resp_dl = conn.getresponse()
    assert resp_dl.status == 200
    dl_got = 0
    while True:
        buf = resp_dl.read(512 * 1024)
        if not buf:
            break
        dl_got += len(buf)
    dl96_secs = max(time.perf_counter() - t_dl96, 0.001)
    conn.close()
    assert dl_got == total_100mb
    dl96_mb_s = 96.0 / dl96_secs

    results["suite_9_pdf_and_streaming"] = {
        "pdf_20p_pipeline_ms": pdf_pipe_ms,
        "pdf_page_cold_5x": summarize(pdf_cold_ms),
        "pdf_page_warm_20x": summarize(pdf_warm_ms),
        "upload_96mb_mb_s": round(up96_mb_s, 2),
        "upload_96mb_post_finish_wait_ms": post_finish_wait_ms,
        "range_206_1mb_30x": summarize(range_206_ms),
        "stream_download_96mb_mb_s": round(dl96_mb_s, 2),
    }
    print("  -> PDF & Streaming:", results["suite_9_pdf_and_streaming"])

    # Suite 10: 30s Sustained Multi-Device Everyday Simulation (Phone + PC simultaneous traffic)
    print("\n[Suite 10] Simulação cotidiana sustentada por 30s (PC + Celular: Drive, Galeria, Notas, Calendário, Estante, Sync)...")
    stop_s10 = threading.Event()
    s10_lat = []
    s10_errs = []
    s10_ops = 0
    s10_lock = threading.Lock()

    def everyday_worker(wid):
        nonlocal s10_ops
        step = wid
        while not stop_s10.is_set():
            try:
                m = step % 7
                if m == 0:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/home/overview", headers=auth_hdr)
                elif m == 1:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/calendar/range?start=2027-01-01&end=2027-01-31", headers=auth_hdr)
                elif m == 2:
                    st_x, _, _, _, ms_x = req_json("GET", f"/api/v1/nodes?parent_id={album_id}&media_only=true&limit=50", headers=auth_hdr)
                elif m == 3:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/search?q=estante", headers=auth_hdr)
                elif m == 4:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/entertainment/shelf/window?group=shelf&per_shelf=8&shelf_start=1&shelf_end=2", headers=auth_hdr)
                elif m == 5:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/note-folders", headers=auth_hdr)
                else:
                    st_x, _, _, _, ms_x = req_json("GET", "/api/v1/system/storage", headers=auth_hdr)
                with s10_lock:
                    s10_ops += 1
                    if st_x == 200:
                        s10_lat.append(ms_x)
                    else:
                        s10_errs.append(f"m{m}:{st_x}")
            except Exception as exc:
                with s10_lock:
                    s10_errs.append(str(exc))
            step += 1

    t_s10 = time.perf_counter()
    workers_s10 = [threading.Thread(target=everyday_worker, args=(w,)) for w in range(4)]
    for t in workers_s10: t.start()
    time.sleep(30.0)
    stop_s10.set()
    for t in workers_s10: t.join()
    s10_secs = max(time.perf_counter() - t_s10, 0.001)

    results["suite_10_sustained_everyday_30s"] = {
        "duration_secs": round(s10_secs, 2),
        "total_requests": s10_ops,
        "req_per_sec": round(s10_ops / s10_secs, 1),
        "errors": len(s10_errs),
        "latency": summarize(s10_lat),
    }
    print("  -> Sustained 30s:", results["suite_10_sustained_everyday_30s"])

    out_path = ARTIFACTS_DIR / "bench_v6_results.json"
    out_path.write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf-8")
    print("\n=== BATERIA INTENSIVA v0.6 CONCLUÍDA COM SUCESSO ===")


if __name__ == "__main__":
    main()
