# 梦核拼贴网站

素材文件夹 → 建索引 → 抠图 → 自动 / 手动拼贴 → 导出 PNG

## 素材从哪里来

网站默认读取桌面上的这些文件夹，可以在侧边栏的「文件夹设置」里修改，设置会自动保存：

| 类型 | 文件夹 |
|---|---|
| 场景 / 背景 | `dataset_environments/images/`（包括子文件夹 indoor / outdoor / landscape → 各个类别）、`scenes/` |
| 物体（已抠图） | `dataset_objects/cutouts/`、`objects/` |
| 待抠图原图 | `dataset_objects/`、`objects_raw/` |
| 参考照片 | `photos/` |

- 类别、分组、描述、标签会从文件夹里的 CSV 读取（`environments.csv`、`objects.csv`）
- 以 `_` 开头的文件夹（`_rejected`、`_removed_people`）会被跳过
- 导出的拼贴默认保存在 `Desktop/collage_outputs/`

## 第一次运行

在 Jupyter 里打开 **Terminal**（File → New → Terminal）：

```
cd ~/Desktop/collage_site
pip install -r requirements.txt
streamlit run app.py
```

浏览器会打开 `http://localhost:8501`。然后：

1. 左边点 **扫描 / 增量更新索引**。第一次会下载 CLIP 模型，并给每张图算向量和主色，之后只处理新增的图
2. **抠图**页：把 `objects_raw/` 里的图抠成透明 PNG，存到 `objects/`，抠完再扫描一次
3. **自动拼贴**页：上传照片或从 `photos/` 里选一张，一次生成 6 张。每张可以直接导出，或者「送到手动画布」
4. **手动拼贴**页：选背景，添加物体，逐个调整位置、大小、旋转、翻转和叠放顺序，再加色调、颗粒、暗角、阴影，最后导出
5. **浏览 / 搜索**页：可以按文件名、类别、主色筛选。勾选 CLIP 后也能用英文描述来搜，比如 `a white bird`

导出的 PNG 旁边会附一个同名 `.json`，记录这张拼贴的布局，在手动拼贴页可以载入后继续修改。

## 抓取更多图片（独立脚本）

```
python scraper.py --list                                    # 看有哪些类别
python scraper.py --per-category 20                         # 场景 + 物体全部抓
python scraper.py --only scenes --categories library subway # 只抓指定类别
```

- 类别和搜索词写在 `scraper.py` 开头的 `SCENES` / `OBJECTS` 里，直接改就行
- 默认只用 Openverse，不需要 key。想加 Pexels / Pixabay：把 `api_keys.example.json` 复制一份改名为 `api_keys.json`，填入免费申请的 key
- 场景图存到 `scenes/`，物体图存到 `objects_raw/`。每个文件夹里会生成 `manifest.csv`，记录来源、作者、授权和原始链接，网站扫描时会读进索引
- 中途停了，重新运行会接着抓；重复的图片会自动跳过

## 文件说明

| 文件 | 作用 |
|---|---|
| `app.py` | 网页 |
| `collage_engine.py` | 从 notebook 提取的算法：CLIP、主色、颜色匹配、摆放、渲染、rembg 抠图 |
| `library_index.py` | SQLite 索引（存在 `index_data/`），支持增量扫描和搜索 |
| `scraper.py` | 抓取脚本 |
| `collage_dev.ipynb` | 在 Jupyter 里调试算法用，和网站用同一套代码 |

## 和原来的网站相比

- 去掉了 Blender、YOLO-World、MobileSAM 和姿势估计。抠图换成 notebook 里已经验证过的 rembg，分类换成 CLIP
- 原来 `Documents/Codex/.../local-image-search` 里的代码没有改动，还可以照常使用
