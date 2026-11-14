# Disease Detection Model Card

## Decisions log

| Decision | Choice | Rationale |
|---|---|---|
| Class set | `rice_blast`, `brown_spot`, `bacterial_leaf_blight`, `tungro`, `healthy` | 5 economically important Thai rice conditions that all have real training data from a single source. `sheath_blight` was dropped (data bottleneck — see below) and `tungro` added in its place. |
| Dataset source | [`sharmin3/Rice-Leaf-Disease`](https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease) (HuggingFace, 7,420 images) | Single-source, 5 classes map 1:1 onto our set, includes `healthy`, auto-downloads via `load_dataset` (no auth), consistent capture domain (avoids a "healthy is trivially separable" domain-shift artifact). |
| `sheath_blight` dropped | Replaced by `tungro` | `sheath_blight` + `healthy` together are rare in clean public datasets; keeping it would leave one class starved and drag down overall accuracy. Logged as thesis Future Work. |
| Training entry point | `ml/disease_model/train_disease_colab.ipynb` (Colab) / `ml/disease_model/train.py` (local/reference) | The notebook is self-contained (download → export → train → export TFLite → download). `train.py` is the same pipeline for local/CI runs. |

---

## Current state

**Model file not yet generated.** Run the Colab notebook (recommended) or `train.py` locally to produce it.
See `ml/disease_model/README.md` for setup.

```
assets/models/rice_disease.tflite   — MISSING (run training to generate)
assets/models/disease_labels.txt    — PRESENT (5 classes, correct order)
```

> Note: local training on this Mac is blocked (only Python 3.12/3.13 present; TF 2.15
> needs 3.9–3.11). Use the Colab notebook, or create a Python 3.11 env with
> `tensorflow-macos`.

---

## Provenance

| Field | Value |
|-------|-------|
| Training script | `ml/disease_model/train.py` + `train_disease_colab.ipynb` |
| Dataset | `sharmin3/Rice-Leaf-Disease` (HuggingFace Datasets) |
| Dataset URL | https://huggingface.co/datasets/sharmin3/Rice-Leaf-Disease |
| Dataset size | 7,420 images, 5 classes |
| Dataset classes | Bacterial Blight, Blast, Brown Spot, Healthy, Tungro |
| Class mapping | Bacterial Blight → `bacterial_leaf_blight`, Blast → `rice_blast` (via `CLASS_ALIASES` in train.py) |
| Split | 80 / 10 / 10 stratified per class (seed 42) |
| Architecture | MobileNetV2, ImageNet transfer learning (2-stage: head, then last 30 layers). Normalization baked in as a `Rescaling` layer so the model input stays uint8 [0,255]. |
| Input shape | 224 × 224 × 3 uint8 |
| Output | float32 softmax `[1, 5]` |
| Quantization | INT8 with representative-dataset calibration |
| Target size | < 15 MB |
| Target accuracy | ≥ 80% test accuracy |

> **Dataset license:** not explicitly stated on the HuggingFace dataset card. Fine
> for academic/thesis use with attribution; verify terms before any commercial release.

---

## Output class ordering

| Index | App class ID |
|-------|-------------|
| 0 | `rice_blast` |
| 1 | `brown_spot` |
| 2 | `bacterial_leaf_blight` |
| 3 | `tungro` |
| 4 | `healthy` |

`disease_labels.txt` encodes this mapping. The inference service reads it at runtime.

---

## For the inference-wiring implementer

### Input / output contract

- **Input tensor**: shape `[1, 224, 224, 3]`, dtype `uint8` (values 0–255).
  Feed raw pixel bytes directly — **do not divide by 255**. The INT8 model
  handles dequantization internally (`inference_input_type = tf.uint8` in the converter).
  Verify at runtime: `interpreter.getInputTensor(0).quantizationParams`.

- **Output tensor**: shape `[1, 5]`, dtype `float32` (softmax probabilities).
  No manual dequantization needed (`inference_output_type = tf.float32`).

- **Class index**: `argmax` over the 5 output values → index into `disease_labels.txt`.
  Never hard-code indices in Dart — always load the labels file at runtime.

- **Label order**: matches `CLASSES` in `train.py` and `assets/models/disease_labels.txt`
  (rice_blast=0, brown_spot=1, bacterial_leaf_blight=2, tungro=3, healthy=4).

---

## Replacement procedure

1. Replace `assets/models/rice_disease.tflite`.
2. If class order changes, update `assets/models/disease_labels.txt`.
3. Bump `"version"` in `ml/disease_model/training_report.json`.
4. Verify `flutter analyze` passes.
5. Open a new PR — do not amend previous merge commits.
