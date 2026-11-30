// ============================================================
// core/constants/app_constants.dart
// ------------------------------------------------------------
// ค่าคงที่ระดับแอป: ชื่อแอป/แชทบอท, path ไฟล์โมเดล TFLite และ labels, ขนาดภาพอินพุต,
// เกณฑ์ความมั่นใจ, URL ของ API ภายนอก, คีย์เก็บข้อมูลในเครื่อง, รหัสแอดมิน และรายชื่อ LLM
// ใช้ร่วมกันทั้งชั้น service และ UI เพื่อไม่ให้ค่าถูกกระจายอยู่หลายที่
// ============================================================

/// Application-wide constants
///
/// (ภาษาไทย) ที่รวมค่าคงที่ของแอป — ใช้ constructor แบบ private เพื่อไม่ให้สร้างอินสแตนซ์
class AppConstants {
  AppConstants._();

  // ชื่อแอปและชื่อแชทบอท (ภาษาอังกฤษ/ไทย) สำหรับแสดงผล
  // App Info
  static const String appName = 'RiceSmart';
  static const String appNameThai = 'ไรซ์สมาร์ท';
  // ชื่อที่ผู้ใช้เห็นคือ "น้องข้าวหอม" (ชาวนาเสมือน); ชื่อในโค้ด/เอกสารยังใช้ Pasadee
  static const String chatbotName = 'Nong Khao Hom';
  static const String chatbotNameThai = 'น้องข้าวหอม';

  // ตำแหน่งไฟล์โมเดล TFLite และไฟล์รายชื่อคลาส (labels) ใน assets
  // ลำดับบรรทัดใน labels ต้องตรงกับลำดับเอาต์พุตของโมเดล
  // AI Model Files (TFLite) — actual asset filenames produced by the training
  // pipelines in ml/disease_model and ml/pest_model.
  static const String diseaseModelPath = 'assets/models/rice_disease.tflite';
  static const String pestModelPath = 'assets/models/rice_pest.tflite';
  static const String diseaseLabelsPath = 'assets/models/disease_labels.txt';
  static const String pestLabelsPath = 'assets/models/pest_labels.txt';

  // ขนาดภาพที่ป้อนเข้าโมเดล (224x224 พิกเซล) และเกณฑ์ความมั่นใจขั้นต่ำ 0.75
  // ถ้าต่ำกว่านี้ถือว่า "ไม่แน่ใจ" และส่งเข้าคิวให้แอดมินตรวจ
  // Image Processing
  static const int imageInputSize = 224; // MobileNetV2 input
  static const double confidenceThreshold = 0.75;

  // ปลายทาง API ภายนอก: กรมอุตุนิยมวิทยา (TMD) และ NASA POWER สำหรับข้อมูลอากาศ
  // API Endpoints
  static const String tmdBaseUrl = 'https://data.tmd.go.th/nwpapi/v1';
  static const String nasaPowerUrl =
      'https://power.larc.nasa.gov/api/temporal/daily/point';

  // คีย์สำหรับเก็บค่าตั้งค่าเล็กๆ ในเครื่อง (ธีม ภาษา สถานะ onboarding)
  // Storage Keys
  static const String themeKey = 'theme_mode';
  static const String localeKey = 'locale';
  static const String onboardingKey = 'onboarding_complete';

  // id ของผู้ให้บริการ LLM ที่ gateway แชตรองรับ (ต้องตรงกับ Env.providerKeys)
  // Supported LLM Providers (chat) — Typhoon only
  static const List<String> llmProviders = [
    'typhoon',
  ];
}
