# RiceSmart Pest Model — Training Pipeline

Trains a **MobileNetV2** classifier on rice-pest images and exports a quantized
**INT8 TFLite** model for on-device inference. It mirrors `ml/disease_model/`
exactly — same architecture, same uint8 [0,255] input contract, same INT8
export — so the app's `pest_inference_service.dart` runs it with **no Dart
changes**.

**Classes (5):** `brown_planthopper` · `rice_stem_borer` · `rice_leaffolder` ·
`rice_leafhopper` · `rice_gall_midge` — all present in the IP102 rice subset.

Outputs:

```
assets/models/rice_pest.tflite   — INT8 TFLite model (< 15 MB hard limit)
assets/models/pest_labels.txt    — 5 class IDs in model output order
ml/pest_model/training_report.json — accuracy + confusion matrix + per-class F1
```

---

## Data — all 5 classes in one no-login download

Primary source is the **Zenodo "Rice Pest Dataset"**
([DOI 10.5281/zenodo.8418217](https://zenodo.org/records/8418217), 3,156 images,
10 species-named folders, ~66 MB). It **downloads directly — no login, no token**
(same frictionless flow as the disease model). The 10 folders map to our 5 classes
via `CLASS_ALIASES`:

| Our class | Zenodo folder(s) |
|-----------|------------------|
| `brown_planthopper` | "Brown planthopper" |
| `rice_stem_borer` | "Asiatic rice borer" + "Yellow rice borer" (collapsed) |
| `rice_leaffolder` | "Rice leaf roller" |
| `rice_leafhopper` | "Rice leaf hopper" (Green Rice Leafhopper — tungro vector) |
| `rice_gall_midge` | "Rice gall midge" (แมลงบั่ว / silver shoot) |

The dataset's other classes (leaf caterpillar, paddy stem maggot, water weevil,
small brown planthopper) are **dropped** (map to None via `CLASS_ALIASES`).
`train.py` Phase 1 still **aborts loudly** if any of the 5 ends up with zero images.

> Larger alternate source: **IP102** (Kaggle `rtlmhjbn/ip02-dataset`, 75k images) —
> its rice subset also covers all 5, mapped by the same aliases or the 0-indexed
> `IP102_LABEL_TO_CANON` (rice idx 0,3,4,5,7,11). Needs a `kaggle.json` token.

> These 5 were chosen because they all have abundant IP102 data. Two earlier
> classes were swapped out for lack of a usable dataset: `rice_bug` (มวนข้าว) and
> `golden_apple_snail` (หอยเชอรี่ — a mollusc, absent from an insect dataset).
> To add either back you'd need a separate source (Roboflow / iNaturalist / GBIF)
> and matching entries in `CanonicalLabels.pests` + `pests.json`.

Aim for **≥ ~300 images/class** for a usable model.

---

## Data layout (LOCAL mode — default)

```
ml/pest_model/data/rice_pest/
  brown_planthopper/*.jpg
  rice_stem_borer/*.jpg        # or two dirs: asiatic_rice_borer/ + yellow_rice_borer/
  rice_leaffolder/*.jpg        # or rice_leaf_roller/
  rice_leafhopper/*.jpg
  rice_gall_midge/*.jpg
```

Folder names are matched via `CLASS_ALIASES` in `train.py`, so IP102's own class
names (e.g. `asiatic rice borer`, `rice leaf roller`) work too — the two borer
species merge into `rice_stem_borer` automatically. Any folder that isn't one of
our classes is dropped with a count.

---

## Run — Google Colab (recommended)

Use **`train_pest_colab.ipynb`** (in this folder) — fully self-contained, same as
the disease notebook:

1. Open it in [Google Colab](https://colab.research.google.com/) (File → Upload notebook).
2. **Runtime → Change runtime type → `T4 GPU`** → Save.
3. **Runtime → Run all.**
4. ~45–75 min later it downloads `rice_pest.tflite`, `pest_labels.txt`, and
   `training_report.json` automatically.

Cell 3 downloads IP102, maps its rice classes → our 5 (by class name if the
mirror exposes names, else by the official 0-indexed `IP102_LABEL_TO_CANON`),
exports to `data/rice_pest/<class>/`, and **aborts if any class is empty**. The
rest of the notebook is the same pipeline as `train.py`.

(`train.py` also has `# %%` cell markers if you prefer the plain-script form.)

## Run — local machine

TensorFlow 2.15 needs **Python 3.9–3.11** (no 3.12/3.13 wheels). On Apple
Silicon use `tensorflow-macos`.

```bash
cd rice-smart/ml/pest_model
pip install -r requirements.txt
# lay images out under ./data/rice_pest/<class>/ (see above), then:
python train.py                 # LOCAL mode (default)
# or best-effort HF pull of IP102 (fills only the 3 IP102 classes):
USE_LOCAL_DATA=false python train.py
```

---

## Pipeline stages (train.py)

1. Load + verify all 5 classes have images (**aborts loudly** if any is missing).
2. Build `tf.data` datasets, 80/10/10 split.
3. MobileNetV2 + augmentation + `Rescaling` front-end (input stays uint8 [0,255]),
   5-way softmax head.
4. Two-stage training: head-only (10 ep), then fine-tune last 30 base layers (20 ep).
5. Evaluate: test accuracy, per-class P/R/F1, confusion matrix. Aborts if accuracy
   **< 0.70** (lower than disease's 0.80 — look-alike species are harder).
6. Convert to INT8 TFLite (uint8 input, float32 output). Aborts if > 15 MB.
7. Verify TFLite accuracy vs Keras (aborts if INT8 drop > 2 pp).
8. Write `pest_labels.txt`.

---

## After training

1. Check `training_report.json`: test accuracy ≥ 0.70, INT8 drop ≤ 0.02. Watch
   the confusion matrix for planthopper/stem-borer mix-ups.
2. Drop `rice_pest.tflite` + `pest_labels.txt` into `assets/models/`.
   `pubspec.yaml` already bundles that folder, and `pest_inference_service.dart`
   loads them at runtime — **no Dart changes needed**. (Until the files exist the
   app shows "ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง" instead of crashing.)
3. `flutter run`, scan a sample of each class, confirm the Thai names.
4. Commit the model + labels + report; open a PR.

---

## Attribution

Rice-pest images from **IP102** (Wu et al., CVPR 2019) — https://github.com/xpwu95/IP102.
Cite it in the thesis and the in-app About / Licenses screen.
