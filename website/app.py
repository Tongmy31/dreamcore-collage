"""
Collage website (Streamlit)

Run in a Jupyter terminal:
    cd ~/Desktop/collage_site
    python3 -m streamlit run app.py

Flow: set the image folders -> scan / index -> cut out objects -> collage -> export PNG
"""
from __future__ import annotations

import base64
import io
import json
import time
from pathlib import Path

import numpy as np
import streamlit as st
import streamlit.components.v1 as components
from PIL import Image

import collage_engine as ce
import library_index as li

st.set_page_config(page_title="Dreamcore Collage", page_icon="🖼️", layout="wide")

KIND_LABEL = {"scene": "Scenes", "object": "Objects", "raw": "To cut out", "photo": "Photos"}
CONFIG = Path(__file__).parent / "config.json"
DEFAULT_OUT = str(Path.home() / "Desktop" / "collage_outputs")


def load_config():
    cfg = {"sources": li.DEFAULT_SOURCES, "out_dir": DEFAULT_OUT}
    try:
        cfg.update(json.loads(CONFIG.read_text(encoding="utf-8")))
    except Exception:
        pass
    # ignore broken values (e.g. a hand-edited config.json)
    if not isinstance(cfg.get("out_dir"), str) or not cfg["out_dir"].strip():
        cfg["out_dir"] = DEFAULT_OUT
    if not isinstance(cfg.get("sources"), dict):
        cfg["sources"] = li.DEFAULT_SOURCES
    return cfg


def save_config():
    try:
        CONFIG.write_text(json.dumps({"sources": ss.sources, "out_dir": ss.out_dir},
                                     ensure_ascii=False, indent=1), encoding="utf-8")
    except Exception:
        pass


# ------------------------------------------------------------------ state
ss = st.session_state
if "sources" not in ss:
    _cfg = load_config()
    ss.sources = {k: list(_cfg["sources"].get(k, [])) for k in li.KINDS}
    ss.out_dir = _cfg["out_dir"]
ss.setdefault("index_ver", 0)
ss.setdefault("auto_results", [])
ss.setdefault("auto_ref", None)


@st.cache_resource(show_spinner="Loading the CLIP model (a few hundred MB, downloaded once)…")
def get_clip():
    return ce.Clip()


def try_clip():
    try:
        return get_clip()
    except Exception as e:  # the rest of the site still works without torch / transformers
        st.warning(f"CLIP could not be loaded, so scene matching and semantic search are unavailable: {e}")
        return None


@st.cache_data(show_spinner=False)
def load_rows(sources_json: str, kind: str, ver: int):
    return li.rows(json.loads(sources_json), kind)


def all_rows(kind):
    return load_rows(json.dumps(ss.sources, sort_keys=True), kind, ss.index_ver)


def save_output(img: Image.Image, scene: str, layers: list, look: dict) -> Path:
    out_dir = Path(ss.out_dir).expanduser()
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d_%H%M%S")
    p, n = out_dir / f"collage_{stamp}.png", 2
    while p.exists():
        p, n = out_dir / f"collage_{stamp}_{n}.png", n + 1
    img.save(p)
    # also save the layout (scene, objects, positions) next to the image
    p.with_suffix(".json").write_text(json.dumps(
        {"scene": scene, "layers": layers, "look": look}, ensure_ascii=False, indent=1),
        encoding="utf-8")
    return p


def label_of(r):
    return f"{r['grp']} / {r['category']}" if r.get("grp") else r["category"]


# ------------------------------------------------------------------ selection (add to canvas / use as background)
SELECTION = Path(__file__).parent / "selection.json"


def load_selection():
    try:
        d = json.loads(SELECTION.read_text(encoding="utf-8"))
    except Exception:
        d = {}
    return {"object": list(d.get("object", [])), "scene": list(d.get("scene", []))}


def save_selection(sel):
    SELECTION.write_text(json.dumps(sel, ensure_ascii=False, indent=1), encoding="utf-8")


@st.cache_data(show_spinner=False, max_entries=5000)
def thumb_uri(thumb_path: str) -> str:
    im = Image.open(thumb_path)
    im.thumbnail((360, 360))
    buf = io.BytesIO()
    im.save(buf, format="WEBP", quality=82)
    return "data:image/webp;base64," + base64.b64encode(buf.getvalue()).decode()


_pin_grid = components.declare_component("pin_grid", path=str(Path(__file__).parent / "pin_grid"))
BUTTONS = {"object": ("Add to canvas", "Added ✓"), "scene": ("Use as background", "Background ✓"),
           "photo": ("Use as reference", "Reference ✓"), "raw": (None, None)}


def pin_grid(rows_, kind, key, selected_paths=(), empty_text=""):
    """Pinterest-style grid; the button appears when the mouse is over an image.
    Returns the clicked event (only once per click) or None."""
    add, done = BUTTONS[kind]
    sel = set(selected_paths)
    items = [{"id": r["path"], "img": thumb_uri(r["thumb"]), "title": r["name"], "sub": label_of(r),
              "swatches": [h for h, _ in r["palette"][:5]], "desc": (r.get("description") or "")[:120],
              "selected": r["path"] in sel} for r in rows_]
    ev = _pin_grid(items=items, kind=kind, add_label=add, done_label=done, empty_text=empty_text,
                   key=key, default=None)
    if ev and ev.get("nonce") != ss.get("_nonce_" + key):
        ss["_nonce_" + key] = ev["nonce"]
        return ev
    return None


def handle_pin(ev, kind):
    """Toggle the clicked image in the selection file (photos: set the reference photo)."""
    if not ev:
        return
    if kind == "photo":
        ss.auto_ref = ev["path"] if ev.get("selected") else None
    elif kind in ("object", "scene"):
        sel = load_selection()
        lst = sel[kind]
        if ev["path"] in lst:
            lst.remove(ev["path"])
        else:
            lst.append(ev["path"])
        save_selection(sel)
    st.rerun()


# ------------------------------------------------------------------ sidebar
with st.sidebar:
    st.header("Image folders")
    with st.expander("Folder settings (one folder per line)", expanded=False):
        changed = False
        for kind in li.KINDS:
            txt = st.text_area(KIND_LABEL[kind], "\n".join(ss.sources[kind]), key=f"src_{kind}",
                               height=80)
            new = [l.strip() for l in txt.splitlines() if l.strip()]
            if new != ss.sources[kind]:
                ss.sources[kind] = new
                changed = True
        out_in = st.text_input("Export collages to", ss.out_dir)
        if out_in != ss.out_dir:
            ss.out_dir, changed = out_in, True
        if changed:
            save_config()
            ss.index_ver += 1
        st.caption("Scene folders are read with their subfolders; folders starting with `_` (e.g. `_rejected`) are skipped.")

    for kind in li.KINDS:
        for f in ss.sources[kind]:
            p = Path(f).expanduser()
            n = len(li.iter_images(p, li.RECURSIVE[kind])) if p.is_dir() else None
            st.caption(f"{KIND_LABEL[kind]} · `{p.name}/` — " + (f"{n} images" if n is not None else "(not found)"))

    use_clip = st.checkbox("Compute CLIP vectors (needed for scene matching and semantic search)", value=True)
    if st.button("Scan / update index", type="primary"):
        clip = try_clip() if use_clip else None
        bar = st.progress(0.0, "Preparing…")
        info = li.scan(ss.sources, clip=clip,
                       progress=lambda i, n, m: bar.progress(i / max(n, 1), f"{i}/{n} {m}"))
        ss.index_ver += 1
        st.success(f"Updated {info['updated']}, removed {info['removed']}, "
                   f"errors {info['errors']} ({info['time']})")

    s = li.stats(ss.sources)
    st.subheader("Indexed")
    st.markdown("  \n".join(f"{KIND_LABEL[k]}: {v}" for k, v in s.items()))
    st.caption("The site only reads and writes the folders listed here.")

st.title("Dreamcore Collage")
st.markdown("""
<style>
/* ---------- type scale (one size per level, used everywhere) ----------
   page title 32 · section title 20 · nav 17 · controls 16 · labels 15 · helper text 13 */
h1 { font-size: 32px !important; font-weight: 700 !important; letter-spacing: .5px; padding-bottom: 4px !important; }
h2, h3, section[data-testid="stSidebar"] h2 { font-size: 20px !important; font-weight: 600 !important; }

/* controls: inputs, dropdowns, multiselects, text areas, buttons -> 16px */
div[data-baseweb="input"] input, div[data-baseweb="textarea"] textarea,
div[data-baseweb="select"] div, div[data-baseweb="select"] input,
div[data-baseweb="select"] span, .stButton button p, .stDownloadButton button p,
div[data-testid="stNumberInput"] input { font-size: 16px !important; }
div[data-baseweb="input"] input::placeholder { font-size: 16px !important; }
div[data-baseweb="input"], div[data-baseweb="select"] > div { min-height: 44px; border-radius: 10px !important; }

/* widget labels -> 15px semibold */
div[data-testid="stWidgetLabel"] p, div[data-testid="stWidgetLabel"] label,
.stCheckbox label p, .stRadio label p, .bar-label { font-size: 15px !important; font-weight: 600 !important; }

/* helper / caption text -> 13px grey */
div[data-testid="stCaptionContainer"], div[data-testid="stCaptionContainer"] p { font-size: 13px !important; color: #808495 !important; }

/* ---------- main navigation: three equal buttons, the selected one is red ---------- */
div[data-baseweb="tab-list"] { gap: 16px; }
div[data-baseweb="tab-list"] button[role="tab"] {
    flex: 1 1 0; justify-content: center; padding: 12px 0; border-radius: 12px;
    background: #ececec; transition: background .15s; }
div[data-baseweb="tab-list"] button[role="tab"]:hover { background: #e0e0e0; }
div[data-baseweb="tab-list"] button[role="tab"] p { font-size: 17px !important; font-weight: 600; color: #555; }
div[data-baseweb="tab-list"] button[aria-selected="true"] { background: #e8423a; }
div[data-baseweb="tab-list"] button[aria-selected="true"] p { color: #fff; }
div[data-baseweb="tab-highlight"], div[data-baseweb="tab-border"] { display: none; }

/* ---------- search row: labels sit right next to their control, same gap for both ---------- */
.bar-label { margin: 0; text-align: right; padding-right: 2px; white-space: nowrap; line-height: 44px; }
div[data-testid="stMarkdownContainer"]:has(.bar-label) p { margin: 0; }
/* the search box is emphasised with a red frame (same 16px text as everything else) */
.st-key-b_text div[data-baseweb="input"],
div[data-baseweb="input"]:has(input[placeholder^="Search"]) {
    background: #fff !important; border-color: transparent !important;
    box-shadow: 0 0 0 2px #e8423a !important; }
.st-key-b_text div[data-baseweb="base-input"],
div[data-baseweb="base-input"]:has(input[placeholder^="Search"]) { background: #fff !important; }
</style>
""", unsafe_allow_html=True)

tab_browse, tab_cut, tab_auto = st.tabs(["Browse / Search", "Cut out", "Collage"])

# ------------------------------------------------------------------ browse / search
with tab_browse:
    # row 1: type (dropdown) + big search box
    spec = [0.5, 1.7, 0.75, 7]          # label · dropdown · label · search box
    try:
        l1, c_kind, l2, c_text = st.columns(spec, gap="small", vertical_alignment="center")
    except TypeError:                   # older Streamlit without vertical_alignment
        l1, c_kind, l2, c_text = st.columns(spec, gap="small")
    l1.markdown("<div class='bar-label'>Type</div>", unsafe_allow_html=True)
    kind = c_kind.selectbox("Type", list(KIND_LABEL), format_func=KIND_LABEL.get, key="b_kind",
                            label_visibility="collapsed")
    l2.markdown("<div class='bar-label'>Search</div>", unsafe_allow_html=True)
    text = c_text.text_input("Search", key="b_text", label_visibility="collapsed",
                             placeholder="Search file names, categories, descriptions, tags — or describe it, e.g. a white bird / old clock")
    st.divider()
    # a new search (or a new type) starts with clean filters on page 1
    if ss.get("_last_search") != (kind, text):
        ss["_last_search"] = (kind, text)
        for k_ in ("b_grp", "b_cat", "b_color"):
            ss[k_] = []
        ss["b_page"] = 1

    items = all_rows(kind)
    if not items:
        st.info("Nothing indexed for this type yet. Click “Scan / update index” on the left first.")
    else:
        # step 1: search (or everything when the box is empty)
        clip = try_clip() if (text and any(r["embedding"] is not None for r in items)) else None
        found = li.search(items, text, clip=clip)

        # step 2: group / category / colour refine what the search found
        def keep_selected(key, opts):      # options + anything already chosen (avoids widget errors)
            return sorted(set(opts) | set(ss.get(key, [])))

        with st.container(border=True):
            st.caption(f"{len(found)} results — refine them below" if text
                       else f"All {len(found)} images — filter them below")
            f1, f2, f3 = st.columns(3)
            grps = f1.multiselect("Group", keep_selected("b_grp", {r["grp"] for r in found if r["grp"]}),
                                  key="b_grp", placeholder="All")
            step = [r for r in found if not grps or r["grp"] in grps]
            cats = f2.multiselect("Category", keep_selected("b_cat", {r["category"] for r in step}),
                                  key="b_cat", placeholder="All")
            step = [r for r in step if not cats or r["category"] in cats]
            cols_ = f3.multiselect("Main colour", keep_selected("b_color", {r["color"] for r in step}),
                                   key="b_color", placeholder="All",
                                   format_func=str)
            res = [r for r in step if not cols_ or r["color"] in cols_]

        per_page = 36
        pages = max(1, (len(res) + per_page - 1) // per_page)
        selection = load_selection()
        chosen = selection.get(kind, []) if kind in ("object", "scene") else ([ss.auto_ref] if ss.auto_ref else [])
        info = f"Showing {len(res)}"
        if kind in ("object", "scene"):
            info += (f" · hover over an image and click “{BUTTONS[kind][0]}” · {len(chosen)} selected — "
                     "the collage will only use the selected " + ("objects" if kind == "object" else "backgrounds"))
        st.caption(info)
        ev = pin_grid(res[(ss.get("b_page", 1) - 1) * per_page: ss.get("b_page", 1) * per_page], kind,
                      key=f"grid_{kind}_{ss.get('b_page', 1)}", selected_paths=chosen,
                      empty_text="No images match")
        handle_pin(ev, kind)
        if pages > 1:
            ss["b_page"] = min(ss.get("b_page", 1), pages)
            st.number_input(f"Page (of {pages})", 1, pages, key="b_page")
        else:
            ss["b_page"] = 1

# ------------------------------------------------------------------ cut out
with tab_cut:
    st.subheader("Cut out objects as transparent PNGs")
    st.caption("Images in the “Objects to cut out” folders are cut out with rembg. "
                "Results from `dataset_objects/` go to `dataset_objects/cutouts/`, "
                "results from `objects_raw/` go to the `objects/` folder next to it. Images already cut out are skipped.")
    jobs = []
    for f in ss.sources["raw"]:
        raw_dir = Path(f).expanduser()
        if not raw_dir.is_dir():
            continue
        out_dir = li.cutout_dir_for(raw_dir)
        done = {p.stem for p in ce.list_images(out_dir)}
        raw = ce.list_images(raw_dir)
        pending = [p for p in raw if p.stem not in done]
        jobs.append((raw_dir, out_dir, raw, pending))
        st.write(f"`{raw_dir.name}/` → `{out_dir.parent.name}/{out_dir.name}/`："
                 f"**{len(pending)}** to cut out ({len(raw)} images in total)")
    all_pending = [(p, out) for _, out, _, pend in jobs for p in pend]
    if all_pending:
        g = st.columns(8)
        for i, (p, _) in enumerate(all_pending[:16]):
            g[i % 8].image(str(p), caption=p.stem[:18])
        if st.button(f"Start cutting out ({len(all_pending)})", type="primary"):
            bar = st.progress(0.0)
            for i, (p, out_dir) in enumerate(all_pending):
                try:
                    how = ce.cutout_file(p, out_dir / (p.stem + ".png"))
                    bar.progress((i + 1) / len(all_pending), f"{i + 1}/{len(all_pending)} {how} {p.name}")
                except Exception as e:
                    st.error(f"{p.name}: {e}")
            st.success("Done. Click “Scan / update index” on the left to add the new cut-outs to the library.")

    recent = []
    for f in ss.sources["object"]:
        d = Path(f).expanduser()
        recent += ce.list_images(d) if d.is_dir() else []
    recent = sorted(recent, key=lambda p: -p.stat().st_mtime)[:24]
    if recent:
        st.subheader("Latest cut-outs")
        st.caption("Shown on grey so the edges are easy to check")
        g = st.columns(8)
        for i, p in enumerate(recent):
            im = ce.load_object(p)
            bg = Image.new("RGBA", im.size, (120, 120, 120, 255))
            bg.alpha_composite(im)
            im = bg.convert("RGB")
            im.thumbnail((240, 240))
            g[i % 8].image(im, caption=p.stem[:18])

# ------------------------------------------------------------------ collage
with tab_auto:
    scenes, objects = all_rows("scene"), all_rows("object")
    if not scenes or not objects:
        st.info("You need indexed scenes and cut-out objects first (scan on the left; cut objects out on the “Cut out” page).")
    else:
        selection = load_selection()
        by_path_o = {r["path"]: r for r in objects}
        by_path_s = {r["path"]: r for r in scenes}
        sel_objs = [by_path_o[p] for p in selection["object"] if p in by_path_o]
        sel_scenes = [by_path_s[p] for p in selection["scene"] if p in by_path_s]
        with st.expander(f"Selected: {len(sel_objs)} objects · {len(sel_scenes)} backgrounds "
                         "(add them on “Browse / Search” by hovering over an image)", expanded=bool(sel_objs or sel_scenes)):
            handle_pin(pin_grid(sel_objs, "object", key="sel_objs", selected_paths=selection["object"],
                                empty_text="No objects selected yet"), "object")
            handle_pin(pin_grid(sel_scenes, "scene", key="sel_scenes", selected_paths=selection["scene"],
                                empty_text="No backgrounds selected yet"), "scene")
            if (sel_objs or sel_scenes) and st.button("Clear selection"):
                save_selection({"object": [], "scene": []})
                st.rerun()
        only_sel_o = st.checkbox(f"Only use selected objects ({len(sel_objs)})", value=bool(sel_objs), disabled=not sel_objs)
        only_sel_s = st.checkbox(f"Only use selected backgrounds ({len(sel_scenes)})", value=bool(sel_scenes), disabled=not sel_scenes)

        left, right = st.columns([1, 2.4])
        with left:
            st.subheader("Settings")
            src = st.radio("Reference", ["Upload a photo", "Reference photo folder", "No photo (random scene, objects matched to its colours)"])
            ref_img = None
            if src == "Upload a photo":
                up = st.file_uploader("Photo", type=["jpg", "jpeg", "png", "webp"])
                if up:
                    ref_img = Image.open(up)
            elif src == "Reference photo folder":
                photos = all_rows("photo")
                if photos:
                    paths = [r["path"] for r in photos]
                    idx = paths.index(ss.auto_ref) if ss.auto_ref in paths else 0
                    pick = st.selectbox("Photo", paths, index=idx, format_func=lambda p: Path(p).name)
                    ref_img = Image.open(pick)
                else:
                    st.caption("No images in the reference photo folder (or not scanned yet)")
            if ref_img is not None:
                ref_img = ce.open_rgb(ref_img)
                st.image(ref_img)

            n_obj = st.slider("Number of objects", 1, 12, 5)
            temp = st.slider("Randomness (lower = stricter colour match)", 0.02, 1.0, 0.15)
            scene_mode = st.radio("Scene", ["Most similar to the reference", "A different scene for each of the 6"], horizontal=True)
            scene_grps = st.multiselect("Scene groups (empty = all)", sorted({r["grp"] for r in scenes if r["grp"]}))
            scene_cats = st.multiselect("Scene categories (empty = all)",
                                        sorted({r["category"] for r in scenes
                                                if not scene_grps or r["grp"] in scene_grps}))
            obj_cats = st.multiselect("Only these objects (empty = all)", sorted({r["category"] for r in objects}))
            with st.expander("Composition and effects"):
                hero = st.checkbox("Put the first object in the lower centre as the hero", True)
                float_prob = st.slider("Chance of floating objects", 0.0, 1.0, 0.25)
                size_lo, size_hi = st.slider("Object size (share of image height)", 0.03, 0.8, (0.10, 0.30))
                tint = st.slider("Colour tint", 0.0, 0.5, 0.14)
                grain = st.slider("Grain", 0.0, 25.0, 7.0)
                vignette = st.slider("Vignette", 0.0, 0.8, 0.35)
                shadow = st.slider("Ground shadow", 0.0, 1.0, 0.0)
            seed0 = st.number_input("Random seed", 0, 99999, 0)
            go = st.button("Generate 6", type="primary")

        if go:
            base_s = sel_scenes if (only_sel_s and sel_scenes) else scenes
            base_o = sel_objs if (only_sel_o and sel_objs) else objects
            pool_s = [r for r in base_s if (not scene_grps or r["grp"] in scene_grps)
                      and (not scene_cats or r["category"] in scene_cats)]
            pool_o = [r for r in base_o if not obj_cats or r["category"] in obj_cats]
            if not pool_s or not pool_o:
                st.error("No scenes or objects left after filtering")
            else:
                rng = np.random.default_rng(seed0)
                ref_colors = ce.dominant_colors(ref_img, k=5) if ref_img is not None else None
                emb_ok = ref_img is not None and all(r["embedding"] is not None for r in pool_s)
                clip = try_clip() if emb_ok else None
                if clip is not None:
                    v = clip.embed_pil([ref_img])[0]
                    sims = np.stack([r["embedding"] for r in pool_s]) @ v
                    order = list(np.argsort(-sims))
                    sim_txt = {pool_s[i]["path"]: f"CLIP similarity {sims[i]:.2f}" for i in order}
                elif ref_colors is not None:
                    sc = [ce.color_score(ref_colors, r["lab"]) for r in pool_s]
                    order = list(np.argsort(-np.array(sc)))
                    sim_txt = {pool_s[i]["path"]: f"colour score {sc[i]:.2f}" for i in order}
                else:
                    order = list(rng.permutation(len(pool_s)))
                    sim_txt = {}

                results = []
                for k in range(6):
                    seed = int(seed0) + k
                    if scene_mode.startswith("Most similar") and ref_img is not None:
                        sc_row = pool_s[order[0]]
                    else:
                        sc_row = pool_s[order[k % len(order)]]
                    colors = ref_colors or [(ce.hex_to_lab(h), w) for h, w in sc_row["palette"]]
                    picked = ce.pick_objects(colors, pool_o, n=n_obj, temperature=temp, seed=seed)
                    layers = ce.plan_layout([o["path"] for o in picked], seed=seed, hero=hero,
                                            float_prob=float_prob, size_range=(size_lo, size_hi))
                    look = {"tint_hex": ce.lab_to_hex(colors[0][0]), "tint": tint,
                            "grain": grain, "vignette": vignette, "shadow": shadow}
                    img = ce.render(sc_row["path"], layers, width=700, seed=seed, **look)
                    results.append({"scene": sc_row["path"], "layers": layers, "look": look,
                                    "img": img, "seed": seed, "label": label_of(sc_row),
                                    "note": sim_txt.get(sc_row["path"], "")})
                ss.auto_results = results

        with right:
            st.subheader("Results")
            if not ss.auto_results:
                st.caption("Six results appear here — click “Export” under the one you like.")
            g = st.columns(3)
            for i, r in enumerate(ss.auto_results):
                with g[i % 3]:
                    st.image(r["img"])
                    st.caption(f"{Path(r['scene']).stem} · {r['label']} · seed {r['seed']} · {r['note']}")
                    if st.button("Export", key=f"exp{i}"):
                        full = ce.render(r["scene"], r["layers"], width=1200, seed=r["seed"],
                                         **r["look"])
                        p = save_output(full, r["scene"], r["layers"], r["look"])
                        st.success(f"Saved {p.name}")
