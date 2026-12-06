"""
拼贴引擎：从 scene_matching_prototype.ipynb 提取出来的函数。
网页 (app.py) 和 notebook 都 import 这个文件，保证两边用的是同一套算法。

    from collage_engine import *

主要分四块：
  1. CLIP       —— 图片/文字向量，用来匹配场景、按文字搜索
  2. 颜色       —— Lab 空间 KMeans 主色、颜色名、色差打分
  3. 布局 + 渲染 —— plan_layout() 生成图层列表，render() 把图层贴到场景上
  4. 抠图       —— rembg，把 objects_raw/ 抠成透明 PNG 放进 objects/
"""
from __future__ import annotations

import random
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps
from skimage.color import deltaE_ciede2000, lab2rgb, rgb2lab
from sklearn.cluster import KMeans

IMG_EXT = {".jpg", ".jpeg", ".png", ".webp"}
MODEL_NAME = "openai/clip-vit-base-patch32"


def list_images(folder) -> list[Path]:
    folder = Path(folder)
    if not folder.exists():
        return []
    return sorted(p for p in folder.iterdir()
                  if p.suffix.lower() in IMG_EXT and not p.name.startswith("."))


# ---------------------------------------------------------------- 1. CLIP
class Clip:
    """懒加载 CLIP。第一次用到时才 import torch / 下载模型。"""

    def __init__(self, model_name: str = MODEL_NAME):
        import torch
        from transformers import CLIPModel, CLIPProcessor
        self.torch = torch
        if torch.cuda.is_available():
            self.device = "cuda"
        elif torch.backends.mps.is_available():      # Apple Silicon
            self.device = "mps"
        else:
            self.device = "cpu"
        self.model = CLIPModel.from_pretrained(model_name).to(self.device).eval()
        self.processor = CLIPProcessor.from_pretrained(model_name)

    def _norm(self, f):
        return (f / f.norm(dim=-1, keepdim=True)).cpu().numpy().astype(np.float32)

    def embed_pil(self, imgs: list[Image.Image], batch_size: int = 16) -> np.ndarray:
        out = []
        with self.torch.no_grad():
            for i in range(0, len(imgs), batch_size):
                inputs = self.processor(images=imgs[i:i + batch_size],
                                        return_tensors="pt").to(self.device)
                out.append(self._norm(self.model.get_image_features(**inputs)))
        return np.concatenate(out) if out else np.zeros((0, 512), np.float32)

    def embed_images(self, paths, on_white: bool = False) -> np.ndarray:
        """on_white=True：透明 PNG 先铺白底再给 CLIP 看（物体图用）。"""
        imgs = [open_rgb(p, on_white=on_white) for p in paths]
        return self.embed_pil(imgs)

    def embed_texts(self, texts: list[str]) -> np.ndarray:
        with self.torch.no_grad():
            inputs = self.processor(text=texts, return_tensors="pt",
                                    padding=True).to(self.device)
            return self._norm(self.model.get_text_features(**inputs))


def open_rgb(path_or_img, on_white: bool = False) -> Image.Image:
    im = path_or_img if isinstance(path_or_img, Image.Image) else Image.open(path_or_img)
    im = ImageOps.exif_transpose(im)
    if on_white or im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
        return Image.alpha_composite(bg, im).convert("RGB")
    return im.convert("RGB")


# ---------------------------------------------------------------- 2. 颜色
NAMED_COLORS = {
    "red": (200, 40, 40), "orange": (230, 130, 40), "yellow": (235, 200, 50),
    "green": (60, 150, 70), "blue": (50, 90, 200), "purple": (130, 70, 170),
    "pink": (235, 150, 175), "brown": (120, 80, 50), "beige": (215, 195, 160),
    "white": (240, 240, 240), "gray": (130, 130, 130), "black": (30, 30, 30),
}
COLOR_ZH = {"red": "红", "orange": "橙", "yellow": "黄", "green": "绿", "blue": "蓝",
            "purple": "紫", "pink": "粉", "brown": "棕", "beige": "米", "white": "白",
            "gray": "灰", "black": "黑"}
_NAMED_LAB = {k: rgb2lab(np.array(v, float).reshape(1, 1, 3) / 255).reshape(3)
              for k, v in NAMED_COLORS.items()}


def dominant_colors(path_or_img, k: int = 5, size: int = 96, drop_white: bool = False):
    """返回 [(Lab 颜色, 占比), ...]，按占比从大到小。
    有透明通道时只取不透明像素；drop_white=True 时忽略接近纯白的背景。"""
    im = path_or_img if isinstance(path_or_img, Image.Image) else Image.open(path_or_img)
    arr = np.asarray(im.convert("RGBA").resize((size, size)))
    mask = arr[..., 3] > 128
    if mask.sum() < 10:
        mask = np.ones(mask.shape, bool)
    rgb = arr[..., :3][mask] / 255.0
    lab = rgb2lab(rgb.reshape(-1, 1, 3)).reshape(-1, 3)
    if drop_white:
        keep = lab[:, 0] < 95
        if keep.sum() > 20:
            lab = lab[keep]
    k = max(1, min(k, len(np.unique(lab.round(1), axis=0))))
    km = KMeans(n_clusters=k, n_init=10, random_state=0).fit(lab)
    weights = np.bincount(km.labels_, minlength=k) / len(lab)
    order = np.argsort(-weights)
    return [(km.cluster_centers_[i], float(weights[i])) for i in order]


def lab_to_hex(lab) -> str:
    rgb = np.clip(lab2rgb(np.asarray(lab, float).reshape(1, 1, 3)).reshape(3), 0, 1)
    return "#%02x%02x%02x" % tuple((rgb * 255).round().astype(int))


def hex_to_lab(h: str):
    rgb = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float) / 255
    return rgb2lab(rgb.reshape(1, 1, 3)).reshape(3)


def color_name(lab) -> str:
    lab = np.asarray(lab, float).reshape(1, 1, 3)
    return min(_NAMED_LAB, key=lambda k: deltaE_ciede2000(lab, _NAMED_LAB[k].reshape(1, 1, 3))[0, 0])


def color_score(photo_colors, obj_lab, scale: float = 25.0) -> float:
    """照片每种主色的占比 × 和物体主色的接近程度，求和。"""
    o = np.asarray(obj_lab, float).reshape(1, 1, 3)
    s = 0.0
    for lab, w in photo_colors:
        d = deltaE_ciede2000(np.asarray(lab, float).reshape(1, 1, 3), o)[0, 0]
        s += w * np.exp(-d / scale)
    return float(s)


def pick_objects(photo_colors, objects: list[dict], n: int = 5,
                 temperature: float = 0.15, seed=None) -> list[dict]:
    """objects: [{"path":..., "lab":[L,a,b], ...}]。按颜色得分加权随机抽取。
    temperature 越小越"死板"（总选最接近的），越大越随机。"""
    if not objects:
        return []
    rng = np.random.default_rng(seed)
    scores = np.array([color_score(photo_colors, o["lab"]) for o in objects])
    probs = np.exp((scores - scores.max()) / max(temperature, 1e-3))
    probs /= probs.sum()
    n = min(n, len(objects))
    idx = rng.choice(len(objects), size=n, replace=False, p=probs)
    return [objects[i] for i in idx]


# ---------------------------------------------------------------- 3. 布局 + 渲染
# 一个图层 = dict:
#   path  物体 PNG 路径
#   x     物体水平中心，占画面宽度的比例 0~1
#   y     物体底边位置，占画面高度的比例 0~1（底边落在哪里）
#   h     物体高度，占画面高度的比例
#   rot   旋转角度（度，逆时针）
#   flip  是否水平翻转
# 列表顺序 = 叠放顺序，后面的盖在前面上面。

def plan_layout(object_paths, seed=None, y_range=(0.40, 0.96), x_range=(0.08, 0.92),
                float_prob=0.25, min_gap=0.17, hero=False,
                size_range=(0.10, 0.30)) -> list[dict]:
    """notebook 里 compose() 的摆放逻辑：越靠下越大（近大远小），
    少数物体会"漂浮"在上方，hero=True 时第一个物体放在画面中下方。"""
    rnd = random.Random(seed)

    def size_at(base_frac):
        t = (base_frac - y_range[0]) / (y_range[1] - y_range[0])
        return size_range[0] + (size_range[1] - size_range[0]) * min(max(t, 0), 1)

    layers, centers = [], []
    for i, p in enumerate(object_paths):
        if hero and i == 0:
            fx, fy = 0.5, 0.78
        else:
            for _ in range(40):
                fx = rnd.uniform(*x_range)
                fy = (rnd.uniform(0.20, y_range[0] + 0.15) if rnd.random() < float_prob
                      else rnd.uniform(*y_range))
                if all(abs(fx - cx) > min_gap or abs(fy - cy) > min_gap * 1.2
                       for cx, cy in centers):
                    break
        centers.append((fx, fy))
        layers.append({"path": str(p), "x": round(fx, 4), "y": round(fy, 4),
                       "h": round(size_at(max(fy, y_range[0])), 4),
                       "rot": 0.0, "flip": False})
    layers.sort(key=lambda L: L["y"])          # 越靠下越靠前
    return layers


@lru_cache(maxsize=256)
def _load_object_cached(path: str, mtime: float) -> Image.Image:
    im = ImageOps.exif_transpose(Image.open(path)).convert("RGBA")
    arr = np.asarray(im).copy()
    if (arr[..., 3] == 255).all():
        # 没有透明通道：把和四角颜色接近的像素当作背景去掉（简易抠图）
        corners = np.array([arr[0, 0, :3], arr[0, -1, :3], arr[-1, 0, :3],
                            arr[-1, -1, :3]], float)
        dist = np.linalg.norm(arr[..., :3].astype(float) - corners.mean(0), axis=-1)
        arr[..., 3] = np.where(dist < 45, 0, 255).astype(np.uint8)
        im = Image.fromarray(arr)
    bbox = im.getchannel("A").getbbox()
    return im.crop(bbox) if bbox else im


def load_object(path) -> Image.Image:
    p = Path(path)
    return _load_object_cached(str(p), p.stat().st_mtime).copy()


def load_scene(path, width: int = 900) -> Image.Image:
    scene = ImageOps.exif_transpose(Image.open(path)).convert("RGBA")
    return scene.resize((width, max(1, round(scene.height * width / scene.width))),
                        Image.LANCZOS)


def render(scene_path, layers: list[dict], width: int = 900, tint_hex: str | None = None,
           tint: float = 0.0, grain: float = 0.0, vignette: float = 0.0,
           shadow: float = 0.0, seed=None, highlight: int | None = None) -> Image.Image:
    """把图层贴到场景上，再加色调 / 颗粒 / 暗角。
    shadow>0 时在物体底部加一块柔和的地面阴影。highlight=图层序号时给它画红框（编辑用）。"""
    from PIL import ImageDraw, ImageFilter
    scene = load_scene(scene_path, width)
    W, H = scene.size
    boxes = []
    for L in layers:
        obj = load_object(L["path"])
        h = max(4, int(H * L["h"]))
        w = max(1, int(obj.width * h / obj.height))
        obj = obj.resize((w, h), Image.LANCZOS)
        if L.get("flip"):
            obj = ImageOps.mirror(obj)
        if L.get("rot"):
            obj = obj.rotate(L["rot"], expand=True, resample=Image.BICUBIC)
        cx, base = int(L["x"] * W), int(L["y"] * H)
        left, top = cx - obj.width // 2, base - obj.height
        if shadow > 0:
            sh = Image.new("RGBA", scene.size, (0, 0, 0, 0))
            d = ImageDraw.Draw(sh)
            sw, shh = int(w * 0.9), max(3, int(h * 0.07))
            d.ellipse([cx - sw // 2, base - shh // 2, cx + sw // 2, base + shh // 2],
                      fill=(0, 0, 0, int(160 * shadow)))
            scene.alpha_composite(sh.filter(ImageFilter.GaussianBlur(max(2, shh // 2))))
        _paste_clipped(scene, obj, left, top)
        boxes.append((left, top, left + obj.width, top + obj.height))

    img = np.asarray(scene.convert("RGB")).astype(float)
    if tint > 0 and tint_hex:
        rgb = np.array([int(tint_hex[i:i + 2], 16) for i in (1, 3, 5)], float)
        img = img * (1 - tint) + rgb * tint
    if grain > 0:
        img += np.random.default_rng(seed).normal(0, grain, img.shape)
    if vignette > 0:
        yy, xx = np.mgrid[0:H, 0:W]
        vig = 1 - vignette * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) / 2
        img *= vig[..., None]
    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    if highlight is not None and 0 <= highlight < len(boxes):
        ImageDraw.Draw(out).rectangle(boxes[highlight], outline=(255, 40, 40), width=3)
    return out


def _paste_clipped(scene: Image.Image, obj: Image.Image, left: int, top: int):
    """物体有一部分超出画面时，裁掉超出的部分再贴（alpha_composite 不接受负坐标）。"""
    x0, y0 = max(0, -left), max(0, -top)
    if x0 >= obj.width or y0 >= obj.height:
        return
    scene.alpha_composite(obj.crop((x0, y0, obj.width, obj.height)),
                          (max(0, left), max(0, top)))


# notebook 原来的默认效果参数
NOTEBOOK_LOOK = dict(tint=0.14, grain=7.0, vignette=0.35)


# ---------------------------------------------------------------- 4. 抠图
def mostly_transparent(path, thresh: float = 0.10) -> bool:
    """已经有透明背景的图（透明像素超过 10%）就不再抠，避免越抠越毛。"""
    a = np.asarray(Image.open(path).convert("RGBA"))[..., 3]
    return (a < 250).mean() > thresh


_REMBG_SESSION = None


def cutout_file(src, dst, model: str = "u2net") -> str:
    """抠一张图，返回 'copied' / 'cut'。"""
    global _REMBG_SESSION
    src, dst = Path(src), Path(dst)
    dst.parent.mkdir(parents=True, exist_ok=True)
    if mostly_transparent(src):
        Image.open(src).convert("RGBA").save(dst)
        return "copied"
    from rembg import new_session, remove
    if _REMBG_SESSION is None:
        _REMBG_SESSION = new_session(model)
    dst.write_bytes(remove(src.read_bytes(), session=_REMBG_SESSION))
    return "cut"
