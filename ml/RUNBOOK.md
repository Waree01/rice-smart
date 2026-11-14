# RiceSmart — คู่มือเทรนโมเดล 2 ตัว (10 โรค + 10 แมลง)

ระบบวินิจฉัยแยกเป็น **2 โมเดล classifier** (ไม่รวมกัน เพราะภาพใบข้าว vs ภาพตัวแมลง
เป็นคนละโดเมน) ผู้ใช้เลือกโหมดในแอปเอง — สแกนโรค / ระบุแมลง

| | โมเดลโรค | โมเดลแมลง |
|---|---|---|
| โฟลเดอร์ | `ml/disease_model/` | `ml/pest_model/` |
| สคริปต์ | `train.py` (+ `train_disease_colab.ipynb`) | `train.py` (+ `train_pest_colab.ipynb`) |
| Dataset | Paddy Doctor + sharmin3 (HF) | Zenodo Rice Pest (10.5281/zenodo.8418217) — โหลดตรง ไม่ต้อง login |
| จำนวนคลาส | **5** (4 โรค + ปกติ) — shipped แล้ว | **5** (ครบใน IP102 ไม่มี gap) |
| ผลลัพธ์ | `rice_disease.tflite` + `disease_labels.txt` | `rice_pest.tflite` + `pest_labels.txt` |

> **สถานะจริง (อัปเดต):** โมเดลโรค 5 คลาส เทรน+วางไฟล์แล้ว ใช้งานได้ ส่วนโมเดลแมลง
> โค้ดแอปพร้อม แต่ยัง**ไม่มีไฟล์ `.tflite`** — ต้องรัน `ml/pest_model/train.py` เอง
> คลาสแมลง 5 ตัว = เพลี้ยกระโดดสีน้ำตาล, หนอนกอ, หนอนม้วนใบ, เพลี้ยจักจั่นเขียว, แมลงบั่ว
> (ทั้งหมดอยู่ใน IP102 ไม่ต้องหารูปเสริม ดู `ml/pest_model/README.md`).
> หัวข้อ "10 โรค + 10 แมลง" ด้านล่างเป็นแผนอนาคต ไม่ใช่สถานะปัจจุบัน

---

## ขั้นตอน (ทำเหมือนกันทั้ง 2 โมเดล)

1. เปิด notebook ใน [Google Colab](https://colab.research.google.com/) (File → Upload notebook)
2. **Runtime → Change runtime type → `T4 GPU`** → Save
3. **Runtime → Run all**
4. รอ ~45–75 นาที ตอนจบ Colab จะดาวน์โหลดไฟล์ให้อัตโนมัติ 3 ไฟล์:
   - โมเดลโรค: `rice_disease.tflite`, `disease_labels.txt`, `training_report.json`
   - โมเดลแมลง: `rice_pest.tflite`, `pest_labels.txt`, `training_report.json`

---

## เอาไฟล์เข้าโปรเจกต์

```bash
# โมเดลโรค
cp ~/Downloads/rice_disease.tflite   assets/models/
cp ~/Downloads/disease_labels.txt    assets/models/
cp ~/Downloads/training_report.json  ml/disease_model/

# โมเดลแมลง
cp ~/Downloads/rice_pest.tflite      assets/models/
cp ~/Downloads/pest_labels.txt       assets/models/
cp ~/Downloads/training_report.json  ml/pest_model/
```

> **สำคัญ:** `disease_labels.txt` / `pest_labels.txt` ต้องมาคู่กับ `.tflite` ของมันเสมอ
> เพราะแอปแมปผลลัพธ์ (argmax) → ชื่อคลาสจากไฟล์ labels ตามลำดับ index หากไฟล์ labels
> ไม่ตรงกับจำนวน output ของโมเดล จะแมปผิดหรือ error

โค้ดฝั่งแอปพร้อมแล้ว — ไม่ต้องแก้ Dart เพิ่ม:
- `disease_inference_service.dart` โหลด labels runtime อยู่แล้ว → รองรับ 10 คลาสทันที
- `pest_inference_service.dart` เป็น classifier จริง (mirror ฝั่งโรค) + ถ้ายังไม่มีไฟล์
  `rice_pest.tflite` จะขึ้นข้อความ "ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง" แทนที่จะ crash
- ชื่อไทย/อังกฤษ + คำแนะนำของทุกคลาสอยู่ใน `assets/knowledge_base/{diseases,pests}.json`
  และ `lib/core/constants/canonical_labels.dart`

จากนั้น:
```bash
flutter pub get      # (ถ้าจำเป็น)
flutter run          # ทดสอบสแกนจริง
git add assets/models/ ml/*/training_report.json
```

---

## ตรวจก่อน commit

- [ ] `disease_labels.txt` มี 10 บรรทัด, `pest_labels.txt` มี 10 บรรทัด
- [ ] ลำดับใน labels ตรงกับ `CLASSES` ใน notebook และกับ `CanonicalLabels` ใน Dart
- [ ] `training_report.json` — accuracy โรค ≥ 0.80, แมลง ≥ 0.70 (เกณฑ์ abort ในสคริปต์)
- [ ] เปิดแอป สแกนภาพตัวอย่างของแต่ละคลาส เห็นชื่อไทยถูกต้อง
- [ ] ขนาดไฟล์ `.tflite` แต่ละตัว < 15 MB

---

## จุดที่ต้องระวัง (สำหรับเล่ม thesis / ตอบอาจารย์)

- **ช่องว่าง lab-to-field:** โมเดลอาจแม่นกับรูปในดาต้าเซตแต่พลาดกับรูปถ่ายในนาจริง
  โน้ตบุ๊กจึง (1) รวม 2 dataset คนละโดเมน (2) ใช้ augmentation หนัก เพื่อบังคับให้เรียน
  "อาการ/ลักษณะแมลง" ไม่ใช่ "สไตล์รูป" — รายงาน per-class F1 + confusion matrix
  อยู่ใน `training_report.json`
- **คลาสที่หน้าตาใกล้กัน:** เพลี้ยกระโดด 3 ชนิด และหนอนกอ 2 ชนิด มักสับสนกัน
  ถ้าคู่ไหนสับสนหนัก พิจารณายุบรวม หรือเพิ่มข้อมูล
- **hispa / dead_heart** ในโมเดลโรค เป็น "อาการจากแมลง" ที่ Paddy Doctor จัดเป็นคลาสโรค
  (จำแนกจากภาพใบ) ส่วนตัวแมลงจริงจำแนกด้วยโมเดลแมลงแยก

---

## อยากได้คลาสเยอะขึ้นอีก (ถ้าอาจารย์อยากได้ >20)

- **โรคเพิ่ม (เช่นให้ครบ 10 โรคไม่นับปกติ):** เพิ่ม `sheath_blight` (กาบใบแห้ง) +
  `leaf_scald` (ใบไหม้สีน้ำตาล) จาก Kaggle `anshulm257/rice-disease-dataset`
  (ต้องใช้ Kaggle API บน Colab: อัปโหลด `kaggle.json`) แล้วเพิ่มเข้า `CLASSES` +
  `ALIAS` + KB + `canonical_labels.dart`
- **แมลงเพิ่ม (ได้ถึง 14):** IP102 index 6 (rice stemfly), 10 (rice water weevil),
  12 (grain spreader thrips), 13 (rice shell pest) — เพิ่ม keyword ใน `KEYWORD_MAP`
  และชื่อใน `CLASSES` ของ `ml/pest_model/train.py`

ดูรายละเอียดต่อโมเดลใน `ml/disease_model/README.md` และ `ml/pest_model/README.md`
