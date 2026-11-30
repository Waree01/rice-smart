# RiceSmart Pest Model — Training Pipeline

Trains a **MobileNetV2** classifier on rice-pest images and exports a quantized
**INT8 TFLite** model for on-device inference. It mirrors `ml/disease_model/`
exactly — same architecture, same uint8 [0,255] input contract, same INT8
export. The app's `pest_inference_service.dart` reads the labels file at runtime
and its `OodGate` already handles the trailing `other` label (see the OOD section
below), so dropping the new files in needs no index changes.

**Classes (6 = 5 + `other`):** `brown_planthopper` · `rice_stem_borer` ·
`rice_leaffolder` · `rice_leafhopper` · `rice_gall_midge` · `other` (not a rice
pest — see the OOD section below). The 5 pests are all present in the IP102 rice subset.

Outputs:

```
assets/models/rice_pest.tflite   — INT8 TFLite model (< 15 MB hard limit)
assets/models/pest_labels.txt    — 6 class IDs in model output order (last = `other`)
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

Aim for **≥ ~300 images/class** for a usable model. (`other` has its own
sources — see "Out-of-distribution rejection" below.)

---

## Data layout (LOCAL mode — default)

```
ml/pest_model/data/rice_pest/
  brown_planthopper/*.jpg
  rice_stem_borer/*.jpg        # or two dirs: asiatic_rice_borer/ + yellow_rice_borer/
  rice_leaffolder/*.jpg        # or rice_leaf_roller/
  rice_leafhopper/*.jpg
  rice_gall_midge/*.jpg
  other/*.jpg                  # NEW: negatives (>= 300), see the OOD section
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
exports to `data/rice_pest/<class>/`, and **aborts if any class is empty**. Section 3b
of the same cell then adds the `other` class (negatives, see below). The
rest of the notebook is the same pipeline as `train.py`.

(`train.py` also has `# %%` cell markers if you prefer the plain-script form.)

## Run — local machine

TensorFlow 2.15 needs **Python 3.9–3.11** (no 3.12/3.13 wheels). On Apple
Silicon use `tensorflow-macos`.

```bash
cd rice-smart/ml/pest_model
pip install -r requirements.txt
# lay images out under ./data/rice_pest/<class>/ (see above), then:
python train.py                 # LOCAL mode (default); needs other/ too
# no other/ yet? let the script download it (needs `datasets`):
FETCH_NEGATIVES=true python train.py
# (USE_LOCAL_DATA=false / HF mode is disabled: it cannot produce `other`.)
```

---

## Pipeline stages (train.py)

1. Load + verify all 6 classes have images (incl. >= 300 `other`) (**aborts loudly** if any is missing).
2. Build `tf.data` datasets, 80/10/10 split.
3. MobileNetV2 + augmentation + `Rescaling` front-end (input stays uint8 [0,255]),
   6-way softmax head.
4. Two-stage training: head-only (10 ep), then fine-tune last 30 base layers (20 ep).
5. Evaluate: test accuracy, per-class P/R/F1, confusion matrix, plus OOD metrics
   (`ood_other_recall`, `ood_false_reject_rate`, `in_domain_accuracy`). Aborts if accuracy
   **< 0.70** (lower than disease's 0.80 — look-alike species are harder).
6. Convert to INT8 TFLite (uint8 input, float32 output). Aborts if > 15 MB.
7. Verify TFLite accuracy vs Keras (aborts if INT8 drop > 2 pp).
8. Write `pest_labels.txt` (6 lines).

---

## Out-of-distribution rejection (`other` class)

A plain 5-way softmax has no "none of the above": a dog photo would still get a
confident in-domain label. The model therefore has a **6th class `other`**
(= not a rice pest), appended **last** so indices 0–4 are unchanged and the labels
file gains a 6th line `other`.

Negatives are public, no login, and streamed with
`datasets.load_dataset(..., streaming=True)` (we never download whole datasets):

| Source | Budget | Why |
|--------|-------:|-----|
| [`frgfm/imagenette`](https://huggingface.co/datasets/frgfm/imagenette) (320px; Jeremy Howard / fast.ai) | 350 | generic photos: dogs, church, garbage truck… |
| [`mohanty/PlantVillage`](https://huggingface.co/datasets/mohanty/PlantVillage) `color` (Hughes & Salathé, 2015; fallback mirror `DScomp380/plant_village`) | 150 | leaves of other plants (no rice, no pests of interest) |
| [`sharmin3/Rice-Leaf-Disease`](https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease), all classes incl. healthy | 250 | a rice-leaf photo taken in pest mode must be rejected |

Budgets: `NEG_PER_SOURCE = {"imagenette": 350, "plantvillage": 150, "rice_leaf": 250}` (~750 ≈ one pest class; the 5 pest classes have ~230–740 images each); edit `NEG_PER_SOURCE` to change. PlantVillage and rice_leaf are optional (skipped with a loud warning on failure); imagenette is required.
Images are saved as RGB JPEG q92 into `data/rice_pest/<split>/other/` (names `imnet_*`,
`pv_*`, `leaf_*`), split 80/10/10 per source. The pipeline aborts if
`other` has fewer than 300 images.

Where it is produced:

- **Colab notebook:** section 3b of the export cell does it automatically.
- **`train.py` (LOCAL mode):** reads `data/rice_pest/other/` like any class folder. Add
  `FETCH_NEGATIVES=true` to download negatives into it when it has < 300 images
  (default off). `fetch_negatives()` is the same code as the notebook.
- **HF mode (`USE_LOCAL_DATA=false`) is disabled** — it loads one in-domain dataset
  and cannot produce `other`; the script exits with an explanation.

New `training_report.json` fields (version `1.1.0`):

| Key | Meaning |
|-----|---------|
| `ood_other_recall` | fraction of true-`other` test images predicted `other` |
| `ood_false_reject_rate` | fraction of true in-domain test images predicted `other` (lower is better) |
| `in_domain_accuracy` | accuracy over the 5 original classes only (rows whose true label is `other` ignored) |
| `ood_negative_sources` | list of the negative sources used |

`MIN_TEST_ACCURACY` still gates on overall test accuracy (now including `other`).

**App side:** the Dart `OodGate` treats a label literally named `other` as "not a
rice pest" and rejects (UI: "ไม่สามารถระบุได้") when `argmax == other` **or**
`p(other) >= 0.30`. No index is hard-coded; labels are read from the labels file.

---

## After training

1. Check `training_report.json`: test accuracy ≥ 0.70, INT8 drop ≤ 0.02. Watch
   the confusion matrix for planthopper/stem-borer mix-ups, and the OOD metrics.
2. Drop `rice_pest.tflite` + `pest_labels.txt` into `assets/models/`.
   `pubspec.yaml` already bundles that folder, and `pest_inference_service.dart`
   loads them at runtime. The Dart side already handles the `other` label via
   `OodGate` (reject when `argmax == other` or `p(other) >= 0.30`), so **no Dart
   changes are needed**. (Until the files exist the
   app shows "ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง" instead of crashing.)
3. `flutter run`, scan a sample of each class, confirm the Thai names.
4. Commit the model + labels + report; open a PR.

---

## Attribution

Rice-pest images from **IP102** (Wu et al., CVPR 2019) — https://github.com/xpwu95/IP102.
Also cite the `other`-class negatives: Imagenette (Jeremy Howard / fast.ai),
PlantVillage (Hughes & Salathé, arXiv:1511.08060, 2015) and
`sharmin3/Rice-Leaf-Disease`. Cite all of them in the thesis and the in-app About /
Licenses screen.
