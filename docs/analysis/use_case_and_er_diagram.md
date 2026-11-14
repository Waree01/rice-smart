# RiceSmart — Use Case Diagram, Use Case Description และ ER Diagram

เอกสารนี้สร้างจากการอ่านโค้ดจริงในโปรเจกต์ ณ วันที่ 2026-08-23 (router, models, services,
`app_database.dart`) ไม่ใช่การเดาจากมอคอัพ — ใช้เป็นข้อมูลอ้างอิงสำหรับบทการออกแบบระบบ
(System Analysis & Design) ของโครงงาน

---

## 1. Actor (ผู้มีส่วนเกี่ยวข้องกับระบบ)

| Actor | ประเภท | คำอธิบาย |
|---|---|---|
| **เกษตรกร (Farmer)** | Primary | ผู้ใช้งานหลักของแอป ถ่ายภาพวินิจฉัยโรค/แมลง อ่านคำแนะนำ พูดคุยกับผู้ช่วย และมีส่วนร่วมในชุมชน |
| **แอดมิน / เจ้าหน้าที่ควบคุมคุณภาพ (Admin)** | Primary | ตรวจสอบ/ติดป้ายภาพที่โมเดลไม่มั่นใจ ดูแลชุดข้อมูลฝึกโมเดล ยืนยันและกระจายการแจ้งเตือนการระบาด จัดการบัญชีผู้ใช้ |
| **Pasadee (LLM Gateway ภายนอก)** | Secondary / External system | บริการ LLM ภายนอก (Typhoon → Claude → Gemini → GPT ตามลำดับ priority) ที่ระบบเรียกใช้เพื่อสนทนากับเกษตรกร |

> หมายเหตุ: ตัวจำแนกภาพบนอุปกรณ์ (on-device TFLite classifier) ไม่ถือเป็น actor เพราะเป็นส่วนประกอบภายในระบบ ไม่ใช่ระบบภายนอกที่ actor สื่อสารด้วยโดยตรง

---

## 2. Use Case Diagram

### 2.1 ภาพรวม (สรุปสั้น)

- ฝั่งเกษตรกร: สมัคร/ล็อกอิน → ตั้งค่าโปรไฟล์ → วินิจฉัยโรค/ระบุแมลง → (ระบบบันทึกประวัติ + ส่งรายงานอัตโนมัติ) → จัดการประวัติ, สนทนากับ Pasadee, มีส่วนร่วมในชุมชน, รับแจ้งเตือนการระบาด
- ฝั่งแอดมิน: ตรวจ/ติดป้ายภาพความเชื่อมั่นต่ำ → ป้อนกลับเป็นชุดข้อมูลฝึกโมเดล, ยืนยัน/กระจายแจ้งเตือนการระบาดจากคลัสเตอร์รายงาน, จัดการบัญชีผู้ใช้
- เส้นประ `<<include>>` / `<<extend>>` แสดง **ห่วงโซ่ active-learning** ซึ่งเป็นจุดที่แสดงความคิดริเริ่มของโครงงาน (ภาพวินิจฉัย → ถ้ามั่นใจน้อยเข้าคิวให้แอดมินติดป้าย → กลายเป็นข้อมูลฝึกโมเดลรอบถัดไป)

### 2.2 PlantUML source (นำไป render ที่ [plantuml.com/plantuml](https://www.plantuml.com/plantuml/uml/) หรือ VS Code extension "PlantUML")

```plantuml
@startuml RiceSmart_UseCaseDiagram
left to right direction
skinparam packageStyle rectangle
skinparam actorStyle awesome

actor "เกษตรกร\n(Farmer)" as Farmer
actor "แอดมิน / เจ้าหน้าที่\n(Admin)" as Admin
actor "Pasadee LLM API\n(ระบบภายนอก)" as LLM

rectangle "ระบบ RiceSmart" {
  usecase "UC-01 สมัครสมาชิก / เข้าสู่ระบบ" as UC1
  usecase "UC-02 ตั้งค่า/แก้ไขโปรไฟล์เกษตรกร" as UC2
  usecase "UC-03 วินิจฉัยโรคพืชจากภาพถ่าย" as UC3
  usecase "UC-04 ระบุศัตรูพืชจากภาพถ่าย" as UC4
  usecase "UC-05 จัดการประวัติการวินิจฉัย (CRUD)" as UC5
  usecase "UC-06 สนทนากับผู้ช่วย Pasadee" as UC6
  usecase "UC-07 มีส่วนร่วมในชุมชน" as UC7
  usecase "UC-08 รับการแจ้งเตือนการระบาด" as UC8
  usecase "UC-09 ตรวจสอบ/ติดป้ายภาพความเชื่อมั่นต่ำ" as UC9
  usecase "UC-10 จัดการชุดข้อมูลฝึกโมเดล (CRUD)" as UC10
  usecase "UC-11 ยืนยัน/กระจายแจ้งเตือนระบาด" as UC11
  usecase "UC-12 จัดการบัญชีผู้ใช้งาน (CRUD)" as UC12

  usecase "บันทึกผลลงประวัติ (auto)" as UCsave
  usecase "ส่งรายงานเข้าชุมชน\n(conf >= 75%)" as UCreport
  usecase "เข้าคิวตรวจสอบ\n(conf < 75%)" as UCqueue
  usecase "ตรวจจับกลุ่มการระบาด\n(clustering)" as UCcluster
}

Farmer --> UC1
Farmer --> UC2
Farmer --> UC3
Farmer --> UC4
Farmer --> UC5
Farmer --> UC6
Farmer --> UC7
Farmer --> UC8

Admin --> UC9
Admin --> UC10
Admin --> UC11
Admin --> UC12
Admin --> UC7 : ประกาศทางการ (isOfficial)

UC6 --> LLM

UC3 ..> UCsave : <<include>>
UC4 ..> UCsave : <<include>>
UCsave ..> UC5 : <<extend>>
UC3 ..> UCreport : <<extend>>\n(conf >= 75%)
UC4 ..> UCreport : <<extend>>\n(conf >= 75%)
UC3 ..> UCqueue : <<extend>>\n(conf < 75%)
UC4 ..> UCqueue : <<extend>>\n(conf < 75%)
UCqueue ..> UC9 : <<extend>>
UCreport ..> UCcluster : <<extend>>
UCcluster ..> UC11 : <<extend>>
UC11 ..> UC8 : <<extend>>
UC9 ..> UC10 : <<extend>>\n(labeled sample → training data)
@enduml
```

---

## 3. Use Case Description (Main Flow แบบ step-by-step)

### UC-01 สมัครสมาชิก / เข้าสู่ระบบ

| | |
|---|---|
| **Actor** | เกษตรกร |
| **Precondition** | เปิดแอปครั้งแรก หรือยังไม่ได้ล็อกอิน |
| **Postcondition** | ระบบมีชื่อผู้ใช้งาน และนำทางไปหน้าตั้งค่าโปรไฟล์ |

**Main Flow**
1. ผู้ใช้เปิดแอป ระบบแสดงหน้าจอ สมัครสมาชิก/เข้าสู่ระบบ พร้อมสวิตช์เลือกโหมด
2. ผู้ใช้เลือกโหมด "สมัครสมาชิก" กรอกชื่อผู้ใช้งาน, อีเมลหรือเบอร์โทร, รหัสผ่าน และยืนยันรหัสผ่าน
3. ระบบตรวจสอบความถูกต้องของฟอร์ม (รูปแบบอีเมล/เบอร์โทร, รหัสผ่านยาวอย่างน้อย 6 ตัวอักษร, รหัสผ่านตรงกัน)
4. ผู้ใช้กดปุ่ม "สมัครสมาชิก"
5. ระบบจำลองการเรียก backend (mock, ~900ms) และบันทึกชื่อผู้ใช้ลงโปรไฟล์ท้องถิ่น
6. ระบบแสดงข้อความ "สมัครสมาชิกสำเร็จ" และนำทางไปหน้าตั้งค่าโปรไฟล์ (UC-02)

**Alternative Flow**
- 2a. ผู้ใช้เลือกโหมด "เข้าสู่ระบบ" แทน → กรอกเฉพาะอีเมล/เบอร์โทร + รหัสผ่าน → ข้าม UC-02 ไปหน้าหลักทันที
- 2b. ผู้ใช้กด "ลืมรหัสผ่าน?" → ไปหน้า Forgot Password (ไม่ผูกกับระบบยืนยันตัวตนจริงในเวอร์ชันปัจจุบัน)
- 2c. ผู้ใช้กด "ดำเนินการต่อด้วย Facebook/Google" → ข้ามฟอร์มไปหน้าตั้งค่าโปรไฟล์ทันที (ปุ่ม OAuth เป็น placeholder)
- 3a. ข้อมูลไม่ผ่านการตรวจสอบ → ระบบแสดงข้อความ error ใต้ช่องกรอกที่เกี่ยวข้อง ไม่ดำเนินการต่อ

**หมายเหตุสำคัญสำหรับผู้ใช้เอกสาร:** ปัจจุบัน**ยังไม่มีระบบยืนยันตัวตนจริง** (ไม่มี Firebase Auth) — การสมัคร/ล็อกอินเป็นการจำลอง UX เท่านั้น มีจุด TODO ในโค้ด (`signup_screen.dart`) ระบุไว้ชัดเจนว่าจะเชื่อม Firebase Auth ในอนาคต ควรระบุข้อจำกัดนี้ตรงไปตรงมาในเอกสารวิทยานิพนธ์เพื่อความถูกต้อง

---

### UC-02 ตั้งค่า / แก้ไขโปรไฟล์เกษตรกร

| | |
|---|---|
| **Actor** | เกษตรกร |
| **Precondition** | สมัครสมาชิกสำเร็จ (UC-01) หรือมีโปรไฟล์อยู่แล้ว |
| **Postcondition** | ข้อมูลโปรไฟล์ถูกบันทึกลงตาราง `farmer_profile` (SQLite) |

**Main Flow**
1. ระบบแสดงหน้าตั้งค่าโปรไฟล์ พร้อมฟิลด์: ชื่อ, จังหวัด, พิกัด (lat/lon), ขนาดพื้นที่ปลูก (ไร่), ผู้ให้บริการ LLM ที่ต้องการ, ภาษา
2. ผู้ใช้กรอก/แก้ไขข้อมูล
3. ผู้ใช้กดบันทึก
4. ระบบเรียก `ProfileRepository` เขียนแถวเดียวลงตาราง `farmer_profile` (upsert)
5. ระบบแสดงผลยืนยันและกลับสู่หน้าแดชบอร์ด

**Alternative Flow**
- 2a. ผู้ใช้ข้ามการกรอกพิกัด → ระบบจะใช้พิกัดเริ่มต้น (สุโขทัย) เมื่อคำนวณ geohash ของรายงานชุมชนในภายหลัง (UC-03/UC-04)
- ผู้ใช้เข้าหน้านี้ซ้ำภายหลังเพื่อแก้ไข (edit_profile_screen) → เป็น flow เดียวกัน เพียงเริ่มจากข้อมูลเดิม

---

### UC-03 วินิจฉัยโรคพืชจากภาพถ่าย

| | |
|---|---|
| **Actor** | เกษตรกร |
| **Precondition** | แอปมีสิทธิ์เข้าถึงกล้อง/คลังภาพ |
| **Postcondition** | มีผลวินิจฉัยแสดงผล, มีระเบียนใหม่ใน `diagnosis_history`, และอาจมีผลข้างเคียง (ดู extend) |
| **Includes** | บันทึกผลลงประวัติ (auto) |
| **Extends** | ส่งรายงานเข้าชุมชน (conf ≥ 75%) / เข้าคิวตรวจสอบ (conf < 75%) |

**Main Flow**
1. เกษตรกรเปิดหน้า "วินิจฉัยโรคพืช" แล้วถ่ายภาพหรือเลือกภาพใบข้าวจากคลังภาพ
2. ระบบส่ง path ของภาพไปยัง `DiseaseInferenceService.classify()`
3. โมเดล MobileNetV2 (TFLite, on-device) ประมวลผลภาพ ขนาด 224×224 uint8 → ได้ความน่าจะเป็นของ 5 คลาส (rice_blast, brown_spot, bacterial_leaf_blight, tungro, healthy)
4. ระบบเลือกคลาสที่มีค่าความเชื่อมั่นสูงสุด (argmax) และดึงคำแนะนำจาก Knowledge Base (`diseases.json`)
5. ถ้าความเชื่อมั่น < 0.55 (confidence floor) ระบบแสดงผล "ไม่แน่ใจ — ระบุโรคไม่ได้" แทน (ไม่ผูกกับ KB)
6. ระบบแสดงผลลัพธ์: ชื่อโรค (ไทย/อังกฤษ), ระดับความรุนแรง (สี), คำแนะนำการรักษา
7. ระบบบันทึกผลทุกครั้ง (ไม่ว่ามั่นใจแค่ไหน) ลงตาราง `diagnosis_history` — *(include)*
8. ถ้าความเชื่อมั่น ≥ 75% และผลไม่ใช่ "healthy" → ระบบส่งรายงานแบบไม่ระบุตัวตน (geohash precision 5, ~4.9 กม.) เข้าสู่ `community_reports` เพื่อใช้ตรวจจับการระบาด — *(extend)*
9. ถ้าความเชื่อมั่น < 75% → ระบบเพิ่มภาพเข้าคิวตรวจสอบของแอดมิน (`review_queue`) — *(extend)*
10. ผู้ใช้กดปุ่ม "ถามผู้ช่วย Pasadee เพิ่มเติม" (ทางเลือก) → ไป UC-06 พร้อมข้อความตั้งต้นจากผลวินิจฉัย

**Alternative Flow**
- 3a. ภาพไม่ชัด/ไม่ใช่ใบข้าว → โมเดลให้ความเชื่อมั่นต่ำ → เข้า flow ขั้น 5/9
- ผู้ใช้ยกเลิกก่อนถ่ายภาพ → ไม่มีการเรียก inference, ไม่มีผลข้างเคียงใด ๆ

---

### UC-04 ระบุศัตรูพืชจากภาพถ่าย

โครงสร้างเหมือน UC-03 ทุกประการ เปลี่ยนเพียง service (`PestInferenceService`) และชุดคลาส 5 ชนิด: brown_planthopper (เพลี้ยกระโดดสีน้ำตาล), rice_stem_borer (หนอนกอ), rice_leaffolder (หนอนม้วนใบ), rice_leafhopper (เพลี้ยจักจั่นเขียว), rice_gall_midge (แมลงบั่ว)

**Main Flow (สรุปย่อ ต่างจาก UC-03 เฉพาะจุด)**
1–2. ถ่าย/เลือกภาพ → ส่งเข้า `PestInferenceService.detect()`
3. โมเดลจำแนกชนิดแมลง (classifier ไม่ใช่ object detector แม้ UI จะแสดง bounding box เต็มเฟรมเพื่อความเข้ากันได้ของ widget)
4–9. เหมือน UC-03 (คำแนะนำจาก `pests.json`, บันทึกประวัติ, รายงานชุมชน/คิวตรวจสอบตามเกณฑ์ความเชื่อมั่น)

**หมายเหตุ (อัปเดต 2026-08-26):** โมเดลศัตรูพืชเทรนจริงแล้ว — MobileNetV2 บน Rice Pest Dataset (Zenodo 10.5281/zenodo.8418217), test accuracy 87.9% (Keras) / 87.0% หลังแปลงเป็น TFLite INT8 (`assets/models/rice_pest.tflite`, 2.59 MB, accuracy drop จาก quantization เพียง ~0.9%) โค้ด fallback "ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง" ยังคงอยู่ในระบบ (กรณีไฟล์โมเดลโหลดไม่สำเร็จ) แต่ไม่ใช่สถานะปกติของระบบอีกต่อไป — ควรปรับข้อจำกัดข้อ 3 ในหัวข้อ 5 ให้สอดคล้องกันด้วย

---

### UC-05 จัดการประวัติการวินิจฉัย (CRUD)

| | |
|---|---|
| **Actor** | เกษตรกร |
| **Precondition** | มีระเบียนอย่างน้อย 1 รายการในประวัติ |
| **ตาราง** | `diagnosis_history` (SQLite) |

**Main Flow**
1. เกษตรกรเปิดหน้า "ประวัติการวินิจฉัย" — ระบบแสดงรายการเรียงจากล่าสุด (SELECT ORDER BY detectedAt DESC)
2. เกษตรกรแตะการ์ดใดการ์ดหนึ่งเพื่อดูรายละเอียด (ภาพ, โรค/แมลง, ความเชื่อมั่น, คำแนะนำ, บันทึกส่วนตัว)
3. เกษตรกรกดเมนู ⋮ บนการ์ด เลือก "แก้ไข" → แก้ชื่อที่แสดง (labelTh) และ/หรือบันทึกส่วนตัว (note) → กดบันทึก → ระบบ UPDATE แถวนั้น
4. หรือเกษตรกรเลือก "ลบ" → ระบบยืนยันแล้ว DELETE แถวนั้น

**Postcondition**: ระเบียนถูกอัปเดต/ลบจริงในฐานข้อมูล และรายการรีเฟรชทันที

---

### UC-06 สนทนากับผู้ช่วยอัจฉริยะ Pasadee

| | |
|---|---|
| **Actor** | เกษตรกร, Pasadee LLM API (external) |
| **Precondition** | มีการตั้งค่า API key อย่างน้อย 1 ผู้ให้บริการใน `.env` |

**Main Flow**
1. เกษตรกรเปิดหน้าแชท (จากเมนูหลัก หรือจากผลวินิจฉัยพร้อมข้อความตั้งต้น)
2. เกษตรกรพิมพ์คำถาม (เช่น อาการโรค, การป้องกัน, ปฏิทินเพาะปลูก)
3. ระบบ (`LlmGateway`) แนบ system prompt บุคลิก "Pasadee" แล้วส่งคำขอไปยังผู้ให้บริการตามลำดับความสำคัญ: Typhoon → Claude → Gemini → GPT (ข้ามผู้ให้บริการที่ไม่มี API key)
4. ผู้ให้บริการภายนอกตอบกลับ ระบบแสดงคำตอบเป็นข้อความแชท
5. เกษตรกรสามารถถามต่อได้เรื่อย ๆ ในเซสชันเดียวกัน

**Alternative Flow**
- 3a. ทุกผู้ให้บริการเรียกไม่สำเร็จ (เน็ตหลุด/ไม่มี key) → ระบบแสดงข้อความ error ที่เป็นมิตร แนะนำให้ตั้งค่า `.env` หรือลองใหม่

**หมายเหตุ:** ประวัติแชท (`ChatMessage`) อยู่ใน state ของแอป (Riverpod) เท่านั้น **ไม่ถูกบันทึกลงฐานข้อมูล** — ปิดแอปแล้วประวัติแชทหายไป (ต่างจาก diagnosis history ที่บันทึกถาวร)

---

### UC-07 มีส่วนร่วมในชุมชน (โพสต์ / ไลก์ / คอมเมนต์)

| | |
|---|---|
| **Actor** | เกษตรกร (โพสต์ทั่วไป), แอดมิน (ประกาศทางการ) |
| **ตาราง** | `community_posts` (SQLite, คอมเมนต์เก็บเป็น JSON array ในคอลัมน์เดียว) |

**Main Flow**
1. ผู้ใช้เปิดหน้าชุมชน — ระบบแสดงโพสต์เรียงตาม isOfficial DESC, createdAt DESC
2. ผู้ใช้กด "โพสต์ใหม่" → พิมพ์ข้อความ + แนบภาพ (ทางเลือก) → กดโพสต์ → ระบบ INSERT แถวใหม่
3. ผู้ใช้กดไลก์โพสต์ใด ๆ → ระบบ UPDATE likeCount และ likedByMe
4. ผู้ใช้พิมพ์คอมเมนต์ → ระบบเพิ่ม object ใหม่เข้า JSON array ของคอลัมน์ comments แล้ว UPDATE แถว

**Alternative Flow**
- 1a. แอดมินโพสต์ประกาศทางการ (isOfficial = true) → แสดงผลแบบปักหมุด/ไม่สามารถถูกลบโดยเกษตรกร

---

### UC-08 รับการแจ้งเตือนการระบาด

| | |
|---|---|
| **Actor** | เกษตรกร |
| **Precondition** | มีการแจ้งเตือนที่ยัง active อยู่ในพื้นที่ |
| **Trigger** | เกิดจาก UC-11 (แอดมินกระจายแจ้งเตือน) |

**Main Flow**
1. เกษตรกรเปิดแอป — ไอคอนกระดิ่งที่แดชบอร์ดแสดง badge สีแดงพร้อมจำนวนแจ้งเตือนที่ยังไม่อ่าน (`AlertService.unreadCount`)
2. เกษตรกรแตะกระดิ่ง → เข้าหน้า "การแจ้งเตือน" — ระบบแสดงรายการ active alert เรียงล่าสุดก่อน
3. ระบบมาร์คทุกรายการที่แสดงว่า "อ่านแล้ว" (`markAllRead`) → badge หายไป
4. เกษตรกรแตะดูรายละเอียดแจ้งเตือน (โรค/แมลง, พื้นที่ที่ได้รับผลกระทบ, ข้อความคำแนะนำ)

---

### UC-09 ตรวจสอบและติดป้ายภาพที่โมเดลไม่มั่นใจ (Active Learning)

| | |
|---|---|
| **Actor** | แอดมิน |
| **Precondition** | มีภาพในคิว (`review_queue`, status = pending) จาก UC-03/UC-04 |
| **Extends** | จัดการชุดข้อมูลฝึกโมเดล (UC-10) |

**Main Flow**
1. แอดมินเปิดหน้า "คิวตรวจสอบ" — ระบบแสดงภาพที่ pending เรียงเก่าสุดก่อน (FIFO) พร้อมคำทายของโมเดลและค่าความเชื่อมั่น
2. แอดมินดูภาพ เทียบกับคำทายของโมเดล
3. แอดมินยืนยันป้ายที่ถูกต้อง (อาจตรงหรือไม่ตรงกับคำทายของโมเดล) → ระบบบันทึก `correctedLabelId`, เปลี่ยนสถานะเป็น labeled พร้อมเวลา
4. หรือแอดมินกด "ข้าม" หากภาพไม่ชัด/ใช้งานไม่ได้ → สถานะเปลี่ยนเป็น skipped
5. ระบบอัปเดตสถิติหน้าแดชบอร์ดแอดมิน: จำนวนรอตรวจ, จำนวนที่ติดป้ายวันนี้, ความแม่นยำสะสมของโมเดล (สัดส่วนที่โมเดลทายตรงกับแอดมิน)

**Postcondition:** ภาพที่ติดป้ายแล้วพร้อมถูกเพิ่มเข้าชุดข้อมูลฝึกโมเดลจริง (UC-10) ทำให้เกิดวงจร active learning ที่ยกระดับความแม่นยำของโมเดลรุ่นถัดไป — **นี่คือส่วนสำคัญที่แสดงความคิดริเริ่มของระบบ**

---

### UC-10 จัดการชุดข้อมูลฝึกโมเดล (CRUD)

| | |
|---|---|
| **Actor** | แอดมิน |
| **ตาราง** | `training_samples` (SQLite) |

**Main Flow**
1. แอดมินเปิดหน้า "ชุดข้อมูลเทรน" — ระบบแสดงจำนวนภาพต่อคลาส (GROUP BY labelId) เพื่อดูความสมดุลของข้อมูล
2. แอดมินกดปุ่ม + เพื่อเพิ่มตัวอย่างใหม่ → ถ่ายภาพ/เลือกจากคลังภาพ → เลือกประเภท (โรค/แมลง) → เลือกคลาส → ใส่บันทึก (ทางเลือก) → บันทึก → ระบบ INSERT แถวใหม่ (source = manual)
3. แอดมินแตะรายการที่มีอยู่เพื่อแก้ไข (เปลี่ยนคลาส/ภาพ/บันทึก) → ระบบ UPDATE
4. แอดมินลบตัวอย่างที่ไม่ต้องการ → ระบบ DELETE

**Alternative Flow**
- ตัวอย่างที่มาจาก UC-09 (ติดป้ายจากคิวตรวจสอบ) จะถูกเพิ่มเข้าที่นี่ด้วย source = review (ทางแนวคิด — ปัจจุบันเป็นการเชื่อมโยงเชิงตรรกะ ยังไม่มีปุ่ม "ย้ายเข้าชุดข้อมูล" อัตโนมัติในโค้ด)

---

### UC-11 ยืนยันและกระจายการแจ้งเตือนการระบาด

| | |
|---|---|
| **Actor** | แอดมิน |
| **Precondition** | มีคลัสเตอร์ "hot" (รายงานเดียวกัน ≥ 3 ครั้ง ในพื้นที่ geohash เดียวกัน ภายใน 14 วัน) |
| **Extends จาก** | ตรวจจับกลุ่มการระบาด (ประมวลผลจาก `community_reports`) |

**Main Flow**
1. แอดมินเปิดหน้า "แผนที่การระบาด" — ระบบประมวลผล `community_reports` แบบ real-time จัดกลุ่มตาม geohash-5 + ชนิดโรค/แมลง หาคลัสเตอร์ที่ "hot"
2. แอดมินแตะคลัสเตอร์ที่ต้องการดูรายละเอียด (จำนวนรายงาน, ช่วงเวลา, พื้นที่)
3. ระบบตรวจสอบว่าพื้นที่/โรคนี้เคยประกาศแจ้งเตือน active อยู่แล้วหรือไม่ (`hasActiveFor`) เพื่อกันประกาศซ้ำ
4. แอดมินกรอกข้อความแจ้งเตือน กำหนดรัศมีพื้นที่ (กม.) แล้วกด "ยืนยัน + กระจายแจ้งเตือน"
5. ระบบสร้างระเบียน `OutbreakAlert` ใหม่ (active = true) → ทันทีที่มีการเปิดแดชบอร์ดของเกษตรกรในพื้นที่ จะเห็น badge แจ้งเตือน (UC-08)
6. แอดมินสามารถ "ปิดเคส" ภายหลังเมื่อสถานการณ์คลี่คลาย → ระบบตั้ง active = false (แบนเนอร์หายไปจากฝั่งเกษตรกร)

---

### UC-12 จัดการบัญชีผู้ใช้งาน (CRUD)

| | |
|---|---|
| **Actor** | แอดมิน |
| **Storage** | SharedPreferences (JSON list), key `user_directory_v1` |

**Main Flow**
1. แอดมินเปิดหน้า "จัดการผู้ใช้" — ระบบแสดงรายชื่อผู้ใช้ทั้งหมดพร้อมจังหวัด, สถานะ, สิทธิ์, จำนวนภาพที่เคยติดป้าย
2. แอดมินสลับสถานะผู้ใช้ (ใช้งาน ⇄ ระงับ)
3. แอดมินให้/ถอดสิทธิ์แอดมินแก่ผู้ใช้รายใดรายหนึ่ง
4. แอดมินเพิ่มบัญชีแอดมินใหม่ด้วยตนเอง (ระบุชื่อ + จังหวัด)

---

## 4. ER Diagram

### 4.1 ภาพรวมสถาปัตยกรรมข้อมูล

RiceSmart เก็บข้อมูลไว้ **บนอุปกรณ์เท่านั้น** (ไม่มี backend ส่วนกลางในเวอร์ชันนี้) กระจายอยู่ 3 ชั้น:

| ชั้นเก็บข้อมูล | เอนทิตี | เหตุผล |
|---|---|---|
| **SQLite (`rice_smart.db`, สคีมา v2)** — มี CRUD จริงครบ 4 คลิก ตามที่อาจารย์กำหนด | `farmer_profile`, `diagnosis_history`, `community_posts` (+ comments แบบ embedded JSON), `training_samples` | ข้อมูลที่ต้องการ query/filter/update เป็นรายแถวจริงจัง |
| **SharedPreferences (JSON blob ต่อ key)** | `user_directory_v1` (AppUser), `community_reports_v1` (CommunityReport), `outbreak_alerts_v1` (OutbreakAlert), `review_queue_v1` (ReviewSample) | ของเดโม/พรีเซนต์ที่ยังไม่จำเป็นต้อง query เชิงสัมพันธ์ ออกแบบไว้ให้สลับเป็น Firestore ได้ภายหลังโดย public API เดิม |
| **Static asset (อ่านอย่างเดียว)** | `diseases.json`, `pests.json` (Knowledge Base) | อนุกรมวิธานของโรค/แมลง 5+5 คลาส คงที่ตามโมเดลที่เทรนไว้ |
| **หน่วยความจำชั่วคราว (ไม่ถูกบันทึก)** | `ChatMessage`, `OutbreakCluster` (คำนวณสดจาก community_reports ทุกครั้ง ไม่ persist) | ข้อมูลใช้แล้วทิ้งต่อเซสชัน/ต่อการคำนวณ |

> จุดสำคัญเชิงออกแบบ: **`CommunityReport` ไม่มีคอลัมน์ระบุตัวตนผู้ใช้ (authorId/farmerId) โดยตั้งใจ** — เพื่อรักษาความเป็นส่วนตัวของเกษตรกร (privacy-by-design) จึงไม่มีความสัมพันธ์ FK ตรงจาก `FarmerProfile` ไปยัง `CommunityReport` แม้ตัวรายงานจะเกิดจากการกระทำของเกษตรกรคนหนึ่งก็ตาม

### 4.2 Mermaid ER Diagram source (render ได้ทันทีที่ [mermaid.live](https://mermaid.live) หรือ GitHub/VS Code ที่รองรับ mermaid)

```mermaid
erDiagram
    FARMER_PROFILE {
        string id PK
        string name
        string provinceTh
        real latitude
        real longitude
        real farmSizeRai
        string preferredLlm
        string language
        string role
    }
    DIAGNOSIS_RECORD {
        string id PK
        string kind
        string labelTh
        string labelEn
        real confidence
        string recommendation
        string imagePath
        string severityLabel
        string note
        datetime detectedAt
    }
    COMMUNITY_POST {
        string id PK
        string authorId FK
        string authorName
        string provinceTh
        string text
        string imagePath
        boolean isOfficial
        datetime createdAt
        int likeCount
        boolean likedByMe
    }
    POST_COMMENT {
        string id PK
        string postId FK
        string authorName
        string text
        datetime createdAt
    }
    TRAINING_SAMPLE {
        string id PK
        string kind
        string labelId FK
        string imagePath
        string note
        string source
        datetime createdAt
        datetime updatedAt
    }
    APP_USER {
        string id PK
        string name
        string provinceTh
        string role
        string status
        int labelCount
    }
    COMMUNITY_REPORT {
        string id PK
        string kind
        string conditionId FK
        string conditionNameTh
        real confidence
        string geohash5
        string provinceTh
        datetime reportedAt
    }
    OUTBREAK_CLUSTER {
        string geohashPrefix PK
        string conditionId FK
        string conditionNameTh
        int reportCount
        datetime firstReport
        datetime lastReport
    }
    OUTBREAK_ALERT {
        string id PK
        string conditionId FK
        string conditionNameTh
        string areaLabel
        string provinceTh
        real radiusKm
        int pointCount
        string message
        datetime broadcastAt
        boolean active
    }
    REVIEW_SAMPLE {
        string id PK
        string kind
        string imagePath
        string aiGuessId FK
        string aiGuessTh
        real confidence
        string status
        string correctedLabelId FK
        datetime createdAt
        datetime reviewedAt
    }
    CONDITION {
        string id PK
        string kind
        string nameTh
        string nameEn
        string recommendation
    }

    FARMER_PROFILE ||--o{ DIAGNOSIS_RECORD : "scans (device-local)"
    FARMER_PROFILE ||--o{ COMMUNITY_POST : authors
    COMMUNITY_POST ||--o{ POST_COMMENT : has
    CONDITION ||--o{ DIAGNOSIS_RECORD : "labels (loose, by name)"
    CONDITION ||--o{ COMMUNITY_REPORT : classifies
    CONDITION ||--o{ TRAINING_SAMPLE : labels
    CONDITION ||--o{ REVIEW_SAMPLE : "ai guesses"
    COMMUNITY_REPORT }o--|| OUTBREAK_CLUSTER : "aggregates into (computed)"
    OUTBREAK_CLUSTER ||--o{ OUTBREAK_ALERT : "triggers broadcast"
    REVIEW_SAMPLE ||--o| TRAINING_SAMPLE : "becomes (when labeled)"
    APP_USER ||--o| FARMER_PROFILE : "admin's view of same person"
```

### 4.3 หมายเหตุความสัมพันธ์ที่ควรอธิบายในเอกสาร (เพราะไม่ใช่ FK บังคับจริงในโค้ด)

- `CONDITION` เป็นเอนทิตีเชิงแนวคิด (จาก `canonical_labels.dart` + `diseases.json`/`pests.json`) ไม่ใช่ตารางจริง — เป็น "ค่าคงที่" ที่ทุกตารางอ้างอิงถึงด้วย string id (เช่น `rice_blast`, `brown_planthopper`)
- `DIAGNOSIS_RECORD` ไม่ได้เก็บ `conditionId` โดยตรง เก็บเป็นชื่อที่แสดงผล (`labelTh`/`labelEn`) เท่านั้น — ความสัมพันธ์กับ `CONDITION` จึงเป็นแบบหลวม (loose, by name) ต่างจาก `CommunityReport`/`TrainingSample`/`ReviewSample` ที่เก็บ id ตรง ๆ
- `OUTBREAK_CLUSTER` **ไม่ถูกบันทึกลงดิสก์** เป็นผลลัพธ์จากการ query กลุ่ม (`detectOutbreaks()`) ที่คำนวณใหม่ทุกครั้งจาก `COMMUNITY_REPORT` ที่มีอยู่
- `APP_USER` กับ `FARMER_PROFILE` เป็นคนละ store กัน (คนละ key ใน SharedPreferences/SQLite) แม้จะแทนคน ๆ เดียวกันในเชิงแนวคิด — เป็นข้อจำกัดที่ควรระบุไว้เป็น Future Work (รวมบัญชีให้เป็นแหล่งเดียวเมื่อทำระบบ auth จริง)

---

## 5. ข้อจำกัดที่ควรระบุตรง ๆ ต่อกรรมการสอบ

1. ไม่มีระบบยืนยันตัวตน (auth) จริง — สมัคร/ล็อกอินเป็น UI mock
2. เก็บข้อมูลบนอุปกรณ์เท่านั้น ยังไม่มี backend ส่วนกลาง (Firebase เป็นแผนอนาคต ไม่ใช่ของปัจจุบัน)
3. โมเดลศัตรูพืชเทรนจริงแล้ว (MobileNetV2, TFLite INT8, test accuracy 87.0% บน Rice Pest Dataset จาก Zenodo, 5 คลาส) — ความแม่นยำต่ำกว่าโมเดลโรคพืช เพราะบางคลาส (เช่น brown_planthopper) มีจำนวนตัวอย่างน้อยและมีลักษณะคล้ายคลึงกับคลาสอื่น
4. โมเดลโรคพืชเทรนจริงแล้ว (MobileNetV2, TFLite, accuracy ~99% บน dataset) แต่ยังมี generalization gap กับภาพถ่ายภาคสนามจริง
5. ทั้งสองโมเดล (โรคและศัตรูพืช) เทรนบน dataset สาธารณะ ยังไม่ได้ตรวจสอบ generalization gap กับภาพถ่ายภาคสนามจริงในบริบทไทยอย่างเป็นระบบ
