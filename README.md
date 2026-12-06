# Dreamcore Collage & *When I Wake Up*

A coursework project in two parts:

1. **Dreamcore Collage** — a local website that searches two scraped image datasets with machine-learning models (CLIP, YOLO, rembg) and generates surreal collages: an empty landscape or interior with cut-out everyday objects placed inside it.
2. ***When I Wake Up*** — a first-person dreamcore game made in Godot and Blender, whose scenes were inspired by the collages.

▶ **Play the game:** https://ihaterainyday.itch.io/when-i-wake-up

📁 **Datasets (OneDrive):** [Open the datasets folder](https://liveuclac-my.sharepoint.com/:f:/g/personal/ucbvmt7_ucl_ac_uk/IgAkAvRZpd9nRItlVDNWw09mAT478ao6-3JrxYNKS8z0h5s?e=NBYuie)

---

## Repository structure

| Folder / file | What it is |
|---|---|
| `website/` | The Streamlit collage website (`app.py`), the collage engine, the image index and the Pinterest-style image grid component |
| `notebooks/` | Jupyter notebooks: dataset scraping (`scrape_environments.ipynb`), the first scene-matching prototype, and a development notebook |
| `scraper.py` | An earlier standalone scraping script (Openverse / Pexels / Pixabay) |
| `game/` | Godot scripts (`.gd`) and shaders (`.gdshader`) for *When I Wake Up* |

## Datasets

- **Environments** (~580 images): indoor, outdoor and empty natural landscapes, sorted into folders by category, with `environments.csv` (filename, description, tags, category, group, source, licence …).
- **Objects** (~400 images): real objects on clean backgrounds, including vintage objects, named by what CLIP recognises (e.g. `pocket_watch_001.jpg`), with `objects.csv`, plus transparent cut-outs.

Images were collected from Openverse (Creative Commons) and Pixabay through their official APIs. Filters removed images containing people (YOLOv8), cartoons, drawings, text, toy models and busy backgrounds (CLIP + pixel checks). Every image's source, author and licence are listed in the CSV files. For educational, non-commercial coursework only.

## How the website works

1. **Scan** — index the dataset folders (colours, CLIP vectors, thumbnails) into SQLite.
2. **Browse / Search** — search by keyword or by description (e.g. *a white bird*), then filter by group, category and colour. Hover over an image to add it to the canvas.
3. **Cut out** — remove object backgrounds with rembg.
4. **Collage** — pick a scene by CLIP similarity or colour, choose objects by colour harmony, place them with simple depth rules, add tint, grain and vignette, and export.

## Run the website

```bash
cd website
pip install -r requirements.txt
python3 -m streamlit run app.py
```

Then set the dataset folders in the sidebar and click **Scan / update index**.

## Tools

Python · Streamlit · SQLite · CLIP (openai/clip-vit-base-patch32) · YOLOv8 · rembg · scikit-learn · scikit-image · Godot · Blender · Claude (coding collaborator)

---
Muyang Tong · The Bartlett School of Architecture, UCL · Design for Performance and Interaction
