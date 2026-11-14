# Datasets

The on-device ML models shipped with RiceSmart are currently mocks.
Before the thesis defence they need to be swapped for real TFLite
weights. This doc lists the dataset sources and layouts expected by the
training scripts in `scripts/`.

## Rice disease classification (MobileNetV2)

### Layout

```
data/rice_disease/
├── rice_blast/*.jpg
├── brown_spot/*.jpg
├── bacterial_leaf_blight/*.jpg
├── tungro/*.jpg
└── healthy/*.jpg
```

Folder names MUST match the `id` field in `assets/knowledge_base/diseases.json`.

### Source (canonical)

| Source | URL | Notes |
| ------ | --- | ----- |
| `sharmin3/Rice-Leaf-Disease` (HuggingFace) | https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease | 7,420 images, 5 classes (Bacterial Blight, Blast, Brown Spot, Healthy, Tungro), single source. Auto-downloads, no auth. **Used by the pipeline.** |
| Author-collected (future) | Field photos from Sukhothai / Phichit provinces | Optional Thai images to fine-tune / evaluate domain robustness |

### Training

Canonical pipeline lives in **`ml/disease_model/`** (not `scripts/`):

- **Colab (recommended):** open `ml/disease_model/train_disease_colab.ipynb`, set a T4 GPU, Run all.
- **Local:** see `ml/disease_model/README.md` (needs Python 3.9–3.11 + TF 2.15).

Expected wall-clock: ~35–60 min on a Colab T4.

### Validation targets (thesis)

- Per-class precision / recall
- Confusion matrix (use `sklearn.metrics.confusion_matrix`)
- Top-1 accuracy ≥ 85% on held-out 20%
- Model size ≤ 20 MB after TFLite conversion

---

## Rice pest identification (MobileNetV2 INT8 classifier)

Same architecture and on-device contract as the disease model — an image
**classifier** (one pest per photo), not a YOLO detector. Trained by
`ml/pest_model/train.py`; see `ml/pest_model/README.md` for the full runbook.

### Layout

Image-folder classification format (`LOCAL` mode, the default):

```
ml/pest_model/data/rice_pest/
├── brown_planthopper/*.jpg
├── rice_stem_borer/*.jpg      # or asiatic_rice_borer/ + yellow_rice_borer/
├── rice_leaffolder/*.jpg      # or rice_leaf_roller/
├── rice_leafhopper/*.jpg
└── rice_gall_midge/*.jpg
```

Folder names are matched via `CLASS_ALIASES` in `train.py`, so IP102's own class
names work directly. **Classes (5):** `brown_planthopper`, `rice_stem_borer`,
`rice_leaffolder`, `rice_leafhopper`, `rice_gall_midge` — all present in the
IP102 rice subset.

### Sources

| Source | URL | Notes |
| ------ | --- | ----- |
| Zenodo Rice Pest Dataset (primary) | https://zenodo.org/records/8418217 (DOI 10.5281/zenodo.8418217) | 3,156 images, 10 species-named folders, ~66 MB. Direct download, **no login/token**. All 5 of our classes present. Used by `train_pest_colab.ipynb` |
| IP102 Pest Dataset (alternate) | Kaggle `rtlmhjbn/ip02-dataset` (mirror of https://github.com/xpwu95/IP102) | 75k images, 102 classes; rice subset covers all 5 (0-indexed idx 0,3,4,5,7,11). Needs a `kaggle.json` token |
| IRRI Pest Gallery | http://www.knowledgebank.irri.org/ | Photo reference for manual labeling |
| Author-collected | Own Thai field photos | Optional, to reduce the lab-to-field gap |

> Earlier drafts included `rice_bug` and `golden_apple_snail`; both were dropped
> for lack of a usable classification dataset (the snail is a mollusc, absent from
> insect datasets). Adding either back needs a separate source (Roboflow /
> iNaturalist / GBIF).

### Training

```bash
pip install -r ml/pest_model/requirements.txt
python ml/pest_model/train.py            # LOCAL mode (default)
```

Recommended: run on Colab (T4 GPU), same as the disease model. Expected ~45–75 min.

### Validation targets (thesis)

- Top-1 accuracy ≥ 0.70 (look-alike species; abort threshold in `train.py`)
- Per-class precision / recall / F1 + confusion matrix (watch planthopper vs
  leafhopper and the two borers)
- Model size ≤ 15 MB after INT8 quantization; INT8 accuracy drop ≤ 2 pp

---

## Wiring the models into the app

Both inference services are **already wired to real TFLite** (uint8 224×224×3
input, argmax over a float32 softmax, labels read at runtime). Nothing to code —
just drop the trained artifacts into `assets/models/` (already bundled by
`pubspec.yaml`):

- **Disease:** `rice_disease.tflite` + `disease_labels.txt` — present and working.
- **Pest:** `rice_pest.tflite` + `pest_labels.txt` — produced by
  `ml/pest_model/train.py`. Until they exist, `pest_inference_service.dart`
  shows "ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง" instead of crashing.

After dropping in a new model: bump the app version in `pubspec.yaml`,
`flutter run`, and scan a sample of each class to confirm the Thai labels.

---

## LLM benchmark questions

The `assets/knowledge_base/benchmark_questions.json` file holds a 15-item
Thai agricultural Q&A set used by the in-app LLM Benchmark screen. Growing
this to 50–100 items will strengthen the thesis's comparative results.
Each question should include:

- `id` — short stable id (`q16`, `q17`, ...)
- `category` — disease / pest / fertilizer / water / seed / weather / cost / harvest / soil
- `question` — free-text Thai
- `expected_keywords` — 3–6 discriminating terms the "good" answer should mention

Human evaluation (rate answers 1-5 for *accuracy*, *fluency*, *actionability*)
can be layered on top of the keyword-coverage score already computed.
