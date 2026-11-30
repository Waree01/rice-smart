"""
train.py — RiceSmart pest model training pipeline.

Mirrors ml/disease_model/train.py: an INT8 MobileNetV2 image classifier, same
uint8 [0,255] on-device input contract (a Rescaling layer normalises inside the
model). The only real differences are the 5 pest classes and the dataset.

Run as a plain script:
    python train.py

Or open in VS Code / Colab — the # %% markers split it into cells.

Output:
    assets/models/rice_pest.tflite
    assets/models/pest_labels.txt
    ml/pest_model/training_report.json

The pest identifier in the app (pest_inference_service.dart) already expects
exactly these two files — an INT8 MobileNetV2 that takes uint8 224x224x3 and
emits an N-class float32 softmax, with the labels read at runtime (never
hard-coded by index). So once these land in assets/models/ the app classifies
pests; its Dart OodGate already understands the trailing `other` label.

Dataset  (READ THIS)
--------------------
Primary source is the **Zenodo "Rice Pest Dataset"** (DOI 10.5281/zenodo.8418217,
3,156 images, 10 species-named folders, ~66 MB, direct download — no login/token,
same frictionless flow as the disease model). The companion notebook downloads it.
Its folders are species names, mapped to our 5 canonical classes via CLASS_ALIASES:

    brown_planthopper   ← "Brown planthopper"
    rice_stem_borer     ← "Asiatic rice borer" + "Yellow rice borer" (collapsed)
    rice_leaffolder     ← "Rice leaf roller"
    rice_leafhopper     ← "Rice leaf hopper" (Green Rice Leafhopper)
    rice_gall_midge     ← "Rice gall midge"  (แมลงบั่ว / silver shoot)

The dataset's other classes (leaf caterpillar, paddy stem maggot, water weevil,
small brown planthopper) map to None and are dropped. Phase 1 aborts loudly (like
the disease script) if any of the 5 classes has zero images — so a partial
download can't silently ship a fake "5-class" model. (IP102 — Kaggle
`rtlmhjbn/ip02-dataset` — is a larger alternate source; its rice subset also
covers all 5, mapped by the same aliases / the 0-indexed IP102_LABEL_TO_CANON.)

Two ways to feed the data (same as the disease pipeline):

  1. LOCAL mode (default, recommended) — lay images out as
        ./data/rice_pest/<canonical_class>/*.jpg
     one folder per class ID below. Streams from disk (no OOM). The companion
     Colab notebook downloads IP102 and writes this layout for you (mapping the
     IP102 class names via CLASS_ALIASES).

  2. HF mode (USE_LOCAL_DATA=false) — REMOVED: it loaded one in-domain dataset
     only and so cannot produce the `other` class (see below). It exits with an
     explanation.

Out-of-distribution rejection (`other` class)
---------------------------------------------
CLASSES has a 6th, LAST entry `other` = "not a rice pest". It is trained on
negatives (generic photos + non-rice plant leaves + a cross-domain set, see
fetch_negatives() below) so a dog photo no longer gets a confident in-domain
label. Indices 0-4 are unchanged; labels.txt gains a 6th line `other`. The app's
Dart `OodGate` rejects an image when argmax == other OR p(other) >= 0.30.
LOCAL mode reads <LOCAL_DATA_DIR>/other/ like any other class folder; the
companion notebook (section 3b) creates it, or set FETCH_NEGATIVES=true to let
this script download it. HF mode (USE_LOCAL_DATA=false) cannot produce `other`
and now exits with an explanation.
"""

# %% Phase 0 — Imports + config
import json
import os

# Force Keras 2 semantics. Native on TF 2.15; on TF 2.16+ (Keras 3 default) this
# routes tf.keras to the `tf_keras` package so the callbacks and the TFLite
# converter below keep working. Must be set BEFORE tensorflow is imported.
os.environ.setdefault("TF_USE_LEGACY_KERAS", "1")

import sys
from pathlib import Path

import numpy as np
from PIL import Image

# ---------------------------------------------------------------------------
# Constants — change these before re-running if needed
# ---------------------------------------------------------------------------
IMG_SIZE = 224
# 6-class pest taxonomy: 5 pests + `other` ("not a rice pest", the OOD/negative
# class). The first 5 MUST match CanonicalLabels.pests in
# lib/core/constants/canonical_labels.dart and the pest_labels.txt readers.
# `other` MUST stay LAST (index 5) so indices 0-4 never move; the Dart OodGate
# rejects when argmax == other or p(other) >= 0.30.
CLASSES = [
    "brown_planthopper",
    "rice_stem_borer",
    "rice_leaffolder",
    "rice_leafhopper",
    "rice_gall_midge",
    "other",
]
BATCH_SIZE = 32
EPOCHS_STAGE1 = 10   # head-only training
EPOCHS_STAGE2 = 20   # fine-tune last 30 base layers
LEARNING_RATE_STAGE1 = 1e-3
LEARNING_RATE_STAGE2 = 1e-5
REPRESENTATIVE_SAMPLES = 200  # samples used for INT8 calibration

# ---------------------------------------------------------------------------
# Source class names → our canonical class IDs (5 in-domain + `other`).
# Multiple source names can map to the same canonical class (e.g. IP102 splits
# the stem borer into "asiatic rice borer" + "yellow rice borer", both → our
# rice_stem_borer). Keys are normalised (lowercase, spaces/hyphens →
# underscores) before lookup. Names outside the 5-class taxonomy map to None and
# are dropped (e.g. IP102's other rice pests: leafhopper, gall midge, thrips …).
# ---------------------------------------------------------------------------
CLASS_ALIASES: dict[str, str] = {
    # → brown_planthopper  (only the BROWN planthopper; white-backed / small
    #   brown planthoppers are DIFFERENT species and are intentionally dropped
    #   so the class stays a single species.)
    "brown_planthopper":     "brown_planthopper",
    "brown_plant_hopper":    "brown_planthopper",
    "bph":                   "brown_planthopper",
    # → rice_stem_borer  (Yellow Stem Borer; IP102 lists two borer species that
    #   both attack the stem — collapse them into one class.)
    "rice_stem_borer":       "rice_stem_borer",
    "yellow_rice_borer":     "rice_stem_borer",
    "yellow_stem_borer":     "rice_stem_borer",
    "asiatic_rice_borer":    "rice_stem_borer",
    "striped_rice_borer":    "rice_stem_borer",
    # → rice_leaffolder  (aka rice leaf roller)
    "rice_leaffolder":       "rice_leaffolder",
    "rice_leaf_folder":      "rice_leaffolder",
    "rice_leaf_roller":      "rice_leaffolder",
    "leaffolder":            "rice_leaffolder",
    # → rice_leafhopper  (Green Rice Leafhopper, tungro vector; IP102 class 11)
    "rice_leafhopper":       "rice_leafhopper",
    "green_rice_leafhopper": "rice_leafhopper",
    "green_leafhopper":      "rice_leafhopper",
    "leafhopper":            "rice_leafhopper",
    "nephotettix":           "rice_leafhopper",
    # → rice_gall_midge  (แมลงบั่ว / silver shoot; IP102 class 5)
    "rice_gall_midge":       "rice_gall_midge",
    "gall_midge":            "rice_gall_midge",
    "asian_rice_gall_midge": "rice_gall_midge",
    "orseolia":              "rice_gall_midge",
    # → other  (negative class: photos that are NOT a rice leaf / NOT a rice pest)
    "other":                 "other",
    "not_rice":                  "other",
    "background":                "other",
    "negative":                  "other",
}

# ---------------------------------------------------------------------------
# LOCAL mode (default): images at ./data/rice_pest/<canonical_class>/*.jpg
# HF mode  (USE_LOCAL_DATA=false): disabled — cannot produce the `other` class.
# ---------------------------------------------------------------------------
USE_LOCAL_DATA = os.environ.get("USE_LOCAL_DATA", "true").lower() == "true"
LOCAL_DATA_DIR = Path(os.environ.get("LOCAL_DATA_DIR", "./data/rice_pest"))

# IP102 rice-pest subset. The reliable public source is the Kaggle mirror
# `rtlmhjbn/ip02-dataset` (image-folder classification), which the companion
# notebook downloads and lays out under LOCAL_DATA_DIR. There is no verified
# HuggingFace `load_dataset` mirror (an earlier `hibana2077/IP102` id 404s).
# HF mode is disabled anyway (it cannot produce `other`); use LOCAL mode.
DATASET_NAME = "rtlmhjbn/ip02-dataset (Kaggle)"

FALLBACK_DATASET_HINT = (
    "All 5 classes live in the IP102 rice subset (brown plant hopper, asiatic + "
    "yellow rice borer, rice leaf roller/folder, rice leafhopper, rice gall "
    "midge). If a class is missing here, the download/export was incomplete — "
    "re-download IP102 and make sure each class folder under "
    "./data/rice_pest/<class>/ has images (folder names are matched via "
    "CLASS_ALIASES). See ml/pest_model/README.md."
)

# Output goes to assets/models/ (two levels up from this script)
OUTPUT_DIR = Path(__file__).resolve().parent.parent.parent / "assets" / "models"
REPORT_PATH = Path(__file__).resolve().parent / "training_report.json"

# Pests look alike (RUNBOOK), so the ship bar is lower than disease's 0.80.
MIN_TEST_ACCURACY = 0.70        # abort threshold after Keras evaluation
MAX_TFLITE_BYTES = 15 * 1024 * 1024   # 15 MB hard limit
MAX_QUANTIZATION_DROP = 0.02    # allow up to 2 pp accuracy drop after INT8

# ---------------------------------------------------------------------------
# `other` (negative) class — OPT-IN download for LOCAL mode.
#   FETCH_NEGATIVES=true python train.py   -> if LOCAL_DATA_DIR/other has fewer
#   than NEG_MIN_TOTAL images, stream negatives from the Hub into it.
# Same logic as section 3b of the companion notebook (keep the two in sync).
# Sources: frgfm/imagenette (generic photos; Jeremy Howard / fast.ai),
# mohanty/PlantVillage (non-rice leaves; Hughes & Salathe 2015), rice_leaf = sharmin3/Rice-Leaf-Disease, all classes incl. healthy (leaf photos must be rejected in pest mode).
# Budgets keep `other` about the size of one positive class. Edit freely.
# ---------------------------------------------------------------------------
FETCH_NEGATIVES = os.environ.get("FETCH_NEGATIVES", "false").lower() == "true"
NEG_PER_SOURCE = {"imagenette": 350, "plantvillage": 150, "rice_leaf": 250}

# Rice Pest Dataset (Zenodo DOI 10.5281/zenodo.8418217) ~66 MB — ใช้เป็น negative ของโมเดลโรค
ZENODO_PEST_URL = "https://zenodo.org/api/records/8418217/files/Rice%20Pest%20Dataset.zip/content"
NEG_CACHE_DIR = Path("data/_neg_cache")   # แคช zip/โฟลเดอร์ดิบ (อยู่นอกโฟลเดอร์คลาส)
NEG_MIN_TOTAL = 300   # ต่ำกว่านี้ถือว่าโหลด negative ไม่สำเร็จ -> abort

# แหล่ง negative ที่ stream ผ่าน datasets (ไม่ต้องโหลดทั้ง dataset):
#   ชื่อแหล่ง -> (prefix ชื่อไฟล์, [(repo, config) ที่ลองตามลำดับ], required?)
# If streaming a repo fails (e.g. a raw zip with no dataset card that `datasets` cannot parse),
# fetch_negatives falls back to hf_folder_images(): snapshot_download + unzip + folder walk.
_NEG_HF_SOURCES = {
    # รูปทั่วไปที่ไม่ใช่ข้าว: imagenette (frgfm / leandrodevai) ; สำรองถ้า imagenette พังหมด: timm/oxford-iiit-pet (สัตว์เลี้ยงรวมหมา) + ethz/food101 (อาหาร)
    # (leandrodevai มาก่อน: เป็น parquet ล้วน; frgfm ต้นฉบับใช้สคริปต์เก่าที่ datasets รุ่นใหม่ไม่รองรับ)
    "imagenette":   ("imnet", [("leandrodevai/imagenette-320px-resplit", "320px"),
                               ("frgfm/imagenette", "320px"),
                               ("timm/oxford-iiit-pet", None),
                               ("ethz/food101", None)], True),
    "plantvillage": ("pv",    [("DScomp380/plant_village", None),              # ใบพืชที่ไม่ใช่ข้าว (Hughes & Salathe 2015) — mirror parquet มาก่อน
                               ("mohanty/PlantVillage", "color")], False),    # ต้นฉบับใช้สคริปต์ + data.zip ~800MB (fallback เดินโฟลเดอร์)
    "rice_leaf":    ("leaf",  [("sharmin3/Rice-Leaf-Disease", None)], False),  # ใบข้าวทุกคลาส -> other (ใช้ในโมเดลแมลง)
}


def hf_folder_images(repo: str, cfg: "str | None" = None, limit: "int | None" = None) -> list:
    """Fallback เมื่อ datasets อ่าน repo ไม่ได้ (เช่น raw zip ไม่มี dataset card, หรือ repo แบบ script):
    snapshot_download -> แตก *.zip ทุกไฟล์ลง data/_hf_raw/<repo>/<zip stem>/ (ข้ามถ้าแตกแล้ว)
    -> คืน list[Path] ของรูป .jpg/.jpeg/.png ทั้งใน dir ที่แตกและ snapshot (ชื่อคลาส = path.parent.name)
    ถ้าไม่เจอไฟล์รูปเลย -> อ่าน *.parquet ใน snapshot (ถ้าระบุ cfg เอาเฉพาะ path ที่มี cfg)
    แล้วคืน list[bytes] ของรูปจากคอลัมน์ image (struct{bytes,path}) สูงสุด `limit` รูป (ค่าเริ่มต้น 2000)"""
    import shutil, zipfile
    from huggingface_hub import snapshot_download

    kw = {"allow_patterns": [f"{cfg}/*", "*.zip", "*.json", "*.md", "*.py"]} if cfg else {}
    root = Path(snapshot_download(repo_id=repo, repo_type="dataset", **kw))
    raw = Path("data/_hf_raw") / repo.replace("/", "__")
    dirs = [raw, root]
    for zp in sorted(root.rglob("*.zip")):
        dest = raw / zp.stem
        if not dest.exists():
            tmp = dest.with_name(dest.name + ".partial")
            shutil.rmtree(tmp, ignore_errors=True)
            with zipfile.ZipFile(zp) as z:
                z.extractall(tmp)
            tmp.rename(dest)
    out, seen = [], set()
    for base in dirs:
        if not base.exists():
            continue
        for p in sorted(base.rglob("*")):
            if (p.suffix.lower() in (".jpg", ".jpeg", ".png") and p.is_file()
                    and not p.name.startswith(".") and "__MACOSX" not in p.parts):
                key = p.resolve()
                if key not in seen:
                    seen.add(key)
                    out.append(p)
    if out:
        return out

    # ไม่มีไฟล์รูป -> repo เก็บรูปเป็น parquet (เช่น imagenette) : ดึง bytes จากคอลัมน์ image
    import pyarrow.parquet as pq
    limit = limit or 2000
    files = [p for p in sorted(root.rglob("*.parquet"))
             if not cfg or cfg in p.relative_to(root).as_posix()]
    per_file = -(-limit // max(len(files), 1))          # โควตาต่อไฟล์ (ceil) กันได้แต่ไฟล์แรก
    for p in files:
        taken = 0
        pf = pq.ParquetFile(p)
        for batch in pf.iter_batches(batch_size=64):
            names = batch.schema.names
            col = "image" if "image" in names else next(
                (n for n in names if str(batch.schema.field(n).type).startswith("struct")
                 and "bytes" in [f.name for f in batch.schema.field(n).type]), None)
            if col is None:
                break
            for v in batch.column(col).to_pylist()[:16]:  # สุ่มกระจาย: เอาไม่เกิน 16 แถวต่อ batch
                b = v.get("bytes") if isinstance(v, dict) else None
                if b:
                    out.append(b)
                    taken += 1
                    if taken >= per_file or len(out) >= limit:
                        break
            if taken >= per_file or len(out) >= limit:
                break
        if len(out) >= limit:
            break
    return out


def fetch_negatives(out_dir: Path, budgets: dict) -> int:
    """ดาวน์โหลดรูป negative ('other') ลง out_dir (แฟลต) แล้วคืนจำนวนไฟล์ .jpg ทั้งหมดในโฟลเดอร์

    budgets = {ชื่อแหล่ง: จำนวนรูป}; ชื่อที่รองรับ: imagenette | plantvillage | rice_leaf | rice_pest
    ชื่อไฟล์: imnet_{i}.jpg / pv_{i}.jpg / leaf_{i}.jpg / pest_{i}.jpg (กันชนกันข้ามแหล่ง)
    imagenette เป็นแหล่งบังคับ (ถ้าพังจะ raise); แหล่งอื่นพังแค่เตือนดัง ๆ แล้วข้าม
    """
    import random, urllib.request, zipfile
    from datasets import load_dataset

    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    def _save(img, name: str) -> bool:
        """img = PIL image | dict {"bytes","path"} (HF Image) | bytes | Path/str"""
        try:
            import io
            if isinstance(img, dict):
                img = img.get("bytes") or img.get("path")
            if isinstance(img, (bytes, bytearray)):
                img = Image.open(io.BytesIO(img))
            elif isinstance(img, (str, Path)):
                img = Image.open(img)
            img.convert("RGB").save(out_dir / name, format="JPEG", quality=92)
            return True
        except Exception:
            return False

    def _img_col(ex: dict):
        """เลือกคอลัมน์รูป: 'image' ก่อน, ไม่มีก็คอลัมน์แรกที่เป็น PIL image หรือ dict ที่มี bytes"""
        if "image" in ex:
            return ex["image"]
        for v in ex.values():
            if hasattr(v, "convert") or (isinstance(v, dict) and v.get("bytes")):
                return v
        raise KeyError(f"ไม่พบคอลัมน์รูป ในคอลัมน์ {list(ex)}")

    def _stream(mirrors, prefix: str, n: int) -> int:
        def _via_datasets(repo, cfg, parquet):
            if parquet:                                  # เลี่ยง dataset script: อ่านไฟล์ parquet ตรง ๆ
                pat = f"hf://datasets/{repo}/{cfg}/*.parquet" if cfg else f"hf://datasets/{repo}/**/*.parquet"
                ds = load_dataset("parquet", data_files=pat, split="train", streaming=True)
            else:
                args = (repo, cfg) if cfg else (repo,)
                ds = load_dataset(*args, split="train", streaming=True)
            ds = ds.shuffle(seed=42, buffer_size=2000).take(n)
            got = 0
            try:
                for ex in ds:
                    if _save(_img_col(ex), f"{prefix}_{got}.jpg"):
                        got += 1
            except Exception as e:
                if not got:
                    raise
                print(f"  ⚠️ {repo}: stream หยุดกลางทาง ({type(e).__name__}: {e}) เก็บที่ได้ {got} รูป")
            return got

        def _via_folder(repo, cfg):
            items = hf_folder_images(repo, cfg, limit=n)
            random.Random(42).shuffle(items)
            got = 0
            for it in items:
                if got >= n:
                    break
                if _save(it, f"{prefix}_{got}.jpg"):
                    got += 1
            return got

        last_err = None
        for repo, cfg in mirrors:
            for tag, fn in (("a: datasets", lambda: _via_datasets(repo, cfg, False)),
                            ("b: parquet", lambda: _via_datasets(repo, cfg, True)),
                            ("c: folder", lambda: _via_folder(repo, cfg))):
                try:
                    got = fn()
                except Exception as e:                  # วิธีนี้พัง -> ลองวิธีถัดไป / mirror ถัดไป
                    last_err = e
                    print(f"  ⚠️ {repo} [{tag}]: {type(e).__name__}: {e}")
                    continue
                if got:
                    print(f"  ✓ {repo} สำเร็จด้วยวิธี ({tag}) ได้ {got} รูป")
                    return got
                last_err = RuntimeError(f"{repo} [{tag}] คืน 0 รูป")
                print(f"  ⚠️ {last_err}")
        raise RuntimeError(f"ทุก mirror ล้มเหลว: {last_err}")

    def _from_pest_zip(n: int) -> int:
        raw = NEG_CACHE_DIR / "rice_pest_raw"
        if not raw.exists():
            print("  ดาวน์โหลด Rice Pest Dataset จาก Zenodo (~66 MB, ไม่ต้อง login)...")
            NEG_CACHE_DIR.mkdir(parents=True, exist_ok=True)
            zp = NEG_CACHE_DIR / "rice_pest.zip"
            urllib.request.urlretrieve(ZENODO_PEST_URL, zp)
            with zipfile.ZipFile(zp) as z:
                z.extractall(raw)
            for sub in list(raw.rglob("*.zip")):         # เผื่อมี .zip ซ้อนข้างใน
                try:
                    with zipfile.ZipFile(sub) as z:
                        z.extractall(sub.parent / sub.stem)
                except Exception:
                    pass
        by_dir: dict = {}
        for p in sorted(raw.rglob("*")):
            if p.suffix.lower() in (".jpg", ".jpeg", ".png"):
                by_dir.setdefault(p.parent, []).append(p)
        rnd = random.Random(42)
        for v in by_dir.values():
            rnd.shuffle(v)
        got, order = 0, sorted(by_dir)                   # round-robin ทุกโฟลเดอร์สปีชีส์ให้ครบทั้ง 10 ชนิด
        print(f"  พบ {len(order)} โฟลเดอร์สปีชีส์")
        while got < n and any(by_dir.values()):
            for d in order:
                if got >= n:
                    break
                if by_dir[d]:
                    try:
                        if _save(Image.open(by_dir[d].pop()), f"pest_{got}.jpg"):
                            got += 1
                    except Exception:
                        pass
        return got

    stats: dict = {}
    for name, n in budgets.items():
        if not n:
            continue
        print(f"### negative: {name} (เป้า {n} รูป)")
        try:
            if name in _NEG_HF_SOURCES:
                prefix, mirrors, _req = _NEG_HF_SOURCES[name]
                stats[name] = _stream(mirrors, prefix, n)
            elif name == "rice_pest":
                stats[name] = _from_pest_zip(n)
            else:
                raise ValueError(f"ไม่รู้จักแหล่ง negative: {name}")
        except Exception as e:
            if name == "imagenette" or isinstance(e, ValueError):
                raise
            print(f"  ⚠️⚠️ คำเตือนดัง: ข้ามแหล่ง '{name}' ({type(e).__name__}: {e}) — other จะมีความหลากหลายน้อยลง")
            stats[name] = 0
        print(f"  -> ได้ {stats[name]} รูป")
    print("สรุปต่อแหล่ง:", stats)
    return len(list(out_dir.glob("*.jpg")))


NEG_HINT = (
    "The `other` (not-rice pest) class needs negative images in "
    "<LOCAL_DATA_DIR>/other/ (>= " + str(NEG_MIN_TOTAL) + "). Run section 3b of the companion "
    "notebook, or re-run with FETCH_NEGATIVES=true to download them (needs `pip install datasets`)."
)

print("=" * 60)
print("RiceSmart Pest Model — Training Pipeline")
print("=" * 60)
print(f"Target classes : {CLASSES}")
print(f"IMG_SIZE       : {IMG_SIZE}x{IMG_SIZE}")
print(f"BATCH_SIZE     : {BATCH_SIZE}")
print(f"Output dir     : {OUTPUT_DIR}")
print()


# %% Phase 1 — Load + verify dataset
def _normalize(name: str) -> str:
    """Lowercase, strip, spaces/hyphens → underscores."""
    return name.strip().lower().replace(" ", "_").replace("-", "_")


def _canonical(raw_name: str) -> str | None:
    """
    Convert a raw source class name to our canonical class ID via CLASS_ALIASES.
    Returns None if the class is out of scope (not an error — it will be dropped).
    """
    return CLASS_ALIASES.get(_normalize(raw_name))


def _check_class_coverage(dataset_classes: list[str]) -> dict[str, list[str]]:
    """
    Map each of our CLASSES to the list of raw source class names that alias to
    it. Aborts loudly if any canonical class has zero sources.
    Returns {canonical_class: [raw_source_class, ...]}.
    """
    canonical_to_raws: dict[str, list[str]] = {c: [] for c in CLASSES}
    out_of_scope: list[str] = []
    for raw in dataset_classes:
        canon = _canonical(raw)
        if canon is None:
            out_of_scope.append(raw)
        elif canon in canonical_to_raws:
            canonical_to_raws[canon].append(raw)

    print("\n### Dataset class mapping (via CLASS_ALIASES)")
    print(f"{'Canonical class':<30} {'Source(s)'}")
    print("-" * 72)
    missing: list[str] = []
    for our_class in CLASSES:
        raws = canonical_to_raws[our_class]
        if raws:
            print(f"{our_class:<30} {', '.join(raws)}")
        else:
            print(f"{our_class:<30} *** MISSING ***")
            missing.append(our_class)

    if out_of_scope:
        print(f"\n  Out-of-scope (will be dropped): {out_of_scope}")

    if missing:
        print()
        print("=" * 60)
        print("ABORT: The following required classes are MISSING (no images):")
        for m in missing:
            print(f"  - {m}")
        print()
        print(f"Source only covers {len(dataset_classes)} class dir(s)/label(s):")
        for i, c in enumerate(dataset_classes):
            print(f"  [{i}] {c}")
        print()
        print("RESOLUTION:")
        if "other" in missing:
            print(f"  {NEG_HINT}")
        print(f"  {FALLBACK_DATASET_HINT}")
        print("=" * 60)
        sys.exit(1)

    return canonical_to_raws


if USE_LOCAL_DATA:
    print(f"Mode: LOCAL DATA from {LOCAL_DATA_DIR}")

    if not LOCAL_DATA_DIR.exists():
        print(f"ERROR: LOCAL_DATA_DIR '{LOCAL_DATA_DIR}' does not exist.")
        print(f"  {FALLBACK_DATASET_HINT}")
        sys.exit(1)


    # Phase 1b (opt-in): fetch the `other` negatives when asked and not yet present.
    other_dir = LOCAL_DATA_DIR / "other"
    n_other_have = (sum(1 for q in other_dir.glob("*") if q.suffix.lower() in (".jpg", ".jpeg", ".png"))
                    if other_dir.exists() else 0)
    if FETCH_NEGATIVES and n_other_have < NEG_MIN_TOTAL:
        print(f"\n### Phase 1b — fetching `other` negatives into {other_dir} (have {n_other_have})")
        n_other_have = fetch_negatives(other_dir, NEG_PER_SOURCE)
        print(f"  `other` now has {n_other_have} images")
    elif FETCH_NEGATIVES:
        print(f"FETCH_NEGATIVES=true but {other_dir} already has {n_other_have} images — skipping download")

    found_dirs = sorted([d.name for d in LOCAL_DATA_DIR.iterdir() if d.is_dir()])
    print(f"Found class directories: {found_dirs}")

    canonical_to_raws = _check_class_coverage(found_dirs)

    # Build a list of (path, label_index) from local files. Multiple raw dirs
    # (e.g. the two borer species) may map to one canonical class — merge them.
    import random
    all_samples: list[tuple[Path, int]] = []
    dropped_count = 0
    for our_class, raw_dirs in canonical_to_raws.items():
        label_idx = CLASSES.index(our_class)
        class_images: list[Path] = []
        for raw_dir in raw_dirs:
            class_dir = LOCAL_DATA_DIR / raw_dir
            imgs = (
                list(class_dir.glob("*.jpg"))
                + list(class_dir.glob("*.jpeg"))
                + list(class_dir.glob("*.png"))
            )
            class_images.extend(imgs)
        for img_path in class_images:
            all_samples.append((img_path, label_idx))
        src_label = f"{raw_dirs}" if len(raw_dirs) > 1 else raw_dirs[0]
        print(f"  {our_class:<35} {len(class_images):>5} images  (from: {src_label})")

    # Report out-of-scope samples (dirs not in CLASS_ALIASES).
    for d in found_dirs:
        if _canonical(d) is None:
            out_dir = LOCAL_DATA_DIR / d
            out_imgs = (
                list(out_dir.glob("*.jpg"))
                + list(out_dir.glob("*.jpeg"))
                + list(out_dir.glob("*.png"))
            )
            dropped_count += len(out_imgs)
    if dropped_count:
        print(f"  (dropped {dropped_count} images from out-of-scope directories)")

    # A class dir that exists but is empty is as bad as a missing class.
    empty = [c for c in CLASSES
             if sum(1 for p, i in all_samples if i == CLASSES.index(c)) == 0]
    if empty:
        _check_class_coverage([])  # reuse the abort path for a clean message

    n_other_samples = sum(1 for _, i in all_samples if i == CLASSES.index("other"))
    if n_other_samples < NEG_MIN_TOTAL:
        print(f"ABORT: `other` has only {n_other_samples} images (< {NEG_MIN_TOTAL}).")
        print(f"  {NEG_HINT}")
        sys.exit(1)

    random.shuffle(all_samples)
    hf_dataset = None  # (HF mode removed — see the else branch below)

else:
    print("ERROR: HF mode (USE_LOCAL_DATA=false) is no longer supported.")
    print("  It loads ONE in-domain dataset only, so it cannot produce the 6th class")
    print("  `other` (the negative/OOD class the Dart OodGate relies on).")
    print("  Use LOCAL mode instead: run the companion notebook (section 3b) to export")
    print("  data incl. other/, or run  FETCH_NEGATIVES=true python train.py  with your")
    print("  in-domain images already under LOCAL_DATA_DIR/<class>/.")
    sys.exit(1)


# %% Phase 2 — Preprocess + split
import tensorflow as tf  # noqa: E402 — imported after dataset verification

# Images stay in raw [0,255]; MobileNetV2's [-1,1] normalisation is baked into
# the model as a Rescaling layer (Phase 3), so the on-device input contract is a
# plain uint8 tensor and the INT8 converter calibrates on [0,255].

print("\n### Phase 2 — Building tf.data.Dataset")

AUTOTUNE = tf.data.AUTOTUNE


def decode_pil_image(pil_img) -> np.ndarray:
    """Resize a PIL image to IMG_SIZE x IMG_SIZE, return float32 array [0,255]."""
    img = pil_img.convert("RGB").resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)
    return np.array(img, dtype=np.float32)


if USE_LOCAL_DATA:
    paths = [str(s[0]) for s in all_samples]
    labels = [s[1] for s in all_samples]

    def load_local_image(path_tensor, label):
        path = path_tensor.numpy().decode("utf-8")
        img = Image.open(path)
        arr = decode_pil_image(img)  # raw [0,255]; normalised inside the model
        return arr, label

    def tf_load_local(path, label):
        img, lbl = tf.py_function(
            load_local_image, [path, label], [tf.float32, tf.int32]
        )
        img.set_shape([IMG_SIZE, IMG_SIZE, 3])
        lbl.set_shape([])
        return img, lbl

    full_ds = (
        tf.data.Dataset.from_tensor_slices((paths, labels))
        .map(tf_load_local, num_parallel_calls=AUTOTUNE)
    )
    total = len(all_samples)
    n_train = int(total * 0.80)
    n_val = int(total * 0.10)
    n_test = total - n_train - n_val

    train_ds_raw = full_ds.take(n_train)
    val_ds_raw = full_ds.skip(n_train).take(n_val)
    test_ds_raw = full_ds.skip(n_train + n_val)


# Count per-class in each split and print summary
def count_classes(ds, name: str):
    counts = {c: 0 for c in CLASSES}
    for _, lbl in ds:
        counts[CLASSES[int(lbl)]] += 1
    total = sum(counts.values())
    print(f"\n  {name} split ({total} samples):")
    for c, n in counts.items():
        print(f"    {c:<35} {n:>5}")
    return total

print()
n_train_actual = count_classes(train_ds_raw, "Train")
n_val_actual = count_classes(val_ds_raw, "Val")
n_test_actual = count_classes(test_ds_raw, "Test")


def finalize_ds(ds, shuffle: bool = False):
    if shuffle:
        ds = ds.shuffle(buffer_size=1000, seed=42)
    return ds.batch(BATCH_SIZE).prefetch(AUTOTUNE)

train_ds = finalize_ds(train_ds_raw, shuffle=True)
val_ds = finalize_ds(val_ds_raw)
test_ds = finalize_ds(test_ds_raw)

train_ds_unbatched = train_ds_raw  # for representative dataset generation


# %% Phase 3 — Build model
print("\n### Phase 3 — Building MobileNetV2 model")

from tensorflow.keras import layers, Model  # noqa: E402
from tensorflow.keras.applications import MobileNetV2  # noqa: E402

# Strong augmentation to reduce the lab-to-field gap (robustness to lighting /
# angle / position / colour). Pests are photographed close-up on varied
# backgrounds, so this matters at least as much as it does for leaves.
data_augmentation = tf.keras.Sequential(
    [
        layers.RandomFlip("horizontal_and_vertical"),
        layers.RandomRotation(0.25),
        layers.RandomZoom(0.2),
        layers.RandomTranslation(0.1, 0.1),
        layers.RandomContrast(0.3),
        layers.RandomBrightness(0.3, value_range=(0.0, 255.0)),
    ],
    name="augmentation",
)

inputs = layers.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="input_image")
x = data_augmentation(inputs)
x = layers.Rescaling(1.0 / 127.5, offset=-1.0, name="normalize")(x)  # [0,255] → [-1,1]

base_model = MobileNetV2(
    weights="imagenet",
    include_top=False,
    input_shape=(IMG_SIZE, IMG_SIZE, 3),
)
base_model.trainable = False  # frozen for stage 1

x = base_model(x, training=False)
x = layers.GlobalAveragePooling2D(name="gap")(x)
x = layers.Dropout(0.3, name="dropout")(x)
outputs = layers.Dense(len(CLASSES), activation="softmax", name="predictions")(x)

model = Model(inputs, outputs, name="rice_pest_mobilenetv2")
model.summary(line_length=100)

print(f"\nBase model layers: {len(base_model.layers)}")
print(f"Total params: {model.count_params():,}")


# %% Phase 4 — Train (two stages)
print("\n### Phase 4 — Training")

early_stop = tf.keras.callbacks.EarlyStopping(
    monitor="val_accuracy", patience=5, restore_best_weights=True, verbose=1
)
reduce_lr = tf.keras.callbacks.ReduceLROnPlateau(
    monitor="val_loss", factor=0.5, patience=3, min_lr=1e-7, verbose=1
)
checkpoint_cb = tf.keras.callbacks.ModelCheckpoint(
    filepath="checkpoints/best_model.keras",
    monitor="val_accuracy",
    save_best_only=True,
    verbose=1,
)

os.makedirs("checkpoints", exist_ok=True)

print("\n--- Stage 1: head-only training ---")
model.compile(
    optimizer=tf.keras.optimizers.Adam(LEARNING_RATE_STAGE1),
    loss="sparse_categorical_crossentropy",
    metrics=["accuracy"],
)
history1 = model.fit(
    train_ds,
    validation_data=val_ds,
    epochs=EPOCHS_STAGE1,
    callbacks=[early_stop, reduce_lr, checkpoint_cb],
    verbose=1,
)

print("\n--- Stage 2: fine-tuning last 30 base layers ---")
base_model.trainable = True
for layer in base_model.layers[:-30]:
    layer.trainable = False

trainable_count = sum(1 for l in base_model.layers if l.trainable)
print(f"Trainable base layers: {trainable_count} / {len(base_model.layers)}")

model.compile(
    optimizer=tf.keras.optimizers.Adam(LEARNING_RATE_STAGE2),
    loss="sparse_categorical_crossentropy",
    metrics=["accuracy"],
)
early_stop2 = tf.keras.callbacks.EarlyStopping(
    monitor="val_accuracy", patience=5, restore_best_weights=True, verbose=1
)
history2 = model.fit(
    train_ds,
    validation_data=val_ds,
    epochs=EPOCHS_STAGE2,
    callbacks=[early_stop2, reduce_lr, checkpoint_cb],
    verbose=1,
)

print("\nTraining complete.")


# %% Phase 5 — Evaluate
print("\n### Phase 5 — Evaluation on test set")

from sklearn.metrics import (  # noqa: E402
    classification_report,
    confusion_matrix,
)

test_loss, test_acc = model.evaluate(test_ds, verbose=1)
print(f"\nTest accuracy (Keras): {test_acc:.4f}")
print(f"Test loss    (Keras): {test_loss:.4f}")

y_true, y_pred = [], []
for batch_imgs, batch_labels in test_ds:
    preds = model.predict(batch_imgs, verbose=0)
    y_pred.extend(np.argmax(preds, axis=1).tolist())
    y_true.extend(batch_labels.numpy().tolist())

print("\nPer-class metrics:")
report = classification_report(
    y_true, y_pred, target_names=CLASSES, output_dict=False
)
print(report)
report_dict = classification_report(
    y_true, y_pred, target_names=CLASSES, output_dict=True
)

cm = confusion_matrix(y_true, y_pred)
print("Confusion matrix (rows=true, cols=pred):")
print(f"Classes: {CLASSES}")
print(cm)

# OOD metrics — how well the model rejects non-domain images (the app rejects
# when p(other) >= 0.30; argmax == other is the stricter proxy measured here).
other_idx = CLASSES.index("other")
yt_arr, yp_arr = np.array(y_true), np.array(y_pred)
is_other = yt_arr == other_idx
if not is_other.any():
    print("ABORT: no `other` images in the test split — cannot measure OOD rejection.")
    sys.exit(1)
other_recall = float((yp_arr[is_other] == other_idx).mean())          # true other -> predicted other
false_reject_rate = float((yp_arr[~is_other] == other_idx).mean())    # true in-domain -> predicted other
in_domain_accuracy = float((yp_arr[~is_other] == yt_arr[~is_other]).mean())  # 5 original classes only
print(f"\nOOD other_recall      : {other_recall:.4f}")
print(f"OOD false_reject_rate : {false_reject_rate:.4f}")
print(f"In-domain accuracy    : {in_domain_accuracy:.4f}")


training_report = {
    "version": "1.1.0",
    "dataset": DATASET_NAME if not USE_LOCAL_DATA else str(LOCAL_DATA_DIR),
    "architecture": "MobileNetV2",
    "img_size": IMG_SIZE,
    "classes": CLASSES,
    "test_accuracy_keras": float(test_acc),
    "test_loss_keras": float(test_loss),
    "per_class_metrics": report_dict,
    "confusion_matrix": cm.tolist(),
    "ood_other_recall": other_recall,
    "ood_false_reject_rate": false_reject_rate,
    "in_domain_accuracy": in_domain_accuracy,
    "ood_negative_sources": ["frgfm/imagenette (320px)", "mohanty/PlantVillage (color)", "sharmin3/Rice-Leaf-Disease"],
    "train_samples": n_train_actual,
    "val_samples": n_val_actual,
    "test_samples": n_test_actual,
    "epochs_stage1": len(history1.history["loss"]),
    "epochs_stage2": len(history2.history["loss"]),
}
REPORT_PATH.write_text(json.dumps(training_report, indent=2))
print(f"\nSaved training report to {REPORT_PATH}")

if test_acc < MIN_TEST_ACCURACY:
    print()
    print("=" * 60)
    print(f"ABORT: Test accuracy {test_acc:.4f} is below minimum {MIN_TEST_ACCURACY:.2f}.")
    print("The model is not good enough to ship. Possible actions:")
    print("  - Increase EPOCHS_STAGE1 / EPOCHS_STAGE2")
    print("  - Add more / better-balanced images per class")
    print("  - Confusable pairs (planthoppers, stem borers) may need more data")
    print("=" * 60)
    sys.exit(1)


# %% Phase 6 — Convert to TFLite (INT8 quantized)
print("\n### Phase 6 — TFLite INT8 conversion")

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
tflite_path = OUTPUT_DIR / "rice_pest.tflite"

def representative_dataset_gen():
    count = 0
    for img, _ in train_ds_unbatched:
        if count >= REPRESENTATIVE_SAMPLES:
            break
        # `img` is float32 raw [0,255]; the converter derives INT8 quant params
        # from this range so the uint8 model input maps 0..255 → 0..255.
        img_batch = tf.expand_dims(img, axis=0)  # (1, 224, 224, 3)
        yield [img_batch]
        count += 1

print(f"Calibrating with {REPRESENTATIVE_SAMPLES} representative samples …")

converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
converter.representative_dataset = representative_dataset_gen
converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
converter.inference_input_type = tf.uint8     # mobile-friendly uint8 input
converter.inference_output_type = tf.float32  # keep softmax probs as float32

print("Converting …")
tflite_model = converter.convert()

tflite_path.write_bytes(tflite_model)
size_bytes = len(tflite_model)
size_mb = size_bytes / (1024 * 1024)
print(f"Saved: {tflite_path}  ({size_mb:.2f} MB, {size_bytes:,} bytes)")

if size_bytes > MAX_TFLITE_BYTES:
    print()
    print("=" * 60)
    print(f"ABORT: TFLite file size {size_mb:.2f} MB exceeds {MAX_TFLITE_BYTES/(1024*1024):.0f} MB limit.")
    print("Consider: pruning, weight clustering, or float16 quantization instead of INT8.")
    print("=" * 60)
    sys.exit(1)


# %% Phase 7 — Verify the .tflite
print("\n### Phase 7 — TFLite verification")

interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
interpreter.allocate_tensors()

input_details = interpreter.get_input_details()
output_details = interpreter.get_output_details()
print(f"TFLite input  : {input_details[0]['shape']}  dtype={input_details[0]['dtype']}")
print(f"TFLite output : {output_details[0]['shape']}  dtype={output_details[0]['dtype']}")

tflite_y_true, tflite_y_pred = [], []
for batch_imgs, batch_labels in test_ds:
    for img, label in zip(batch_imgs.numpy(), batch_labels.numpy()):
        # `img` is raw [0,255]; the INT8 input was calibrated on that same range,
        # so feed the pixels straight through as uint8.
        img_uint8 = np.clip(np.round(img), 0, 255).astype(np.uint8)
        img_input = np.expand_dims(img_uint8, axis=0)  # (1, 224, 224, 3)
        interpreter.set_tensor(input_details[0]["index"], img_input)
        interpreter.invoke()
        output = interpreter.get_tensor(output_details[0]["index"])[0]
        tflite_y_pred.append(int(np.argmax(output)))
        tflite_y_true.append(int(label))

tflite_acc = sum(p == t for p, t in zip(tflite_y_pred, tflite_y_true)) / len(tflite_y_true)
print(f"\nTFLite test accuracy : {tflite_acc:.4f}")
print(f"Keras  test accuracy : {test_acc:.4f}")
acc_drop = test_acc - tflite_acc
print(f"Accuracy drop (INT8) : {acc_drop:.4f}")

if acc_drop > MAX_QUANTIZATION_DROP:
    print()
    print("=" * 60)
    print(f"ABORT: INT8 quantization caused {acc_drop:.4f} accuracy drop (limit: {MAX_QUANTIZATION_DROP}).")
    print("Actions:")
    print("  - Increase REPRESENTATIVE_SAMPLES for better calibration")
    print("  - Try float16 quantization instead of full INT8")
    print("=" * 60)
    sys.exit(1)

training_report["test_accuracy_tflite"] = float(tflite_acc)
training_report["tflite_size_mb"] = round(size_mb, 2)
training_report["tflite_size_bytes"] = size_bytes
training_report["accuracy_drop_int8"] = round(float(acc_drop), 4)
REPORT_PATH.write_text(json.dumps(training_report, indent=2))


# %% Phase 8 — Write labels.txt
print("\n### Phase 8 — Writing pest_labels.txt")

labels_path = OUTPUT_DIR / "pest_labels.txt"
labels_path.write_text("\n".join(CLASSES) + "\n")
print(f"Written: {labels_path}")
print("Contents:")
for i, c in enumerate(CLASSES):
    print(f"  [{i}] {c}")

print()
print("=" * 60)
print(f"  Model:  assets/models/rice_pest.tflite ({size_mb:.1f} MB)")
print(f"  Labels: assets/models/pest_labels.txt ({len(CLASSES)} classes)")
print(f"  Test accuracy: {test_acc:.4f} (Keras) / {tflite_acc:.4f} (TFLite)")
print()
print(f"Labels now end with `other` (index {CLASSES.index('other')}): the Dart OodGate treats a label named")
print("`other` as \"not a rice pest\" and rejects when argmax == other or p(other) >= 0.30.")
print("Check training_report.json: ood_other_recall, ood_false_reject_rate, in_domain_accuracy.")
print()
print("Next steps:")
print("  git add assets/models/rice_pest.tflite \\")
print("          assets/models/pest_labels.txt \\")
print("          ml/pest_model/training_report.json")
print("  git commit -m 'feat(ml): add INT8 MobileNetV2 rice pest TFLite model'")
print("=" * 60)
