#!/usr/bin/env python3
"""
Bateria completa de testes de velocidade, eficiência, concorrência e mídia
executada dentro do container cliente de pouca RAM (256 MB).

Mede:
  1. Healthcheck latency (p50/p95/p99)
  2. Auth setup + login (Argon2id)
  3. Tree listing (100 itens e 10.000 itens), patch (move root + anti-ciclo), trash
  4. Busca global PT-BR (acentos, 2-char prefix, substring, custom_props)
  5. Offline Sync Push (100 ops e 500 ops), Pull (500 eventos + compressão) e Stress concorrente (8 writers x retries)
  6. Uploads reais via tus (5x fotos 4K, 1x PDF 50 páginas, 1x vídeo MP4, 1x binário 50 MB) + pipeline media_jobs + dedup BLAKE3
  7. Rajada de 100 thumbnails concorrentes (200 vs 304) + Streaming Range 206 + throughput MB/s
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


def req(method, path, body=None, headers=None, timeout=60, raw_body=False):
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


def req_json(method, path, body=None, headers=None, timeout=60):
    status, hdrs, data, ms = req(method, path, body=body, headers=headers, timeout=timeout)
    if hdrs.get("content-encoding") == "gzip":
        data = gzip.decompress(data)
    try:
        parsed = json.loads(data.decode("utf-8")) if data else None
    except Exception:
        parsed = data.decode("utf-8", errors="replace")
    return status, hdrs, parsed, len(data), ms


def generate_4k_png(width=3840, height=2160, seed=1):
    """Gera PNG 4K RGB válido em memória (sem Pillow) para testar decode + EXIF + ThumbHash + WebP."""
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    # Cria uma linha base e varia levemente por faixa para manter geração rápida no cliente 256MB
    raw_rows = bytearray()
    for y in range(height):
        raw_rows.append(0)  # filter type 0
        r = (y * 255 // height + seed * 37) & 0xFF
        g = ((y // 16) * 17 + seed * 53) & 0xFF
        b = (255 - (y * 255 // height) + seed * 19) & 0xFF
        # Faixas horizontais + bloco colorido para ThumbHash realista
        block = bytes([r, g, b]) * (width // 4)
        block2 = bytes([(r ^ 0x55), (g ^ 0x33), (b ^ 0xAA)]) * (width // 4)
        block3 = bytes([(r + 60) & 0xFF, (g + 120) & 0xFF, (b + 30) & 0xFF]) * (width // 4)
        block4 = bytes([b, r, g]) * (width - 3 * (width // 4))
        raw_rows.extend(block)
        raw_rows.extend(block2)
        raw_rows.extend(block3)
        raw_rows.extend(block4)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=1)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def generate_multipage_pdf(num_pages=50):
    """Gera PDF válido de N páginas (testa pdfinfo page_count + pdftoppm somente pág 1)."""
    objs = []
    # 1: Catalog, 2: Pages
    page_ids = []
    # Reserve slots 1 and 2
    objs.append(b"")
    objs.append(b"")
    # 3: Font
    objs.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    font_id = 3

    for p in range(1, num_pages + 1):
        content = f"BT /F1 24 Tf 72 720 Td (Relatorio Tecnico TCC - Pagina {p} de {num_pages}) Tj ET\n".encode("ascii")
        content_id = len(objs) + 1
        objs.append(f"<< /Length {len(content)} >>\nstream\n".encode("ascii") + content + b"endstream")
        page_id = len(objs) + 1
        page_ids.append(page_id)
        objs.append(
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 {font_id} 0 R >> >> /Contents {content_id} 0 R >>".encode(
                "ascii"
            )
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
    out.extend(
        f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode(
            "ascii"
        )
    )
    return bytes(out)


def tus_upload(token, device_id, filename, mime_type, data_bytes, parent_id=None, node_id=None, chunk_size=4 * 1024 * 1024):
    """Realiza upload real via protocolo tus v1.0.0 através do Caddy -> tusd -> API hooks."""
    meta_pairs = [
        ("filename", filename),
        ("filetype", mime_type),
    ]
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

    # 1. POST /uploads/ (pre-create)
    create_hdrs = {
        **base_headers,
        "Upload-Length": str(len(data_bytes)),
        "Upload-Metadata": meta_header,
    }
    st, hdrs, body, create_ms = req("POST", "/uploads/", headers=create_hdrs, timeout=60)
    if st != 201:
        raise RuntimeError(f"tus pre-create falhou: HTTP {st} {body[:200]}")

    location = hdrs.get("location", "")
    parsed_loc = urllib.parse.urlparse(location)
    upload_path = parsed_loc.path

    # 2. PATCH em chunks
    offset = 0
    total = len(data_bytes)
    t_upload_start = time.perf_counter()
    last_patch_ms = 0.0
    while offset < total:
        end = min(offset + chunk_size, total)
        chunk = data_bytes[offset:end]
        patch_hdrs = {
            **base_headers,
            "Upload-Offset": str(offset),
            "Content-Type": "application/offset+octet-stream",
        }
        st, hdrs, body, patch_ms = req("PATCH", upload_path, body=chunk, headers=patch_hdrs, raw_body=True, timeout=180)
        if st not in (200, 204):
            raise RuntimeError(f"tus PATCH falhou no offset {offset}: HTTP {st} {body[:200]}")
        offset = int(hdrs.get("upload-offset", end))
        last_patch_ms = patch_ms

    upload_secs = max(time.perf_counter() - t_upload_start, 0.001)
    mb_s = (total / (1024 * 1024)) / upload_secs
    return {
        "create_ms": round(create_ms, 2),
        "final_patch_post_finish_ms": round(last_patch_ms, 2),
        "total_upload_ms": round(upload_secs * 1000.0, 2),
        "throughput_mb_s": round(mb_s, 2),
    }


def wait_node_ready(auth_hdr, node_id, timeout_s=60.0):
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
            time.sleep(0.025)
    finally:
        conn.close()
    return None, round((time.perf_counter() - t0) * 1000.0, 2)


def main():
    results = {"meta": {"base_url": BASE_URL, "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}}

    # 1. Healthcheck
    print("[1/7] Testando /api/v1/health (100 reqs)...")
    health_ms = []
    for _ in range(100):
        st, _, data, _, ms = req_json("GET", "/api/v1/health")
        assert st == 200 and data.get("status") == "ok", f"Health falhou: {st} {data}"
        health_ms.append(ms)
    results["health"] = summarize(health_ms)
    print("  -> health:", results["health"])

    # 2. Auth Setup / Login
    print("[2/7] Testando Auth (Argon2id setup/login)...")
    st, _, auth_data, _, setup_ms = req_json(
        "POST",
        "/api/v1/auth/setup",
        body={
            "username": "breno",
            "password": "BenchPassword2026!",
            "device_name": "Cliente Bench 256MB",
            "platform": "linux",
            "app_version": "0.1.0",
        },
    )
    if st == 409:
        st, _, auth_data, _, setup_ms = req_json(
            "POST",
            "/api/v1/auth/login",
            body={
                "username": "breno",
                "password": "BenchPassword2026!",
                "device_name": "Cliente Bench 256MB",
                "platform": "linux",
                "app_version": "0.1.0",
            },
        )
    assert st == 200, f"Auth falhou: {st} {auth_data}"
    token = auth_data["access_token"]
    device_id = auth_data["device_id"]
    auth_hdr = {"Authorization": f"Bearer {token}"}
    results["auth"] = {"setup_or_login_ms": round(setup_ms, 2), "device_id": device_id}
    print("  -> auth:", results["auth"])

    # 3. Tree Listing (100 itens & 10.000 itens), Patch/Cycles/Root Move, Delete
    print("[3/7] Testando árvore de arquivos (100 e 10.000 itens + corretude move/ciclo)...")
    folder_100 = os.environ.get("BENCH_FOLDER_100")
    folder_10k = os.environ.get("BENCH_FOLDER_10K")

    list_100_ms = []
    list_100_bytes = 0
    if folder_100:
        for _ in range(30):
            st, _, data, raw_len, ms = req_json("GET", f"/api/v1/nodes?parent_id={folder_100}", headers=auth_hdr)
            assert st == 200, f"list 100 falhou: {st}"
            list_100_ms.append(ms)
            list_100_bytes = raw_len

    list_10k_ms = []
    list_10k_bytes = 0
    list_10k_count = 0
    if folder_10k:
        for _ in range(15):
            st, _, data, raw_len, ms = req_json("GET", f"/api/v1/nodes?parent_id={folder_10k}", headers=auth_hdr)
            assert st == 200, f"list 10k falhou: {st}"
            list_10k_ms.append(ms)
            list_10k_bytes = raw_len
            list_10k_count = len(data) if isinstance(data, list) else len(data.get("items", []))

    # Teste de corretude: criar pasta A -> B -> tentar mover A dentro de B (ciclo!) + mover B para raiz (parent_id: null)
    st_a, _, fa, _, create_ms = req_json("POST", "/api/v1/nodes/folders", body={"name": "Bench_A"}, headers=auth_hdr)
    st_b, _, fb, _, _ = req_json("POST", "/api/v1/nodes/folders", body={"name": "Bench_B", "parent_id": fa["id"]}, headers=auth_hdr)
    st_cycle, _, _, _, _ = req_json("PATCH", f"/api/v1/nodes/{fa['id']}", body={"parent_id": fb["id"]}, headers=auth_hdr)
    st_root, _, fb_moved, _, patch_ms = req_json("PATCH", f"/api/v1/nodes/{fb['id']}", body={"parent_id": None}, headers=auth_hdr)
    moved_to_root_ok = (st_root == 200 and fb_moved.get("parent_id") is None)
    cycle_blocked_ok = (st_cycle in (400, 409))
    # Cleanup folders
    req_json("DELETE", f"/api/v1/nodes/{fa['id']}", headers=auth_hdr)
    req_json("DELETE", f"/api/v1/nodes/{fb['id']}", headers=auth_hdr)

    results["tree"] = {
        "list_100": {**summarize(list_100_ms), "payload_bytes": list_100_bytes},
        "list_10k": {**summarize(list_10k_ms), "payload_bytes": list_10k_bytes, "items_returned": list_10k_count},
        "create_folder_ms": round(create_ms, 2),
        "patch_node_ms": round(patch_ms, 2),
        "cycle_indirect_blocked": cycle_blocked_ok,
        "move_to_root_null_works": moved_to_root_ok,
    }
    print("  -> tree:", results["tree"])

    # 4. Busca Global PT-BR
    print("[4/7] Testando busca global PT-BR (/api/v1/search)...")
    st_s, _, s_data, _, _ = req_json("GET", "/api/v1/search?q=relatorio", headers=auth_hdr)
    if st_s == 404:
        results["search"] = {"available": False}
    else:
        queries = ["relatorio", "re", "fisica", "japao", "tcc"]
        search_lat = []
        accent_hits = 0
        for q_term in queries:
            for _ in range(10):
                st_q, _, d_q, _, ms_q = req_json("GET", f"/api/v1/search?q={urllib.parse.quote(q_term)}", headers=auth_hdr)
                assert st_q == 200, f"search falhou: {st_q} {d_q}"
                search_lat.append(ms_q)
                if q_term == "relatorio":
                    items = d_q if isinstance(d_q, list) else d_q.get("results", [])
                    accent_hits = len(items)
        results["search"] = {
            "available": True,
            **summarize(search_lat),
            "accent_query_relatorio_hits": accent_hits,
        }
    print("  -> search:", results["search"])

    # 5. Offline Sync Push (100 & 500 ops), Pull (500 eventos + compressão), Stress concorrente
    print("[5/7] Testando Sync Push (100/500 ops), Pull e Stress concorrente (8 writers)...")
    def make_ops(n, prefix):
        return [
            {
                "op_id": str(uuid.uuid4()),
                "entity_type": "node",
                "entity_id": str(uuid.uuid4()),
                "action": "upsert",
                "schema_version": 1,
                "base_version": None,
                "client_timestamp": "2026-12-28T22:00:00Z",
                "payload": {"kind": "folder", "name": f"{prefix}_{i}", "is_pinned": False},
            }
            for i in range(n)
        ]

    st100, _, r100, _, push100_ms = req_json("POST", "/api/v1/sync/push", body={"ops": make_ops(100, "s100")}, headers=auth_hdr, timeout=120)
    assert st100 == 200, f"push 100 falhou: {st100} {r100}"
    st500, _, r500, _, push500_ms = req_json("POST", "/api/v1/sync/push", body={"ops": make_ops(500, "s500")}, headers=auth_hdr, timeout=180)
    assert st500 == 200, f"push 500 falhou: {st500} {r500}"

    # Pull 500 com Accept-Encoding: gzip para verificar compressão real
    pull_ms = []
    pull_wire_bytes = 0
    pull_raw_bytes = 0
    pull_encoding = "none"
    for _ in range(20):
        st_p, hdrs_p, raw_p, ms_p = req("GET", "/api/v1/sync/pull?since=0&limit=500", headers={**auth_hdr, "Accept-Encoding": "gzip"})
        assert st_p == 200, f"pull falhou: {st_p}"
        pull_ms.append(ms_p)
        pull_wire_bytes = len(raw_p)
        pull_encoding = hdrs_p.get("content-encoding", "none")
        pull_raw_bytes = len(gzip.decompress(raw_p)) if pull_encoding == "gzip" else len(raw_p)

    # Stress concorrente: 8 writers enviando 40 ops cada (320 novas + 80 retries duplicados concorrentes)
    st_cur, _, cur_pull, _, _ = req_json("GET", "/api/v1/sync/pull?since=0&limit=1", headers=auth_hdr)
    # Pega maior seq atual paginando até o fim
    cursor_before = 0
    while True:
        _, _, p_d, _, _ = req_json("GET", f"/api/v1/sync/pull?since={cursor_before}&limit=500", headers=auth_hdr)
        cursor_before = p_d["next_seq"]
        if not p_d["has_more"]:
            break

    shared_dup_ops = make_ops(20, "dup_race")
    writer_batches = [make_ops(30, f"w{w}") + shared_dup_ops[:10] for w in range(8)]
    quarantined_count = 0
    applied_total = 0
    duplicate_total = 0

    def push_worker(ops_batch):
        st_w, _, d_w, _, _ = req_json("POST", "/api/v1/sync/push", body={"ops": ops_batch}, headers=auth_hdr, timeout=120)
        assert st_w == 200, f"stress push falhou: {st_w} {d_w}"
        return d_w["results"]

    t_stress = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        futs = [ex.submit(push_worker, b) for b in writer_batches]
        for fut in concurrent.futures.as_completed(futs):
            for item in fut.result():
                if item["status"] == "applied":
                    applied_total += 1
                elif item["status"] == "duplicate":
                    duplicate_total += 1
                elif item["status"] == "quarantined":
                    quarantined_count += 1
    stress_ms = round((time.perf_counter() - t_stress) * 1000.0, 2)

    # Verifica que TODOS os applied_total eventos aparecem em ordem estrita no pull
    seen_seqs = []
    cur = cursor_before
    while True:
        _, _, p_d, _, _ = req_json("GET", f"/api/v1/sync/pull?since={cur}&limit=500", headers=auth_hdr)
        for ev in p_d["events"]:
            seen_seqs.append(ev["seq"])
        cur = p_d["next_seq"]
        if not p_d["has_more"]:
            break

    strictly_ordered = all(seen_seqs[i] < seen_seqs[i + 1] for i in range(len(seen_seqs) - 1))
    expected_new = 8 * 30 + 10  # 240 únicas + 10 shared aplicadas 1 vez

    results["sync"] = {
        "push_100_ms": round(push100_ms, 2),
        "push_100_ops_s": round(100.0 / (push100_ms / 1000.0), 1),
        "push_500_ms": round(push500_ms, 2),
        "push_500_ops_s": round(500.0 / (push500_ms / 1000.0), 1),
        "pull_500": {
            **summarize(pull_ms),
            "encoding": pull_encoding,
            "wire_bytes": pull_wire_bytes,
            "raw_bytes": pull_raw_bytes,
        },
        "stress_8_writers": {
            "total_ms": stress_ms,
            "expected_applied": expected_new,
            "actual_applied": applied_total,
            "duplicates": duplicate_total,
            "quarantined_false_positives": quarantined_count,
            "events_pulled": len(seen_seqs),
            "zero_lost_events": len(seen_seqs) == applied_total and applied_total == expected_new,
            "strictly_ordered": strictly_ordered,
        },
    }
    print("  -> sync:", results["sync"])

    # 6. Uploads reais via tus + Media Pipeline (4K PNGs, PDF 50 pags, MP4, 50 MB bin)
    print("[6/7] Testando uploads reais tus + pipeline de mídia (5x 4K PNG, PDF 50p, MP4, 50MB)...")
    st_mf, _, media_folder, _, _ = req_json("POST", "/api/v1/nodes/folders", body={"name": "Bench_Media"}, headers=auth_hdr)
    mf_id = media_folder["id"]

    # 5x 4K PNGs (incluindo 1 duplicada para testar dedup BLAKE3!)
    img_jobs = []
    first_4k_bytes = None
    for i in range(1, 5):
        png_bytes = generate_4k_png(3840, 2160, seed=i)
        if i == 1:
            first_4k_bytes = png_bytes
        nid = str(uuid.uuid4())
        up = tus_upload(token, device_id, f"Foto_4K_Viagem_{i}.png", "image/png", png_bytes, parent_id=mf_id, node_id=nid)
        node_done, wait_ms = wait_node_ready(auth_hdr, nid, timeout_s=60.0)
        img_jobs.append({
            "file": f"Foto_4K_{i}.png",
            "size_kb": round(len(png_bytes) / 1024.0, 1),
            "upload": up,
            "pipeline_wait_ms": wait_ms,
            "has_preview": node_done.get("has_preview") if node_done else False,
            "has_higher_quality": node_done.get("has_higher_quality") if node_done else False,
            "has_thumbhash": bool(node_done.get("thumbhash")) if node_done else False,
            "blake3_hash": node_done.get("blake3_hash") if node_done else None,
        })

    # Upload duplicado da 1a foto 4K (testa dedup BLAKE3)
    dup_nid = str(uuid.uuid4())
    dup_up = tus_upload(token, device_id, "Foto_4K_Duplicada.png", "image/png", first_4k_bytes, parent_id=mf_id, node_id=dup_nid)
    dup_done, dup_wait_ms = wait_node_ready(auth_hdr, dup_nid, timeout_s=60.0)

    # PDF 50 páginas
    pdf_bytes = generate_multipage_pdf(50)
    pdf_nid = str(uuid.uuid4())
    pdf_up = tus_upload(token, device_id, "Relatório_50_Páginas_TCC.pdf", "application/pdf", pdf_bytes, parent_id=mf_id, node_id=pdf_nid)
    pdf_done, pdf_wait_ms = wait_node_ready(auth_hdr, pdf_nid, timeout_s=60.0)

    # Vídeo MP4 (se pré-gerado no volume compartilhado /bench-artifacts/sample.mp4)
    video_res = {"skipped": True}
    sample_mp4 = ARTIFACTS_DIR / "sample.mp4"
    if sample_mp4.is_file():
        mp4_bytes = sample_mp4.read_bytes()
        vid_nid = str(uuid.uuid4())
        vid_up = tus_upload(token, device_id, "Demo_Video_720p.mp4", "video/mp4", mp4_bytes, parent_id=mf_id, node_id=vid_nid)
        vid_done, vid_wait_ms = wait_node_ready(auth_hdr, vid_nid, timeout_s=60.0)
        video_res = {
            "size_kb": round(len(mp4_bytes) / 1024.0, 1),
            "upload": vid_up,
            "pipeline_wait_ms": vid_wait_ms,
            "has_preview": vid_done.get("has_preview") if vid_done else False,
            "duration_ms": vid_done.get("duration_ms") if vid_done else None,
        }

    # Binário 50 MB (streaming + upload throughput + BLAKE3)
    blob_50mb = os.urandom(1024 * 1024) * 50
    blob_nid = str(uuid.uuid4())
    blob_up = tus_upload(token, device_id, "Backup_Teste_50MB.bin", "application/octet-stream", blob_50mb, parent_id=mf_id, node_id=blob_nid, chunk_size=8 * 1024 * 1024)
    blob_done, blob_wait_ms = wait_node_ready(auth_hdr, blob_nid, timeout_s=90.0)
    del blob_50mb  # libera RAM no cliente 256MB!

    results["media_and_uploads"] = {
        "images_4k": img_jobs,
        "image_4k_pipeline_summary": summarize([x["pipeline_wait_ms"] for x in img_jobs]),
        "duplicate_4k_pipeline_ms": dup_wait_ms,
        "pdf_50p": {
            "size_kb": round(len(pdf_bytes) / 1024.0, 1),
            "upload": pdf_up,
            "pipeline_wait_ms": pdf_wait_ms,
            "has_preview": pdf_done.get("has_preview") if pdf_done else False,
            "page_count": pdf_done.get("page_count") if pdf_done else None,
        },
        "video_mp4": video_res,
        "binary_50mb": {
            "upload": blob_up,
            "blake3_pipeline_wait_ms": blob_wait_ms,
            "blake3_ok": bool(blob_done and blob_done.get("blake3_hash")),
        },
    }
    print("  -> media 4K summary:", results["media_and_uploads"]["image_4k_pipeline_summary"], "| dup:", dup_wait_ms, "ms | pdf:", pdf_wait_ms, "ms | 50MB up:", blob_up["throughput_mb_s"], "MB/s")

    # 7. Thumbnails Burst (100 concurrent 200 + 304) & Streaming Range 206 + Full Download MB/s
    print("[7/7] Testando 100 thumbnails concorrentes (200 e 304) + Streaming Range 206 (50MB)...")
    sample_hash = img_jobs[0]["blake3_hash"]
    thumb_200_ms = []
    thumb_bytes = 0
    preview_bytes = 0
    thumb_etag = None

    if sample_hash:
        st_t, h_t, d_t, _ = req("GET", f"/api/v1/thumbnails/{sample_hash}/thumb", headers=auth_hdr)
        thumb_bytes = len(d_t) if st_t == 200 else 0
        thumb_etag = h_t.get("etag")
        st_p, _, d_p, _ = req("GET", f"/api/v1/thumbnails/{sample_hash}/preview", headers=auth_hdr)
        preview_bytes = len(d_p) if st_p == 200 else 0

        def keepalive_thumb_batch(n_reqs, with_etag=False):
            conn = http.client.HTTPConnection(HOST, PORT, timeout=30)
            h = dict(auth_hdr)
            if with_etag and thumb_etag:
                h["If-None-Match"] = thumb_etag
            times = []
            statuses = set()
            try:
                for _ in range(n_reqs):
                    t0 = time.perf_counter()
                    conn.request("GET", f"/api/v1/thumbnails/{sample_hash}/thumb", headers=h)
                    r = conn.getresponse()
                    _ = r.read()
                    times.append((time.perf_counter() - t0) * 1000.0)
                    statuses.add(r.status)
            finally:
                conn.close()
            return statuses, times

        # Pool Keep-Alive realista (4 conexões paralelas x 25 reqs = 100 thumbnails, igual Flutter/Dio)
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            for sts, times in ex.map(lambda _: keepalive_thumb_batch(25, False), range(4)):
                assert sts == {200}, f"thumb 200 inesperado: {sts}"
                thumb_200_ms.extend(times)

        thumb_304_ms = []
        thumb_304_statuses = set()
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            for sts, times in ex.map(lambda _: keepalive_thumb_batch(25, True), range(4)):
                thumb_304_statuses.update(sts)
                thumb_304_ms.extend(times)
    else:
        thumb_304_ms = []
        thumb_304_statuses = set()

    # Range 206 (30 chunks de 1 MB) + Full 50 MB streaming download
    range_ms = []
    for i in range(30):
        start = i * 1024 * 1024
        end = start + 1024 * 1024 - 1
        st_r, _, d_r, m_r = req("GET", f"/api/v1/nodes/{blob_nid}/content", headers={**auth_hdr, "Range": f"bytes={start}-{end}"})
        assert st_r == 206 and len(d_r) == 1024 * 1024, f"Range 206 falhou: {st_r} len={len(d_r)}"
        range_ms.append(m_r)

    t_dl = time.perf_counter()
    st_dl, _, d_dl, _ = req("GET", f"/api/v1/nodes/{blob_nid}/content", headers=auth_hdr, timeout=120)
    dl_secs = max(time.perf_counter() - t_dl, 0.001)
    assert st_dl == 200 and len(d_dl) == 50 * 1024 * 1024
    dl_mb_s = 50.0 / dl_secs

    results["thumbnails_and_streaming"] = {
        "thumb_webp_bytes": thumb_bytes,
        "preview_webp_bytes": preview_bytes,
        "thumb_100_concurrent_200": summarize(thumb_200_ms),
        "thumb_100_concurrent_if_none_match": {
            **summarize(thumb_304_ms),
            "statuses": sorted(list(thumb_304_statuses)),
            "returned_304": thumb_304_statuses == {304},
        },
        "range_206_1mb_30x": summarize(range_ms),
        "full_50mb_download_mb_s": round(dl_mb_s, 2),
    }

    out_path = ARTIFACTS_DIR / "bench_results.json"
    out_path.write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf-8")
    print("\n=== BENCHMARK CONCLUIDO ===")
    print(json.dumps(results, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
