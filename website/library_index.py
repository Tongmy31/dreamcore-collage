"""
素材库索引（SQLite）——可以同时读多个文件夹。

四种素材：
    scene   场景 / 背景（可以有子文件夹，例如 dataset_environments/images/indoor/library/）
    object  抠好的透明 PNG（例如 dataset_objects/cutouts/、Desktop/objects/）
    raw     还没抠的物体原图（例如 dataset_objects/、Desktop/objects_raw/）
    photo   自动拼贴的参考照片（例如 Desktop/photos/）

每张图存：类别、分组（indoor / outdoor / landscape …）、描述、标签、主色、CLIP 向量、缩略图。
类别和描述优先从文件夹里的 CSV 读（environments.csv / objects.csv / manifest.csv …），
没有 CSV 时用文件夹名或文件名猜。只有新增或修改过的图会重新计算（增量）。
"""
from __future__ import annotations

import csv
import hashlib
import json
import os
import re
import sqlite3
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

import collage_engine as ce

KINDS = ["scene", "object", "raw", "photo"]
HOME = Path.home()
DEFAULT_SOURCES = {
    "scene":  [str(HOME / "Desktop/dataset_environments/images"), str(HOME / "Desktop/scenes")],
    "object": [str(HOME / "Desktop/dataset_objects/cutouts"), str(HOME / "Desktop/objects")],
    "raw":    [str(HOME / "Desktop/dataset_objects"), str(HOME / "Desktop/objects_raw")],
    "photo":  [str(HOME / "Desktop/photos")],
}
RECURSIVE = {"scene": True, "object": False, "raw": False, "photo": False}
DATA_DIR = Path(__file__).parent / "index_data"
DB_NAME = "index_v2.sqlite"

SCHEMA = """
CREATE TABLE IF NOT EXISTS images (
    path        TEXT PRIMARY KEY,
    source      TEXT,       -- the configured folder this image came from
    kind        TEXT,       -- scene / object / raw / photo
    name        TEXT,       -- file name without extension
    category    TEXT,       -- library / meadow / mug ...
    grp         TEXT,       -- indoor / outdoor / landscape / ...
    description TEXT,
    tags        TEXT,
    color       TEXT,
    hex         TEXT,
    lab         TEXT,
    palette     TEXT,
    width       INTEGER,
    height      INTEGER,
    mtime       REAL,
    thumb       TEXT,
    embedding   BLOB,
    credit      TEXT        -- source / licence / author / link
);
CREATE INDEX IF NOT EXISTS idx_kind ON images(kind, source);
"""


def _connect() -> sqlite3.Connection:
    DATA_DIR.mkdir(exist_ok=True)
    con = sqlite3.connect(DATA_DIR / DB_NAME)
    con.row_factory = sqlite3.Row
    con.executescript(SCHEMA)
    return con


def norm(p) -> str:
    return str(Path(os.path.expanduser(str(p))).resolve())


def iter_images(folder, recursive: bool):
    """Images in a folder. Folders starting with '_' or '.' (e.g. _rejected, _removed_people)
    are skipped; when scanning raw object folders, the 'cutouts' subfolder is never included."""
    folder = Path(folder)
    if not folder.is_dir():
        return []
    if not recursive:
        return ce.list_images(folder)
    out = []
    for dirpath, dirnames, filenames in os.walk(folder):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith(("_", ".")))
        for f in sorted(filenames):
            if Path(f).suffix.lower() in ce.IMG_EXT and not f.startswith("."):
                out.append(Path(dirpath) / f)
    return out


def parse_category(stem: str, kind: str) -> str:
    """library_02 -> library · brown_book_01 -> book · tent__openverse_x -> tent"""
    s = stem.split("__")[0]
    s = re.sub(r"(_\d+)+$", "", s)
    parts = s.split("_")
    if kind in ("object", "raw") and len(parts) > 1 and parts[0] in ce.NAMED_COLORS:
        parts = parts[1:]
    cat = "_".join(parts).strip().lower()
    return cat if re.fullmatch(r"[a-z0-9_\-]+", cat or "") else "uncategorised"


def _read_meta(folders) -> dict:
    """Read every CSV in / around the folders. Key = file name and file stem."""
    csvs = set()
    for f in folders:
        f = Path(f)
        if not f.exists():
            continue
        for base in (f, f.parent):
            csvs.update(base.glob("*.csv"))
        csvs.update(f.rglob("*.csv"))
    meta = {}
    for c in sorted(csvs):
        if "rejected" in c.name:
            continue
        try:
            with open(c, encoding="utf-8") as fh:
                rd = csv.DictReader(fh)
                if not rd.fieldnames or not ({"filename", "file"} & set(rd.fieldnames)):
                    continue
                for r in rd:
                    fn = r.get("filename") or r.get("file") or ""
                    if not fn:
                        continue
                    info = {
                        "category": r.get("category") or r.get("name") or r.get("label") or "",
                        "grp": r.get("setting") or r.get("group") or r.get("landscape") or "",
                        "description": r.get("description") or "",
                        "tags": r.get("tags") or "",
                        "credit": " | ".join(x for x in [r.get("provider") or r.get("source"),
                                                          r.get("license"), r.get("author"),
                                                          r.get("page_url") or r.get("url")] if x),
                    }
                    meta.setdefault(fn, info)
                    meta.setdefault(Path(fn).stem, info)
        except Exception as e:
            print("CSV skipped", c, e)
    return meta


def _thumb(path: Path, mtime: float) -> str:
    tdir = DATA_DIR / "thumbs"
    tdir.mkdir(parents=True, exist_ok=True)
    out = tdir / (hashlib.md5(f"{path}{mtime}".encode()).hexdigest() + ".png")
    if not out.exists():
        im = ImageOps.exif_transpose(Image.open(path)).convert("RGBA")
        im.thumbnail((320, 320))
        im.save(out)
    return str(out)


def scan(sources: dict, clip=None, progress=None) -> dict:
    """sources = {"scene": [folders], "object": [...], "raw": [...], "photo": [...]}"""
    con = _connect()
    all_folders = [f for k in KINDS for f in sources.get(k, [])]
    meta = _read_meta(all_folders)
    known = {r["path"]: r for r in con.execute(
        "SELECT path, mtime, embedding IS NOT NULL AS has_emb FROM images")}

    todo, seen = [], set()
    for kind in KINDS:
        for folder in sources.get(kind, []):
            src = norm(folder)
            for p in iter_images(src, RECURSIVE[kind]):
                key = str(p)
                if key in seen:
                    continue
                seen.add(key)
                mt = p.stat().st_mtime
                old = known.get(key)
                need_emb = clip is not None and kind != "raw" and (old is None or not old["has_emb"])
                if old is None or abs(old["mtime"] - mt) > 1e-6 or need_emb:
                    todo.append((kind, src, p, mt))

    # forget images that are gone from the configured folders
    configured = [norm(f) for f in all_folders]
    removed = [p for p in known if p not in seen and
               (not Path(p).exists() or any(p.startswith(c + os.sep) for c in configured))]
    con.executemany("DELETE FROM images WHERE path=?", [(p,) for p in removed])

    updated = errors = 0
    batch = []
    for i, (kind, src, p, mt) in enumerate(todo):
        if progress:
            progress(i, len(todo), p.name)
        try:
            im = ImageOps.exif_transpose(Image.open(p))
            pal = ce.dominant_colors(im, k=5, drop_white=(kind in ("object", "raw")))
            main = pal[0][0]
            m = meta.get(p.name) or meta.get(p.stem) or {}
            rel = p.relative_to(src)
            cat = m.get("category") or (rel.parts[-2] if len(rel.parts) >= 2 else "") \
                or parse_category(p.stem, kind)
            grp = m.get("grp") or (rel.parts[-3] if len(rel.parts) >= 3 else "")
            batch.append(dict(
                path=str(p), source=src, kind=kind, name=p.stem, category=cat.strip().lower(),
                grp=grp.strip().lower(), description=m.get("description", ""), tags=m.get("tags", ""),
                color=ce.color_name(main), hex=ce.lab_to_hex(main),
                lab=json.dumps([round(float(v), 3) for v in main]),
                palette=json.dumps([[ce.lab_to_hex(l), round(w, 4)] for l, w in pal]),
                width=im.width, height=im.height, mtime=mt, thumb=_thumb(p, mt),
                embedding=None, credit=m.get("credit", "")))
        except Exception as e:
            errors += 1
            print("skipped", p, e)
        if len(batch) >= 16 or (i == len(todo) - 1 and batch):
            if clip is not None:
                emb_rows = [r for r in batch if r["kind"] != "raw"]
                if emb_rows:
                    vecs = clip.embed_images([r["path"] for r in emb_rows], on_white=True)
                    for r, v in zip(emb_rows, vecs):
                        r["embedding"] = v.astype(np.float32).tobytes()
            con.executemany(
                "INSERT OR REPLACE INTO images VALUES (:path,:source,:kind,:name,:category,:grp,"
                ":description,:tags,:color,:hex,:lab,:palette,:width,:height,:mtime,:thumb,"
                ":embedding,:credit)", batch)
            con.commit()
            updated += len(batch)
            batch = []
    con.commit()
    con.close()
    if progress:
        progress(len(todo), len(todo), "done")
    return {"updated": updated, "removed": len(removed), "errors": errors,
            "total": len(seen), "time": time.strftime("%H:%M:%S")}


def rows(sources: dict, kind: str) -> list[dict]:
    folders = [norm(f) for f in sources.get(kind, [])]
    if not folders:
        return []
    con = _connect()
    q = f"SELECT * FROM images WHERE kind=? AND source IN ({','.join('?' * len(folders))}) ORDER BY category, name"
    out = [dict(r) for r in con.execute(q, [kind, *folders])]
    con.close()
    for r in out:
        r["lab"] = json.loads(r["lab"]) if r["lab"] else None
        r["palette"] = json.loads(r["palette"]) if r["palette"] else []
        r["embedding"] = np.frombuffer(r["embedding"], np.float32) if r["embedding"] else None
    return out


def stats(sources: dict) -> dict:
    con = _connect()
    out = {}
    for kind in KINDS:
        folders = [norm(f) for f in sources.get(kind, [])]
        if not folders:
            out[kind] = 0
            continue
        q = f"SELECT COUNT(*) FROM images WHERE kind=? AND source IN ({','.join('?' * len(folders))})"
        out[kind] = con.execute(q, [kind, *folders]).fetchone()[0]
    con.close()
    return out


def search(items: list[dict], text: str = "", categories=None, colors=None, groups=None,
           clip=None, top_k: int | None = None, semantic_margin: float = 0.035,
           max_semantic: int = 120) -> list[dict]:
    """Keyword match on file name / category / description / tags; with CLIP vectors the
    results are also ranked by text-image similarity (e.g. 'a white bird')."""
    res = items
    if categories:
        res = [r for r in res if r["category"] in categories]
    if groups:
        res = [r for r in res if r["grp"] in groups]
    if colors:
        res = [r for r in res if r["color"] in colors]
    text = (text or "").strip()
    if not text:
        return res[:top_k] if top_k else res
    words = text.lower().split()
    hay = lambda r: " ".join([r["name"], r["category"], r["grp"] or "", r["description"] or "",
                              r["tags"] or ""]).lower()
    kw = [r for r in res if all(w in hay(r) for w in words)]
    with_emb = [r for r in res if r["embedding"] is not None]
    if clip is None or not with_emb:
        return kw[:top_k] if top_k else kw
    t = clip.embed_texts([f"a photo of {text}"])[0]
    sims = np.stack([r["embedding"] for r in with_emb]) @ t
    for r, s in zip(with_emb, sims):
        r["score"] = float(s)
    # keep keyword matches + images whose CLIP score is close to the best one
    best = float(sims.max())
    sem = [r for r in with_emb if r["score"] >= best - semantic_margin]
    sem = sorted(sem, key=lambda r: -r["score"])[:max_semantic]
    kw_paths = {r["path"] for r in kw}
    out = kw + [r for r in sem if r["path"] not in kw_paths]
    return out[:top_k] if top_k else out


def cutout_dir_for(raw_folder) -> Path:
    """Where cut-outs of a raw folder go: Desktop/objects_raw -> Desktop/objects,
    anything else -> <folder>/cutouts"""
    raw_folder = Path(norm(raw_folder))
    return raw_folder.parent / "objects" if raw_folder.name == "objects_raw" else raw_folder / "cutouts"
