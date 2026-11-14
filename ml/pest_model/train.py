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
pests with no Dart changes.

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

  2. HF mode (USE_LOCAL_DATA=false) — pull IP102 straight from the Hub via
     `datasets.load_dataset`, provided the mirror exposes readable class names.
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
# 5-class pest taxonomy. Order MUST match CanonicalLabels.pests in
# lib/core/constants/canonical_labels.dart and the pest_labels.txt readers.
# Unlike the disease model there is no "healthy" negative class — the app runs
# this only in explicit "identify insect" mode, and a low softmax (< the Dart
# confidenceFloor) is what signals "no clear pest".
CLASSES = [
    "brown_planthopper",
    "rice_stem_borer",
    "rice_leaffolder",
    "rice_leafhopper",
    "rice_gall_midge",
]
BATCH_SIZE = 32
EPOCHS_STAGE1 = 10   # head-only training
EPOCHS_STAGE2 = 20   # fine-tune last 30 base layers
LEARNING_RATE_STAGE1 = 1e-3
LEARNING_RATE_STAGE2 = 1e-5
REPRESENTATIVE_SAMPLES = 200  # samples used for INT8 calibration

# ---------------------------------------------------------------------------
# Source class names → our canonical 5-class IDs.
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
}

# ---------------------------------------------------------------------------
# LOCAL mode (default): images at ./data/rice_pest/<canonical_class>/*.jpg
# HF mode  (USE_LOCAL_DATA=false): pull IP102 straight from the Hub.
# ---------------------------------------------------------------------------
USE_LOCAL_DATA = os.environ.get("USE_LOCAL_DATA", "true").lower() == "true"
LOCAL_DATA_DIR = Path(os.environ.get("LOCAL_DATA_DIR", "./data/rice_pest"))

# IP102 rice-pest subset. The reliable public source is the Kaggle mirror
# `rtlmhjbn/ip02-dataset` (image-folder classification), which the companion
# notebook downloads and lays out under LOCAL_DATA_DIR. There is no verified
# HuggingFace `load_dataset` mirror (an earlier `hibana2077/IP102` id 404s), so
# HF mode below is best-effort only — prefer LOCAL mode (the default).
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

    random.shuffle(all_samples)
    hf_dataset = None  # not used in local mode

else:
    print(f"Mode: HuggingFace — {DATASET_NAME}")
    print("NOTE: IP102 covers only 3/5 classes; Phase 1 aborts for the rest.")
    print()

    try:
        from datasets import load_dataset
    except ImportError:
        print("ERROR: 'datasets' not installed. Run: pip install -r requirements.txt")
        sys.exit(1)

    print(f"Loading '{DATASET_NAME}' from HuggingFace Hub …")
    hf_dataset = load_dataset(DATASET_NAME)

    print("\nDataset info:")
    print(f"  Splits: {list(hf_dataset.keys())}")
    first_split = list(hf_dataset.keys())[0]
    features = hf_dataset[first_split].features
    print(f"  Features: {features}")

    label_feature = features.get("label") or features.get("labels")
    if label_feature is None or not hasattr(label_feature, "names"):
        print("ERROR: Cannot determine class names from dataset features.")
        print(f"  Features found: {features}")
        print("  IP102 mirrors vary — if labels are bare ints with no names, use")
        print("  LOCAL mode instead (the notebook maps IP102 indices → folders).")
        sys.exit(1)

    dataset_classes = label_feature.names
    print(f"  Dataset classes ({len(dataset_classes)}): {dataset_classes}")

    canonical_to_raws = _check_class_coverage(dataset_classes)

    hf_label_to_our_idx: dict[int, int] = {}
    for our_class, raw_names in canonical_to_raws.items():
        our_idx = CLASSES.index(our_class)
        for raw in raw_names:
            hf_idx = dataset_classes.index(raw)
            hf_label_to_our_idx[hf_idx] = our_idx

    all_samples = None  # used only in local mode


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

else:
    def hf_row_to_tensor(example):
        ds_label = int(example["label"])
        if ds_label not in hf_label_to_our_idx:
            return None  # drop out-of-scope classes
        our_label = hf_label_to_our_idx[ds_label]
        img = decode_pil_image(example["image"])  # raw [0,255]; normalised in model
        return img, our_label

    def build_split_ds(split_name: str):
        split = hf_dataset[split_name]
        imgs, lbls = [], []
        for row in split:
            result = hf_row_to_tensor(row)
            if result is None:
                continue
            imgs.append(result[0])
            lbls.append(result[1])
        imgs_arr = np.array(imgs, dtype=np.float32)
        lbls_arr = np.array(lbls, dtype=np.int32)
        return tf.data.Dataset.from_tensor_slices((imgs_arr, lbls_arr))

    splits = list(hf_dataset.keys())
    if "train" in splits and "test" in splits:
        train_val_ds_raw = build_split_ds("train")
        test_ds_raw = build_split_ds("test")
        n_train_val = sum(1 for _ in train_val_ds_raw)
        n_val = int(n_train_val * 0.125)  # ~10% of total
        n_train = n_train_val - n_val
        train_ds_raw = train_val_ds_raw.take(n_train)
        val_ds_raw = train_val_ds_raw.skip(n_train)
        n_test = sum(1 for _ in test_ds_raw)
    elif "train" in splits and "validation" in splits:
        train_ds_raw = build_split_ds("train")
        val_ds_raw = build_split_ds("validation")
        test_ds_raw = build_split_ds("test") if "test" in splits else val_ds_raw
        n_train = sum(1 for _ in train_ds_raw)
        n_val = sum(1 for _ in val_ds_raw)
        n_test = sum(1 for _ in test_ds_raw)
    else:
        full_ds_hf = build_split_ds(splits[0])
        total = sum(1 for _ in full_ds_hf)
        n_train = int(total * 0.80)
        n_val = int(total * 0.10)
        n_test = total - n_train - n_val
        full_ds_hf = full_ds_hf.shuffle(buffer_size=total, seed=42)
        train_ds_raw = full_ds_hf.take(n_train)
        val_ds_raw = full_ds_hf.skip(n_train).take(n_val)
        test_ds_raw = full_ds_hf.skip(n_train + n_val)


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

training_report = {
    "version": "1.0.0",
    "dataset": DATASET_NAME if not USE_LOCAL_DATA else str(LOCAL_DATA_DIR),
    "architecture": "MobileNetV2",
    "img_size": IMG_SIZE,
    "classes": CLASSES,
    "test_accuracy_keras": float(test_acc),
    "test_loss_keras": float(test_loss),
    "per_class_metrics": report_dict,
    "confusion_matrix": cm.tolist(),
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
print("Next steps:")
print("  git add assets/models/rice_pest.tflite \\")
print("          assets/models/pest_labels.txt \\")
print("          ml/pest_model/training_report.json")
print("  git commit -m 'feat(ml): add INT8 MobileNetV2 rice pest TFLite model'")
print("=" * 60)
