"""
抓取场景图和物体图（独立运行，不在网页里）。

来源（都是官方 API，图片带授权信息）：
  openverse  不用 key，CC 授权图片（包括 Flickr、Wikimedia 等）
  pexels     需要免费 key：https://www.pexels.com/api/
  pixabay    需要免费 key：https://pixabay.com/api/docs/

key 的设置方式（二选一）：
  1. 环境变量  export PEXELS_API_KEY=...   export PIXABAY_API_KEY=...
  2. 在本文件旁边建 api_keys.json：{"pexels": "...", "pixabay": "..."}

保存位置（和网站 / notebook 的文件夹结构一致）：
  <root>/scenes/        场景图，文件名  library__openverse_xxxx.jpg
  <root>/objects_raw/   物体原图（之后在网站「抠图」页抠成透明 PNG）
  每个文件夹里有 manifest.csv，记录来源、作者、授权、原始链接、搜索词。

用法（在 Jupyter 终端里，或 notebook 里加 ! 运行）：
  python scraper.py --root /Users/tong/Desktop --per-category 20
  python scraper.py --root /Users/tong/Desktop --only scenes --categories library subway
  python scraper.py --root /Users/tong/Desktop --sources openverse pexels --per-category 40
  python scraper.py --list            # 只看会抓哪些类别

在 notebook 里也可以直接调用：
  from scraper import scrape
  scrape("/Users/tong/Desktop", per_category=20, only="objects", categories=["tent", "dove"])

同一张图不会重复下载：已下载的原始链接会跳过，内容几乎一样的图片也会跳过（感知哈希）。
中途停了重新运行即可，会接着抓。
"""
from __future__ import annotations

import argparse
import csv
import io
import json
import os
import re
import sys
import time
from pathlib import Path

import requests
from PIL import Image, ImageOps

# ---------------------------------------------------------------- 抓什么
# 左边是类别名（会成为文件名前缀，网站按它分类），右边是搜索词。
# 一个类别可以给多个搜索词，抓取数量会平均分给它们。
SCENES = {
    "library":    ["library interior bookshelves", "old bookstore interior"],
    "classroom":  ["empty classroom desks", "old classroom blackboard"],
    "subway":     ["empty subway train interior", "subway station platform"],
    "museum":     ["empty museum gallery room", "art gallery interior"],
    "corridor":   ["long empty corridor", "hallway interior perspective"],
    "bedroom":    ["vintage bedroom interior", "empty bedroom window"],
    "office":     ["empty office interior", "minimalist office desk"],
    "livingroom": ["living room wooden floor window", "retro living room interior"],
    "cafe":       ["empty cafe interior", "bookstore cafe interior"],
    "pool":       ["empty indoor swimming pool", "poolrooms tiles"],
    "playground": ["empty playground", "indoor playground"],
    "field":      ["green grass field horizon", "meadow landscape"],
}

# 物体：搜索词里加 isolated / white background，抠图效果会好很多
OBJECTS = {
    "grass":          ["patch of grass isolated", "grass turf isolated white background"],
    "cloud":          ["white cloud isolated", "cloud on blue sky"],
    "carousel_horse": ["carousel horse isolated", "carousel horse"],
    "tent":           ["camping tent isolated white background", "dome tent"],
    "bicycle":        ["bicycle isolated white background", "vintage bicycle"],
    "dove":           ["white dove flying isolated", "white pigeon"],
    "cat":            ["cat sitting isolated white background", "orange cat"],
    "car":            ["car isolated white background", "vintage car"],
    "tv":             ["old television isolated", "crt tv"],
    "telephone":      ["vintage rotary telephone isolated", "rotary phone"],
    "gramophone":     ["gramophone isolated", "gramophone"],
    "rocking_horse":  ["wooden rocking horse isolated", "rocking horse"],
    "chair":          ["antique wooden chair isolated", "vintage chair white background"],
    "armchair":       ["vintage armchair isolated", "armchair white background"],
    "lamp":           ["table lamp isolated", "vintage lamp white background"],
    "clock":          ["vintage clock isolated", "wall clock white background"],
    "suitcase":       ["vintage suitcase isolated", "old suitcase"],
    "umbrella":       ["umbrella isolated white background", "red umbrella"],
    "ladder":         ["wooden ladder isolated", "ladder white background"],
    "door":           ["old door isolated", "wooden door white background"],
    "statue":         ["classical statue isolated", "marble bust white background"],
    "balloon":        ["balloon isolated white background", "red balloon"],
    "fish":           ["goldfish isolated white background", "fish isolated"],
}

MIN_SIZE = {"scenes": 900, "objects": 400}   # 短边小于这个的图不要
MAX_SIDE = 2400                               # 太大的图缩小保存，省空间
HEADERS = {"User-Agent": "local-collage-scraper/1.0 (personal art project)"}
FIELDS = ["file", "category", "kind", "source", "license", "author", "url",
          "image_url", "query", "width", "height", "hash"]


# ---------------------------------------------------------------- key
def load_keys() -> dict:
    keys = {"pexels": os.environ.get("PEXELS_API_KEY"),
            "pixabay": os.environ.get("PIXABAY_API_KEY")}
    f = Path(__file__).with_name("api_keys.json")
    if f.exists():
        for k, v in json.loads(f.read_text()).items():
            keys[k] = keys.get(k) or v
    return keys


# ---------------------------------------------------------------- 网络
def get_json(url, params=None, headers=None, tries=4):
    for t in range(tries):
        try:
            r = requests.get(url, params=params, headers={**HEADERS, **(headers or {})},
                             timeout=30)
            if r.status_code == 429:                       # 请求太快，等一下
                wait = int(r.headers.get("Retry-After", 10 * (t + 1)))
                print(f"  请求太频繁，等 {wait} 秒…")
                time.sleep(wait)
                continue
            r.raise_for_status()
            return r.json()
        except requests.RequestException as e:
            if t == tries - 1:
                print("  请求失败：", e)
                return None
            time.sleep(3 * (t + 1))
    return None


def download(url) -> bytes | None:
    try:
        r = requests.get(url, headers=HEADERS, timeout=60)
        r.raise_for_status()
        return r.content
    except requests.RequestException as e:
        print("  下载失败：", url[:80], e)
        return None


# ---------------------------------------------------------------- 各来源
# 每个函数返回统一格式的列表：
#   {"id", "image_url", "url"(网页), "author", "license", "width", "height"}

def search_openverse(query, page, kind, keys):
    params = {"q": query, "page": page, "page_size": 20, "mature": "false"}
    if kind == "scenes":
        params["category"] = "photograph"
    data = get_json("https://api.openverse.org/v1/images/", params)
    if not data:
        return []
    out = []
    for r in data.get("results", []):
        lic = f"CC {r.get('license', '').upper()} {r.get('license_version') or ''}".strip()
        if r.get("license") in ("cc0", "pdm"):
            lic = r["license"].upper()
        out.append({"id": r["id"], "image_url": r.get("url"),
                    "url": r.get("foreign_landing_url"), "author": r.get("creator") or "",
                    "license": lic, "width": r.get("width") or 0,
                    "height": r.get("height") or 0, "provider": r.get("source", "")})
    return out


def search_pexels(query, page, kind, keys):
    if not keys.get("pexels"):
        return None
    params = {"query": query, "page": page, "per_page": 40}
    if kind == "scenes":
        params["size"] = "large"
    data = get_json("https://api.pexels.com/v1/search", params,
                    headers={"Authorization": keys["pexels"]})
    if not data:
        return []
    return [{"id": str(p["id"]), "image_url": p["src"].get("large2x") or p["src"]["original"],
             "url": p.get("url"), "author": p.get("photographer", ""),
             "license": "Pexels License", "width": p.get("width", 0),
             "height": p.get("height", 0)} for p in data.get("photos", [])]


def search_pixabay(query, page, kind, keys):
    if not keys.get("pixabay"):
        return None
    params = {"key": keys["pixabay"], "q": query, "page": page, "per_page": 50,
              "image_type": "photo", "safesearch": "true"}
    data = get_json("https://pixabay.com/api/", params)
    if not data:
        return []
    return [{"id": str(h["id"]), "image_url": h.get("largeImageURL"),
             "url": h.get("pageURL"), "author": h.get("user", ""),
             "license": "Pixabay Content License", "width": h.get("imageWidth", 0),
             "height": h.get("imageHeight", 0)} for h in data.get("hits", [])]


SOURCES = {"openverse": search_openverse, "pexels": search_pexels, "pixabay": search_pixabay}


# ---------------------------------------------------------------- 去重
def dhash(im: Image.Image, size: int = 8) -> str:
    """差值哈希：内容几乎一样的图片得到几乎一样的哈希。"""
    g = im.convert("L").resize((size + 1, size), Image.LANCZOS)
    px = list(g.getdata())
    bits = "".join("1" if px[r * (size + 1) + c] > px[r * (size + 1) + c + 1] else "0"
                   for r in range(size) for c in range(size))
    return "%016x" % int(bits, 2)


def hamming(a: str, b: str) -> int:
    return bin(int(a, 16) ^ int(b, 16)).count("1")


class Manifest:
    def __init__(self, folder: Path):
        self.path = folder / "manifest.csv"
        self.rows = []
        if self.path.exists():
            with open(self.path, encoding="utf-8") as f:
                self.rows = list(csv.DictReader(f))
        self.urls = {r["image_url"] for r in self.rows}
        self.hashes = [r["hash"] for r in self.rows if r.get("hash")]

    def is_dup(self, h: str) -> bool:
        return any(hamming(h, x) <= 4 for x in self.hashes)

    def count(self, category):
        return sum(1 for r in self.rows if r["category"] == category)

    def add(self, row: dict):
        new = not self.path.exists()
        with open(self.path, "a", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=FIELDS)
            if new:
                w.writeheader()
            w.writerow({k: row.get(k, "") for k in FIELDS})
        self.rows.append(row)
        self.urls.add(row["image_url"])
        self.hashes.append(row["hash"])


# ---------------------------------------------------------------- 主流程
def safe(s: str) -> str:
    return re.sub(r"[^a-zA-Z0-9_\-]", "", s)[:24]


def scrape(root, per_category: int = 20, only: str | None = None, categories=None,
           sources=("openverse", "pexels", "pixabay"), max_pages: int = 5, delay: float = 1.0):
    root = Path(root).expanduser()
    keys = load_keys()
    active = [s for s in sources if s == "openverse" or keys.get(s)]
    skipped = [s for s in sources if s not in active]
    if skipped:
        print("没有 key，跳过：", ", ".join(skipped))
    print("使用来源：", ", ".join(active))

    jobs = []
    if only in (None, "scenes"):
        jobs += [("scenes", c, q) for c, q in SCENES.items()]
    if only in (None, "objects"):
        jobs += [("objects", c, q) for c, q in OBJECTS.items()]
    if categories:
        jobs = [j for j in jobs if j[1] in categories]

    summary = {}
    for kind, cat, queries in jobs:
        folder = root / ("scenes" if kind == "scenes" else "objects_raw")
        folder.mkdir(parents=True, exist_ok=True)
        man = Manifest(folder)
        have = man.count(cat)
        need = per_category - have
        print(f"\n[{kind}] {cat}：已有 {have}，目标 {per_category}")
        if need <= 0:
            continue
        got = 0
        # 搜索词 × 来源 轮流抓，避免全部来自同一个地方
        combos = [(q, s) for q in queries for s in active]
        page = {c: 1 for c in combos}
        exhausted = set()
        while got < need and len(exhausted) < len(combos):
            for combo in combos:
                if got >= need or combo in exhausted:
                    continue
                q, s = combo
                if page[combo] > max_pages:
                    exhausted.add(combo)
                    continue
                results = SOURCES[s](q, page[combo], kind, keys) or []
                page[combo] += 1
                time.sleep(delay)
                if not results:
                    exhausted.add(combo)
                    continue
                for r in results:
                    if got >= need:
                        break
                    if not r.get("image_url") or r["image_url"] in man.urls:
                        continue
                    if r["width"] and r["height"] and min(r["width"], r["height"]) < MIN_SIZE[kind]:
                        continue
                    data = download(r["image_url"])
                    time.sleep(delay / 2)
                    if not data:
                        continue
                    try:
                        im = ImageOps.exif_transpose(Image.open(io.BytesIO(data)))
                        im.load()
                    except Exception:
                        continue
                    if min(im.size) < MIN_SIZE[kind]:
                        continue
                    h = dhash(im)
                    if man.is_dup(h):
                        continue
                    if max(im.size) > MAX_SIDE:
                        im.thumbnail((MAX_SIDE, MAX_SIDE), Image.LANCZOS)
                    name = f"{cat}__{s}_{safe(r['id'])}.jpg"
                    n = 2
                    while (folder / name).exists():          # 文件名撞了就加编号
                        name = f"{cat}__{s}_{safe(r['id'])}_{n}.jpg"
                        n += 1
                    im.convert("RGB").save(folder / name, quality=92)
                    man.add({"file": name, "category": cat, "kind": kind, "source": s
                             + (f"/{r['provider']}" if r.get("provider") else ""),
                             "license": r["license"], "author": r["author"],
                             "url": r.get("url") or "", "image_url": r["image_url"],
                             "query": q, "width": im.width, "height": im.height, "hash": h})
                    got += 1
                    print(f"  +{got}/{need}  {name}")
        summary[f"{kind}/{cat}"] = got
        if got < need:
            print(f"  只找到 {got} 张合适的（可以加搜索词、加来源，或调大 --max-pages）")

    print("\n完成：", json.dumps(summary, ensure_ascii=False))
    print("下一步：在网站左边点「扫描 / 增量更新索引」；物体去「抠图」页抠成透明 PNG。")
    return summary


def main(argv=None):
    ap = argparse.ArgumentParser(description="抓取场景图和物体图")
    ap.add_argument("--root", default="/Users/tong/Desktop", help="素材根目录")
    ap.add_argument("--per-category", type=int, default=20, help="每个类别的目标数量（包含已有的）")
    ap.add_argument("--only", choices=["scenes", "objects"], help="只抓场景或只抓物体")
    ap.add_argument("--categories", nargs="*", help="只抓这些类别，如 library tent")
    ap.add_argument("--sources", nargs="*", default=["openverse", "pexels", "pixabay"])
    ap.add_argument("--max-pages", type=int, default=5)
    ap.add_argument("--delay", type=float, default=1.0, help="每次请求之间等几秒")
    ap.add_argument("--list", action="store_true", help="只列出类别")
    a = ap.parse_args(argv)
    if a.list:
        print("场景：", ", ".join(SCENES))
        print("物体：", ", ".join(OBJECTS))
        return
    scrape(a.root, a.per_category, a.only, a.categories, a.sources, a.max_pages, a.delay)


if __name__ == "__main__":
    main(sys.argv[1:])
