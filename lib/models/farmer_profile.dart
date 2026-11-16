// ============================================================
// models/farmer_profile.dart
// ------------------------------------------------------------
// โมเดลโปรไฟล์เกษตรกร (FarmerProfile): ชื่อ จังหวัด พิกัด ขนาดนา โมเดล LLM ที่ชอบ ภาษา และบทบาท
// เก็บในเครื่องผ่าน ProfileRepository ใช้ปรับคำตอบของพัสดีและตรวจสิทธิ์แอดมิน
// ============================================================

/// User profile stored locally (and optionally synced to Firestore).
///
/// (ภาษาไทย) ข้อมูลโปรไฟล์ของเจ้าของเครื่อง (immutable)
class FarmerProfile {
  final String id;
  final String name;
  final String? provinceTh;
  final double? latitude;
  final double? longitude;

  /// Area under cultivation in Thai rai.
  final double? farmSizeRai;

  /// Preferred LLM provider id for Pasadee ('typhoon' default).
  final String preferredLlm;

  /// UI language ('th' / 'en').
  final String language;

  /// Access role: `'user'` (farmer, default) or `'admin'` (เจ้าหน้าที่
  /// ควบคุมคุณภาพ + ติดป้ายข้อมูล). Gates the admin-side screens.
  final String role;

  const FarmerProfile({
    required this.id,
    required this.name,
    this.provinceTh,
    this.latitude,
    this.longitude,
    this.farmSizeRai,
    this.preferredLlm = 'typhoon',
    this.language = 'th',
    this.role = 'user',
  });

  /// จริงเมื่อบทบาทเป็น admin — ใช้ควบคุมการเข้าถึงหน้าฝั่งแอดมิน
  bool get isAdmin => role == 'admin';

  /// สร้างสำเนาที่เปลี่ยนเฉพาะฟิลด์ที่ระบุ (id คงเดิมเสมอ)
  FarmerProfile copyWith({
    String? name,
    String? provinceTh,
    double? latitude,
    double? longitude,
    double? farmSizeRai,
    String? preferredLlm,
    String? language,
    String? role,
    bool clearLocation = false,
  }) {
    return FarmerProfile(
      id: id,
      name: name ?? this.name,
      provinceTh: provinceTh ?? this.provinceTh,
      // clearLocation drops the stored GPS (null args mean "unchanged").
      latitude: clearLocation ? null : (latitude ?? this.latitude),
      longitude: clearLocation ? null : (longitude ?? this.longitude),
      farmSizeRai: farmSizeRai ?? this.farmSizeRai,
      preferredLlm: preferredLlm ?? this.preferredLlm,
      language: language ?? this.language,
      role: role ?? this.role,
    );
  }

  /// แปลงอ็อบเจกต์เป็น JSON (Map) เพื่อบันทึกลงที่เก็บข้อมูลในเครื่อง
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'provinceTh': provinceTh,
        'latitude': latitude,
        'longitude': longitude,
        'farmSizeRai': farmSizeRai,
        'preferredLlm': preferredLlm,
        'language': language,
        'role': role,
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory FarmerProfile.fromJson(Map<String, dynamic> json) => FarmerProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        provinceTh: json['provinceTh'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        farmSizeRai: (json['farmSizeRai'] as num?)?.toDouble(),
        preferredLlm: json['preferredLlm'] as String? ?? 'typhoon',
        language: json['language'] as String? ?? 'th',
        role: json['role'] as String? ?? 'user',
      );
}
