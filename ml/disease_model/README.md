# RiceSmart Disease Model — Training Pipeline

Trains a **MobileNetV2** classifier on rice-leaf disease images and exports a
quantized **INT8 TFLite** model for on-device inference in the RiceSmart app.

**Classes (5):** `rice_blast` · `brown_spot` · `bacterial_leaf_blight` ·
`tungro` · `healthy`

Outputs:

```
assets/models/rice_disease.tflite   — INT8 TFLite model (< 15 MB hard limit)
assets/models/disease_labels.txt    — 5 class IDs in model output order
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

# LOCAL mode expects images at ./data/rice_disease/<class>/*.jpg
# The Colab notebook's Cell 3 shows how to export the HF dataset into that layout,
# or run straight from the Hub:
USE_LOCAL_DATA=false python train.py
```

Both `train.py` and the notebook run the same pipeline; the notebook just wraps the
download/export/download steps for Colab.

---

## Pipeline stages (train.py)

1. Load + verify the 5 classes are all present (aborts loudly if any is missing).
2. Build `tf.data` datasets, 80/10/10 split.
3. MobileNetV2 with an augmentation + `Rescaling` front-end (input stays uint8 [0,255]) and a 5-way softmax head.
4. Two-stage training: head-only (10 ep), then fine-tune last 30 base layers (20 ep).
   Early stopping + LR reduction.
5. Evaluate: test accuracy, per-class precision/recall/F1, confusion matrix.
   Aborts if accuracy < 0.80.
6. Convert to INT8 TFLite (uint8 input, float32 output). Aborts if > 15 MB.
7. Verify TFLite accuracy vs Keras (aborts if INT8 drop > 2 pp).
8. Write `disease_labels.txt`.

---

## Expected runtime

| Hardware | Total (30 epochs, early stopping may shorten) |
|----------|-----------------------------------------------|
| Colab T4 (free) | ~35–60 min |
| Colab A100 | ~15–20 min |

---

## After training

1. Check `training_report.json`: test accuracy ≥ 0.80, INT8 drop ≤ 0.02.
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

Include this citation in the thesis and the in-app About / Licenses screen.
