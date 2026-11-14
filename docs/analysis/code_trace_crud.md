# คู่มือไล่โค้ด: จากปุ่มบนแอป → ฐานข้อมูล SQLite (ครบลูป CRUD)

เอกสารสำหรับเตรียมสอบ ใช้ตอบคำถาม "กดปุ่มนี้แล้วโค้ดวิ่งไปไหน บันทึกลงฐานข้อมูลจริงตรงไหน"
อ้างอิงโค้ดจริง ณ 2026-11-07 (เลขบรรทัดอาจเลื่อนถ้าแก้ไฟล์)

---

## 0. โครงสร้างชั้น (ท่องให้ได้ก่อน)

ทุก flow ในแอปเดินทางผ่าน 4 ชั้นเดิมเสมอ:

```
[1] Screen (ปุ่ม/หน้าจอ)   lib/features/<ฟีเจอร์>/screens/*.dart
        │  ref.read(...)                 ← Riverpod
        ▼
[2] Provider / Controller  lib/features/<ฟีเจอร์>/providers/*.dart
        │  เรียกเมธอดของ service
        ▼
[3] Service (ตรรกะ CRUD)   lib/core/services/*_service.dart
        │  db.insert / query / update / delete   ← sqflite
        ▼
[4] AppDatabase (ไฟล์ DB) lib/core/services/app_database.dart
        │  openDatabase('.../rice_smart.db')
        ▼
    ไฟล์ rice_smart.db บนมือถือ (SQLite)
```

- **จุดเริ่มแอป** `lib/main.dart:33` → `runApp(UncontrolledProviderScope(child: RiceSmartApp()))` → `lib/app.dart` ใช้ `go_router` จาก `lib/config/router.dart`
- **แพ็กเกจที่เกี่ยว** (`pubspec.yaml`): `sqflite` (บรรทัด 40) = ฐานข้อมูล, `flutter_riverpod` (19) = state/DI, `go_router` (22) = เปลี่ยนหน้า

---

## 1. ชั้นฐานข้อมูล: `lib/core/services/app_database.dart`

| บรรทัด | อะไร |
|---|---|
| 19 | `_dbName = 'rice_smart.db'` ชื่อไฟล์ฐานข้อมูล |
| 20 | `_dbVersion = 2` เวอร์ชัน schema |
| 23–26 | ชื่อตาราง 4 ตาราง: `diagnosis_history`, `community_posts`, `training_samples`, `farmer_profile` |
| 32 | `get database` คืน handle เดียว (cache แบบ static) ทุก service ใช้ร่วมกัน |
| 34–44 | `_open()` → `getDatabasesPath()` + `openDatabase(path, version, onCreate, onUpgrade)` |
| 46–52 | `_onCreate` สร้างทั้ง 4 ตารางตอนติดตั้งครั้งแรก |
| 54–62 | `_onUpgrade` เพิ่มตาราง v2 ให้เครื่องที่เคยมี v1 |
| 65–85 | `CREATE TABLE diagnosis_history (id TEXT PRIMARY KEY, kind, labelTh, labelEn, confidence REAL, recommendation, imagePath, severityLabel, note, detectedAt)` + INDEX บน detectedAt |

**จุดพิสูจน์ว่าเป็น DB จริง:** บรรทัด 66–77 คือคำสั่ง SQL `CREATE TABLE` ตรง ๆ และบรรทัด 37 log ข้อความ `Opening SQLite database at <path>` ทุกครั้งที่เปิดแอป

---

## 2. Flow A — CREATE: ถ่ายรูปวินิจฉัยโรค → แถวใหม่ใน `diagnosis_history`

| # | ไฟล์:บรรทัด | เกิดอะไร |
|---|---|---|
| 1 | `lib/features/dashboard/screens/dashboard_screen.dart` | กดการ์ด "โรคพืช" → `context.push('/disease-detection')` |
| 2 | `lib/config/router.dart:61` | route `/disease-detection` → `DiseaseDetectionScreen` |
| 3 | `lib/features/disease_detection/screens/disease_detection_screen.dart:101,109` | ปุ่ม **แกลเลอรี / กล้อง** → `_capture(context, ref, ImageSource.xxx)` |
| 4 | เดียวกัน `:19–41` | `_capture()` เปิด `ImagePicker` ได้ไฟล์รูป → `ref.read(diseaseDetectionControllerProvider.notifier).analyze(file.path)` |
| 5 | `lib/features/disease_detection/providers/disease_providers.dart:109` | นิยาม `diseaseDetectionControllerProvider` (StateNotifierProvider) |
| 6 | เดียวกัน `:28–39` | `analyze()` → `_service.classify(imagePath)` รันโมเดล TFLite → ได้ `DiseaseResult` → เรียก `_saveToHistory(result)` |
| 7 | เดียวกัน `:43–55` | `_saveToHistory()` → `_ref.read(diagnosisHistoryServiceProvider).add(kind: disease, labelTh, labelEn, confidence, ...)` แล้ว `invalidate(diagnosisHistoryProvider)` ให้หน้าประวัติโหลดใหม่ |
| 8 | `lib/features/history/providers/history_providers.dart:7–8` | `diagnosisHistoryServiceProvider` สร้าง `DiagnosisHistoryService()` |
| 9 | `lib/core/services/diagnosis_history_service.dart:43–76` | `add()` สร้าง `DiagnosisRecord` (id = uuid v4) → `final db = await _db` → **`db.insert(_table, _toRow(record))`** |
| 10 | เดียวกัน `:34–38` | `_db` getter → `_appDb.database` (ไป AppDatabase ข้อ 1) + migrate ข้อมูลเก่าครั้งแรก |
| 11 | เดียวกัน `:140–151` | `_toRow()` แปลง object → `Map` ชื่อคอลัมน์ตรงกับ `CREATE TABLE` |
| 12 | `app_database.dart:32–44` | เปิด/คืน handle `rice_smart.db` → sqflite รัน `INSERT INTO diagnosis_history (...) VALUES (...)` |

> ของ **แมลง** เหมือนกันทุกขั้น เปลี่ยนแค่ screen เป็น `pest_identification/` และขั้น 7 อยู่ที่ `lib/features/pest_identification/providers/pest_providers.dart:38–50` (`kind: ReportKind.pest`)

---

## 3. Flow B — READ: เปิดหน้าประวัติ → `SELECT * FROM diagnosis_history`

| # | ไฟล์:บรรทัด | เกิดอะไร |
|---|---|---|
| 1 | `dashboard_screen.dart:51,221` | ปุ่มไอคอน "ประวัติการวินิจฉัย" → `context.push('/history')` |
| 2 | `router.dart:96–97` | route `/history` → `DiagnosisHistoryScreen` |
| 3 | `lib/features/history/screens/diagnosis_history_screen.dart:19` | `ref.watch(diagnosisHistoryProvider)` |
| 4 | `history_providers.dart:12–14` | `diagnosisHistoryProvider` = FutureProvider → `service.all()` |
| 5 | `diagnosis_history_service.dart:79–83` | `all()` → **`db.query(_table, orderBy: 'detectedAt DESC')`** → map ทุกแถวด้วย `_fromRow()` (`:153–167`) |
| 6 | หน้าจอแสดง list การ์ด | ข้อมูลทุกใบมาจากแถวใน SQLite ไม่ได้ hardcode |

---

## 4. Flow C — UPDATE: เมนู ⋮ → แก้ไข → `UPDATE ... WHERE id = ?`

| # | ไฟล์:บรรทัด | เกิดอะไร |
|---|---|---|
| 1 | `diagnosis_history_screen.dart:243–249` | `PopupMenuButton` บนการ์ด → เลือก `'edit'` → `_edit(context, ref)` |
| 2 | เดียวกัน `:273–313` | `_edit()` เปิด `AlertDialog` มี 2 ช่อง (ชื่อโรค, บันทึกส่วนตัว) → กด "บันทึก" |
| 3 | เดียวกัน `:316–321` | `ref.read(diagnosisHistoryServiceProvider).update(record.id, labelTh:, note:)` แล้ว `invalidate(diagnosisHistoryProvider)` |
| 4 | `diagnosis_history_service.dart:103–124` | `update()` สร้าง map เฉพาะฟิลด์ที่ส่งมา → **`db.update(_table, values, where: 'id = ?', whereArgs: [id])`** คืนจำนวนแถวที่เปลี่ยน |

---

## 5. Flow D — DELETE: เมนู ⋮ → ลบ → `DELETE FROM ... WHERE id = ?`

| # | ไฟล์:บรรทัด | เกิดอะไร |
|---|---|---|
| 1 | `diagnosis_history_screen.dart:243–249` | เมนูเดียวกัน เลือก `'delete'` → `_confirmDelete(context, ref)` |
| 2 | เดียวกัน `:324–342` | เปิด dialog ยืนยัน "ลบรายการนี้?" → กด "ลบ" |
| 3 | เดียวกัน `:344–345` | `ref.read(diagnosisHistoryServiceProvider).delete(record.id)` แล้ว `invalidate(...)` |
| 4 | `diagnosis_history_service.dart:127–131` | `delete()` → **`db.delete(_table, where: 'id = ?', whereArgs: [id])`** |
| 5 | (ล้างทั้งหมด) `diagnosis_history_screen.dart:32,72` → `service.clear()` → `:134–137` **`db.delete(_table)`** ไม่มี WHERE = ลบทุกแถว |

---

## 6. ตารางอื่นใช้แพทเทิร์นเดียวกัน

| ตาราง | Service | Screen ที่มีปุ่ม |
|---|---|---|
| `community_posts` | `lib/core/services/community_feed_service.dart` (submit=INSERT, all=SELECT, toggleLike/addComment=UPDATE, delete) | `lib/features/community/screens/community_screen.dart`, `create_post_screen.dart` |
| `training_samples` | `lib/core/services/training_data_service.dart` (add/update/delete + `GROUP BY label` นับต่อคลาส) | `lib/features/admin/screens/dataset_screen.dart`, `dataset_edit_screen.dart` |
| `farmer_profile` | `lib/data/profile_repository.dart` (upsert แถวเดียว) | `lib/features/profile/screens/edit_profile_screen.dart` |

---

## 7. บทพูดตอนสอบ (ย่อ)

1. "ฐานข้อมูลคือ SQLite ไฟล์ `rice_smart.db` บนเครื่อง เปิดที่ `app_database.dart` บรรทัด 34 ด้วย `openDatabase` มี `CREATE TABLE` 4 ตารางที่บรรทัด 66 เป็นต้นไป"
2. "กดปุ่มกล้องที่ `disease_detection_screen.dart` บรรทัด 109 → `_capture` → controller `analyze` ใน `disease_providers.dart` บรรทัด 28 → รันโมเดล → `_saveToHistory` บรรทัด 43 → `DiagnosisHistoryService.add` บรรทัด 43 → `db.insert` บรรทัด 67 ลงตาราง `diagnosis_history`"
3. "หน้าประวัติ `ref.watch(diagnosisHistoryProvider)` → `all()` → `db.query` บรรทัด 81"
4. "เมนู ⋮ แก้ไข → `update` → `db.update ... WHERE id = ?` บรรทัด 114 / ลบ → `delete` → `db.delete ... WHERE id = ?` บรรทัด 129"
5. "ทุกครั้งที่เขียนเสร็จเรียก `ref.invalidate(diagnosisHistoryProvider)` หน้าจอจึง query ใหม่จาก DB ไม่ใช่แก้ list ในหน่วยความจำ"
