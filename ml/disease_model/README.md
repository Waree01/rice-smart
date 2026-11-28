# RiceSmart Disease Model — Training Pipeline

Trains a **MobileNetV2** classifier on rice-leaf disease images and exports a
quantized **INT8 TFLite** model for on-device inference in the RiceSmart app.

**Classes (6 = 5 + `other`):** `rice_blast` · `brown_spot` · `bacterial_leaf_blight` ·
`tungro` · `healthy` · `other` (not a rice leaf — see the OOD section below)

Outputs:

```
assets/models/rice_disease.tflite   — INT8 TFLite model (< 15 MB hard limit)
assets/models/disease_labels.txt    — 6 class IDs in model output order (last = `other`)
ml/disease_model/training_report.json — accuracy + confusion matrix + per-class F1
```

---

## Dataset

[`anthony2261/paddy-disease-classification`](https://huggingface.co/datasets/anthony2261/paddy-disease-classification)
(Paddy Doctor) — 10,407 images, real field photos; all 5 of our classes are
present (its extra classes are dropped by `CLASS_ALIASES`). Merged with
[`sharmin3/Rice-Leaf-Disease`](https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease)
(7,420 images, clean single-leaf domain) by the Colab notebook to reduce the
lab-to-field gap. Both auto-download via `datasets.load_dataset` — **no login, no
manual upload**. `CLASS_ALIASES` in `train.py` maps the datasets' names onto our
canonical class IDs.

> Cite both datasets in the thesis and the in-app About screen; verify licenses
> before any commercial release.

---

## Recommended: Google Colab (one click)

Use **`train_disease_colab.ipynb`** (in this folder). It is fully self-contained.

1. Open the notebook in [Google Colab](https://colab.research.google.com/) (File → Upload notebook).
2. **Runtime → Change runtime type → `T4 GPU`** → Save.
3. **Runtime → Run all.**
4. ~35–60 min later it downloads `rice_disease.tflite`, `disease_labels.txt`, and
   `training_report.json` automatically.

No repo clone, no GitHub token, no dataset upload required — the notebook downloads
the dataset itself.

---

## Alternative: local machine

TensorFlow 2.15 requires **Python 3.9–3.11** (do NOT use 3.12/3.13 — no TF 2.15 wheels).
On Apple Silicon use `tensorflow-macos`.

```bash
cd rice-smart/ml/disease_model

# create a 3.11 env (example with pyenv/venv), then:
pip install -r requirements.txt        # or: pip install tensorflow-macos==2.15 tensorflow-metal ...

# LOCAL mode expects images at ./data/rice_disease/<class>/*.jpg, INCLUDING other/
# (6 folders). The Colab notebook's Cell 3 / section 3b shows how to export them.
# Missing other/? let the script download it (needs `datasets`):
FETCH_NEGATIVES=true python train.py
# (USE_LOCAL_DATA=false / HF mode is disabled: it cannot produce `other`.)
```

Both `train.py` and the notebook run the same pipeline; the notebook just wraps the
download/export/download steps for Colab.

---

## Pipeline stages (train.py)

1. Load + verify the 6 classes are all present (incl. >= 300 `other` images) (aborts loudly if any is missing).
2. Build `tf.data` datasets, 80/10/10 split.
3. MobileNetV2 with an augmentation + `Rescaling` front-end (input stays uint8 [0,255]) and a 6-way softmax head.
4. Two-stage training: head-only (10 ep), then fine-tune last 30 base layers (20 ep).
   Early stopping + LR reduction.
5. Evaluate: test accuracy, per-class precision/recall/F1, confusion matrix,
   plus OOD metrics (`ood_other_recall`, `ood_false_reject_rate`, `in_domain_accuracy`).
   Aborts if accuracy < 0.80.
6. Convert to INT8 TFLite (uint8 input, float32 output). Aborts if > 15 MB.
7. Verify TFLite accuracy vs Keras (aborts if INT8 drop > 2 pp).
8. Write `disease_labels.txt` (6 lines).

---

## Out-of-distribution rejection (`other` class)

A plain 5-way softmax has no "none of the above": a dog photo would still get a
confident in-domain label. The model therefore has a **6th class `other`**
(= not a rice leaf), appended **last** so indices 0–4 are unchanged and the labels
file gains a 6th line `other`.

Negatives are public, no login, and streamed with
`datasets.load_dataset(..., streaming=True)` (we never download whole datasets):

| Source | Budget | Why |
|--------|-------:|-----|
| [`frgfm/imagenette`](https://huggingface.co/datasets/frgfm/imagenette) (320px; Jeremy Howard / fast.ai) | 1200 | generic photos: dogs, church, garbage truck… |
| [`mohanty/PlantVillage`](https://huggingface.co/datasets/mohanty/PlantVillage) `color` (Hughes & Salathé, 2015; fallback mirror `DScomp380/plant_village`) | 700 | leaves of other plants (PlantVillage has **no rice**, so all of it is a valid negative) |
| Zenodo Rice Pest Dataset ([DOI 10.5281/zenodo.8418217](https://zenodo.org/records/8418217)), all 10 species | 600 | an insect photo taken in disease mode must be rejected |

Budgets: `NEG_PER_SOURCE = {"imagenette": 1200, "plantvillage": 700, "rice_pest": 600}` (~2,500 ≈ `MAX_PER_CLASS`); edit `NEG_PER_SOURCE` to change. PlantVillage is optional (skipped with a loud warning if both mirrors fail); imagenette is required.
Images are saved as RGB JPEG q92 into `data/rice_disease/<split>/other/` (names `imnet_*`,
`pv_*`, `pest_*`), split 80/10/10 per source. The pipeline aborts if
`other` has fewer than 300 images.

Where it is produced:

- **Colab notebook:** section 3b of the export cell does it automatically.
- **`train.py` (LOCAL mode):** reads `data/rice_disease/other/` like any class folder. Add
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
rice leaf" and rejects (UI: "ไม่สามารถระบุได้") when `argmax == other` **or**
`p(other) >= 0.30`. No index is hard-coded; labels are read from the labels file.

---

## Expected runtime

| Hardware | Total (30 epochs, early stopping may shorten) |
|----------|-----------------------------------------------|
| Colab T4 (free) | ~35–60 min |
| Colab A100 | ~15–20 min |

---

## After training

1. Check `training_report.json`: test accuracy ≥ 0.80, INT8 drop ≤ 0.02, and the
   OOD metrics (`ood_other_recall`, `ood_false_reject_rate`, `in_domain_accuracy`).
2. Drop `rice_disease.tflite` + `disease_labels.txt` into `assets/models/`.
3. Wire `_runModel` in
   `lib/features/disease_detection/services/disease_inference_service.dart`
   to a real `Interpreter.fromAsset(...)` call (input uint8 [0,255], argmax over
   the float32 softmax, map index → `disease_labels.txt`).
4. Commit the model + labels + report; open a PR.

---

## Attribution

Trained on **sharmin3/Rice-Leaf-Disease** (HuggingFace Datasets):
https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease

Also cite the `other`-class negatives: Imagenette (Jeremy Howard / fast.ai),
PlantVillage (Hughes & Salathé, arXiv:1511.08060, 2015), and the Zenodo Rice Pest
Dataset (DOI 10.5281/zenodo.8418217).

Include these citations in the thesis and the in-app About / Licenses screen.
