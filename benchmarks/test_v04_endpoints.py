#!/usr/bin/env python3
"""
Smoke test end-to-end para a Migration 0003 e todos os novos endpoints v0.4:
- System Storage (statvfs + breakdown por módulo) & Home Overview (Fixados/Recentes)
- Drive: copy, activity timeline, media_only gallery, sort_by, preview_size_bytes, created_by_device_name
- Search PT-BR com thumbhash/preview_meta (para @ menções em Anotações)
- Notes PATCH/DELETE + Links DELETE
- Entertainment: Books, Estante (decorations), Assistir (detail, remaining_minutes, advance, upcoming, recommendations, dismiss)
- Sync push com shelf_decoration + dismissed_recommendation + current_volume/current_page
"""
import io
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

BASE_URL = os.environ.get("BENCH_BASE_URL", "http://caddy:8080")


def req(method, path, body=None, token=None, headers=None, expect=(200,)):
    hdrs = dict(headers or {})
    if token:
        hdrs["Authorization"] = f"Bearer {token}"
    data = None
    if body is not None:
        if isinstance(body, (dict, list)):
            data = json.dumps(body).encode("utf-8")
            hdrs.setdefault("Content-Type", "application/json")
        else:
            data = body
    r = urllib.request.Request(f"{BASE_URL}{path}", data=data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(r, timeout=20) as resp:
            raw = resp.read()
            code = resp.status
            if code not in expect:
                raise AssertionError(f"{method} {path} -> HTTP {code} (esperado {expect}): {raw[:300]}")
            if not raw:
                return code, None
            ct = resp.headers.get("Content-Type", "")
            return code, json.loads(raw.decode("utf-8")) if "json" in ct else raw
    except urllib.error.HTTPError as e:
        raw = e.read()
        if e.code in expect:
            return e.code, raw
        raise AssertionError(f"{method} {path} -> HTTP {e.code} (esperado {expect}): {raw[:400]}")


def tus_upload(token, filename, content_bytes, parent_id=None, filetype="image/jpeg"):
    import base64
    meta = {
        "filename": filename,
        "filetype": filetype,
    }
    if parent_id:
        meta["parent_id"] = parent_id
    meta_hdr = ",".join(
        f"{k} {base64.b64encode(v.encode('utf-8')).decode('ascii')}" for k, v in meta.items()
    )
    r = urllib.request.Request(
        f"{BASE_URL}/uploads/",
        data=b"",
        method="POST",
        headers={
            "Authorization": f"Bearer {token}",
            "Tus-Resumable": "1.0.0",
            "Upload-Length": str(len(content_bytes)),
            "Upload-Metadata": meta_hdr,
        },
    )
    with urllib.request.urlopen(r, timeout=20) as resp:
        assert resp.status == 201, f"tus create failed: {resp.status}"
        loc = resp.headers["Location"]
        if loc.startswith("http"):
            parsed = urllib.parse.urlparse(loc)
            patch_url = f"{BASE_URL}{parsed.path}"
        else:
            patch_url = f"{BASE_URL}{loc}"

    r2 = urllib.request.Request(
        patch_url,
        data=content_bytes,
        method="PATCH",
        headers={
            "Authorization": f"Bearer {token}",
            "Tus-Resumable": "1.0.0",
            "Upload-Offset": "0",
            "Content-Type": "application/offset+octet-stream",
        },
    )
    with urllib.request.urlopen(r2, timeout=20) as resp2:
        assert resp2.status == 204, f"tus patch failed: {resp2.status}"


def make_test_png():
    import struct
    import zlib

    w, h = 2400, 1600
    row = b"\x00" + (b"\x46\x5a\xb4" * w)
    raw = row * h
    comp = zlib.compress(raw, level=1)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", comp) + chunk(b"IEND", b"")


def main():
    # 0. Aguarda /health
    for _ in range(30):
        try:
            code, h = req("GET", "/api/v1/health")
            if code == 200 and h.get("status") == "ok":
                break
        except Exception:
            pass
        time.sleep(0.5)
    else:
        raise RuntimeError("API não ficou saudável")

    # 1. Setup & Login
    req(
        "POST",
        "/api/v1/auth/setup",
        {
            "username": "breno",
            "password": "StrongTestPassword#2026",
            "device_name": "Notebook Principal",
            "platform": "windows",
            "app_version": "0.2.0",
        },
        expect=(200, 409),
    )
    _, auth = req(
        "POST",
        "/api/v1/auth/login",
        {
            "username": "breno",
            "password": "StrongTestPassword#2026",
            "device_name": "Celular S23",
            "platform": "android",
            "app_version": "0.2.0",
        },
    )
    token = auth["access_token"]
    print("[OK] Auth login com dispositivo 'Celular S23'")

    # 2. Drive: cria pasta, sobe imagem 2400x1600, checa preview_size_bytes, activity, copy, gallery
    _, folder = req(
        "POST",
        "/api/v1/nodes/folders",
        {"name": "Viagens", "folder_style": {"color": "teal"}},
        token=token,
    )
    folder_id = folder["id"]
    assert folder["created_by_device_name"] == "Celular S23", folder

    # Fixa a pasta para testar /home/overview
    req("PATCH", f"/api/v1/nodes/{folder_id}", {"is_pinned": True, "pinned_order": 1}, token=token)

    png_bytes = make_test_png()
    tus_upload(token, "Night Run painel.png", png_bytes, parent_id=folder_id, filetype="image/png")

    # Aguarda worker processar
    photo = None
    for _ in range(40):
        _, page = req("GET", f"/api/v1/nodes?parent_id={folder_id}&media_only=true&sort_by=taken_at", token=token)
        if page["items"] and page["items"][0]["processing_state"] == "ready":
            photo = page["items"][0]
            break
        time.sleep(0.2)
    assert photo is not None, "Foto não ficou ready no worker"
    assert photo["has_preview"] is True
    assert photo["has_higher_quality"] is True
    assert (photo.get("preview_size_bytes") or 0) > 0, f"preview_size_bytes ausente: {photo}"
    assert (photo.get("thumb_size_bytes") or 0) > 0, f"thumb_size_bytes ausente: {photo}"
    assert photo["created_by_device_name"] == "Celular S23", photo
    print(
        f"[OK] Foto processada: original={photo['size_bytes']}B, preview={photo['preview_size_bytes']}B, thumb={photo['thumb_size_bytes']}B"
    )

    # Activity timeline
    _, acts = req("GET", f"/api/v1/nodes/{photo['id']}/activity", token=token)
    assert len(acts) >= 1 and acts[0]["action"] == "uploaded" and acts[0]["device_name"] == "Celular S23", acts
    print(f"[OK] Activity timeline ({len(acts)} eventos): {acts[0]['action']} por {acts[0]['device_name']}")

    # Copy node (instantâneo reaproveitando blake3_hash)
    _, copied = req(
        "POST",
        f"/api/v1/nodes/{photo['id']}/copy",
        {"target_parent_id": folder_id},
        token=token,
    )
    assert copied["id"] != photo["id"]
    assert copied["name"] == "Night Run painel (cópia).png", copied["name"]
    assert copied["blake3_hash"] == photo["blake3_hash"]
    assert copied["preview_size_bytes"] == photo["preview_size_bytes"]
    print(f"[OK] Copy instantâneo: {copied['name']} (reaproveitou BLAKE3 + preview)")

    # 3. Notes PATCH/DELETE + Links + Search @ menções com preview_meta
    _, note = req("POST", "/api/v1/notes", {"title": "Ideias do app", "icon": "📝"}, token=token)
    _, note_patched = req(
        "PATCH",
        f"/api/v1/notes/{note['id']}",
        {"title": "Ideias do app v2", "is_pinned": True, "icon": "🚀"},
        token=token,
    )
    assert note_patched["title"] == "Ideias do app v2" and note_patched["icon"] == "🚀"

    _, link = req(
        "POST",
        "/api/v1/links",
        {
            "source_type": "note",
            "source_id": note["id"],
            "target_type": "node",
            "target_id": photo["id"],
            "relation_type": "mention",
        },
        token=token,
    )
    req("DELETE", f"/api/v1/links/{link['id']}", token=token)

    _, search_res = req("GET", "/api/v1/search?q=night&types=node,note", token=token)
    assert len(search_res["results"]) >= 1
    hit = search_res["results"][0]
    assert hit["thumbhash"] is not None and hit["preview_meta"].get("blake3_hash") == photo["blake3_hash"], hit
    print(f"[OK] Search @ menções retornou thumbhash + preview_meta: {hit['title']}")

    # 4. Entretenimento: Livro (Estante) + Anime (Assistir) + Advance + Detail + Upcoming + Decorations + Dismiss
    _, book = req(
        "POST",
        "/api/v1/entertainment",
        {
            "kind": "book",
            "provider": "manual",
            "title": "Drácula",
            "authors": ["Bram Stoker"],
            "release_year": 1897,
            "total_pages": 432,
            "current_page": 212,
            "user_status": "watching",
            "spine_style": {"color": "#6E1818"},
        },
        token=token,
    )
    assert book["total_pages"] == 432 and book["current_page"] == 212 and book["authors"] == ["Bram Stoker"]

    _, book_adv = req("POST", f"/api/v1/entertainment/{book['id']}/advance", {"delta_pages": 8}, token=token)
    assert book_adv["entry"]["current_page"] == 220

    _, anime = req(
        "POST",
        "/api/v1/entertainment",
        {
            "kind": "anime",
            "provider": "manual",
            "title": "Correio das Raposas",
            "release_year": 2026,
            "external_rating": 8.4,
            "genres": ["Fantasia", "Cotidiano"],
            "studio": "Estúdio Hinoki",
            "total_seasons": 1,
            "total_episodes": 12,
            "episode_runtime_min": 24,
            "user_status": "watching",
            "notify_releases": True,
        },
        token=token,
    )
    req("PATCH", f"/api/v1/entertainment/{anime['id']}", {"current_progress": 10, "is_pinned": True}, token=token)
    _, detail = req("GET", f"/api/v1/entertainment/{anime['id']}", token=token)
    assert detail["remaining_episodes"] == 2 and detail["remaining_minutes"] == 48, detail
    print(f"[OK] Entretenimento detail: faltam {detail['remaining_episodes']} eps · {detail['remaining_minutes']} min")

    _, shelf_list = req("GET", "/api/v1/entertainment?group=shelf", token=token)
    _, watch_list = req("GET", "/api/v1/entertainment?group=watch", token=token)
    assert any(x["id"] == book["id"] for x in shelf_list)
    assert any(x["id"] == anime["id"] for x in watch_list)

    # Shelf decoration
    _, deco = req(
        "POST",
        "/api/v1/entertainment/shelf/decorations",
        {"shelf_group": "reading", "decoration_key": "cat", "position_index": 2},
        token=token,
    )
    _, decos = req("GET", "/api/v1/entertainment/shelf/decorations", token=token)
    assert len(decos) == 1 and decos[0]["decoration_key"] == "cat"
    req("DELETE", f"/api/v1/entertainment/shelf/decorations/{deco['id']}", token=token)

    # Upcoming & Recommendations & Dismiss
    _, upcoming = req("GET", "/api/v1/entertainment/upcoming", token=token)
    assert isinstance(upcoming, list)
    _, recs = req("GET", "/api/v1/entertainment/recommendations", token=token)
    assert isinstance(recs, list)
    _, dismissed = req(
        "POST",
        "/api/v1/entertainment/recommendations/dismiss",
        {"provider": "mal", "kind": "anime", "external_id": "999999"},
        token=token,
    )
    assert dismissed["dismissed"] is True

    # 5. Home Opened + Home Overview + System Storage
    req("POST", "/api/v1/home/opened", {"entity_type": "node", "entity_id": photo["id"]}, token=token)
    req("POST", "/api/v1/home/opened", {"entity_type": "note", "entity_id": note["id"]}, token=token)
    req("POST", "/api/v1/home/opened", {"entity_type": "media_entry", "entity_id": book["id"]}, token=token)

    _, home = req("GET", "/api/v1/home/overview", token=token)
    assert len(home["pinned"]) >= 3, f"pinned esperado >=3: {home['pinned']}"
    assert len(home["recent"]) >= 3, f"recent esperado >=3: {home['recent']}"
    assert len(home["recent_files"]) >= 2
    print(f"[OK] Home overview: {len(home['pinned'])} fixados, {len(home['recent'])} recentes, {len(home['recent_files'])} arquivos recentes")

    _, storage = req("GET", "/api/v1/system/storage", token=token)
    assert storage["server_name"] == "Notebook de casa"
    assert storage["disk_total_bytes"] > 0, storage
    assert storage["files"]["file_count"] >= 2
    assert storage["notes"]["note_count"] >= 1
    assert storage["entertainment"]["total_titles"] >= 2
    assert storage["entertainment"]["by_kind"]["book"] >= 1
    assert storage["entertainment"]["by_kind"]["anime"] >= 1
    print(
        f"[OK] System storage: disco={storage['disk_total_bytes'] // (1024**3)}GB total, "
        f"arquivos={storage['files']['file_count']}, notas={storage['notes']['note_count']}, "
        f"entretenimento={storage['entertainment']['total_titles']} títulos"
    )

    # 6. Sync push com novas entidades (shelf_decoration, dismissed_recommendation, media_entry vol+pág)
    now_iso = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    _, sync_res = req(
        "POST",
        "/api/v1/sync/push",
        {
            "ops": [
                {
                    "op_id": str(uuid.uuid4()),
                    "entity_type": "shelf_decoration",
                    "entity_id": str(uuid.uuid4()),
                    "action": "upsert",
                    "schema_version": 1,
                    "client_timestamp": now_iso,
                    "payload": {"shelf_group": "reading", "decoration_key": "clock", "position_index": 3},
                },
                {
                    "op_id": str(uuid.uuid4()),
                    "entity_type": "dismissed_recommendation",
                    "entity_id": str(uuid.uuid4()),
                    "action": "upsert",
                    "schema_version": 1,
                    "client_timestamp": now_iso,
                    "payload": {"provider": "tmdb", "kind": "series", "external_id": "12345"},
                },
                {
                    "op_id": str(uuid.uuid4()),
                    "entity_type": "media_entry",
                    "entity_id": book["id"],
                    "action": "upsert",
                    "schema_version": 1,
                    "client_timestamp": now_iso,
                    "payload": {"current_volume": 3, "current_page": 250, "notify_releases": True},
                },
            ]
        },
        token=token,
    )
    assert all(r["status"] == "applied" for r in sync_res["results"]), sync_res
    print("[OK] Sync push aplicou shelf_decoration, dismissed_recommendation e media_entry (vol+pág)")

    # 7. Volumes + Manual Spine Upload + Infinite Shelf Pointer Pagination (v0.5)
    _, vol1 = req(
        "POST",
        f"/api/v1/entertainment/{book['id']}/volumes",
        {"volume_number": 1, "title": "Edição Colecionador Vol. 1", "total_pages": 432, "is_owned": True, "is_read": True},
        token=token,
    )
    assert vol1["volume_number"] == 1 and vol1["is_owned"] is True
    _, vols = req("GET", f"/api/v1/entertainment/{book['id']}/volumes", token=token)
    assert len(vols) >= 1

    # Upload manual da lombada (Camada 3) -> converte para WebP + serve em /catalog/spines/{id}
    _, spine_up = req(
        "PUT",
        f"/api/v1/entertainment/{book['id']}/spine",
        body=png_bytes,
        token=token,
        headers={"Content-Type": "image/png"},
    )
    assert spine_up["spine_source"] == "manual" and spine_up["spine_thumbhash"]
    code_sp, raw_sp = req("GET", f"/api/v1/catalog/spines/{book['id']}", token=token)
    assert code_sp == 200 and len(raw_sp) > 50
    print(f"[OK] Lombada manual WebP salva ({len(raw_sp)}B) + media_volumes ({len(vols)} vol)")

    # Popula 11 livros extras na Estante para testar paginação bidirecional por ponteiros
    statuses = ["watching", "watching", "plan_to_watch", "plan_to_watch", "completed", "completed"]
    for idx in range(11):
        req(
            "POST",
            "/api/v1/entertainment",
            {
                "kind": "book" if idx % 2 == 0 else "manga",
                "provider": "manual",
                "title": f"Livro Estante #{idx + 1:02d}",
                "total_pages": 200 + idx * 30,
                "user_status": statuses[idx % len(statuses)],
                "spine_style": {"color": "#2E4057"},
            },
            token=token,
        )

    # 7a. Manifesto de ponteiros (per_shelf=4 -> >= 3 prateleiras)
    _, ptrs = req("GET", "/api/v1/entertainment/shelf/pointers?group=shelf&per_shelf=4", token=token)
    assert ptrs["total_items"] >= 12 and ptrs["total_shelves"] >= 3, ptrs
    assert len(ptrs["pointers"]) == ptrs["total_items"]
    print(f"[OK] Shelf pointers: {ptrs['total_items']} obras em {ptrs['total_shelves']} prateleiras")

    # 7b. Janela por intervalo de prateleiras (prateleira 1 até prateleira 2)
    _, w_shelves = req(
        "GET",
        "/api/v1/entertainment/shelf/window?group=shelf&shelf_start=1&shelf_end=2&per_shelf=4",
        token=token,
    )
    assert len(w_shelves["items"]) == 8 and w_shelves["paging"]["has_prev"] is True, w_shelves["paging"]

    # 7c. Janela explícita de ponteiro inicial até ponteiro final (start_id..end_id)
    p_start = ptrs["pointers"][2]["id"]
    p_end = ptrs["pointers"][7]["id"]
    _, w_range = req(
        "GET",
        f"/api/v1/entertainment/shelf/window?group=shelf&start_id={p_start}&end_id={p_end}",
        token=token,
    )
    assert len(w_range["items"]) == 6 and w_range["items"][0]["id"] == p_start and w_range["items"][-1]["id"] == p_end

    # 7d. Scroll infinito bidirecional (after -> before volta para mesma página)
    _, page1 = req("GET", "/api/v1/entertainment/shelf/window?group=shelf&limit=4", token=token)
    _, page2 = req(
        "GET",
        f"/api/v1/entertainment/shelf/window?group=shelf&after={page1['paging']['end_cursor']}&limit=4",
        token=token,
    )
    assert len(page2["items"]) == 4 and page2["items"][0]["id"] != page1["items"][0]["id"]
    _, back1 = req(
        "GET",
        f"/api/v1/entertainment/shelf/window?group=shelf&before={page2['paging']['start_cursor']}&limit=4",
        token=token,
    )
    assert [x["id"] for x in back1["items"]] == [x["id"] for x in page1["items"]]

    # 7e. Salto direto no mini-mapa (around_id)
    target_mid = ptrs["pointers"][6]["id"]
    _, w_around = req(
        "GET",
        f"/api/v1/entertainment/shelf/window?group=shelf&around_id={target_mid}&limit=6",
        token=token,
    )
    assert any(x["id"] == target_mid for x in w_around["items"])
    print("[OK] Paginação Estante Infinita validada em todos os 5 modos (pointers, shelf_start..end, start_id..end_id, after/before, around_id)")

    # 7f. Sync push media_volume
    _, sync_vol = req(
        "POST",
        "/api/v1/sync/push",
        {
            "ops": [
                {
                    "op_id": str(uuid.uuid4()),
                    "entity_type": "media_volume",
                    "entity_id": str(uuid.uuid4()),
                    "action": "upsert",
                    "schema_version": 1,
                    "client_timestamp": now_iso,
                    "payload": {
                        "entry_id": book["id"],
                        "volume_number": 2,
                        "total_pages": 380,
                        "is_owned": True,
                        "is_read": False,
                    },
                }
            ]
        },
        token=token,
    )
    assert sync_vol["results"][0]["status"] == "applied"
    print("[OK] Sync push media_volume aplicado")

    # Delete note & delete anime
    req("DELETE", f"/api/v1/notes/{note['id']}", token=token)
    req("DELETE", f"/api/v1/entertainment/{anime['id']}", token=token)
    print("\n=== TODOS OS TESTES END-TO-END v0.4 + v0.5 PASSARAM COM SUCESSO! ===")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERRO NO SMOKE TEST: {exc}", file=sys.stderr)
        sys.exit(1)
