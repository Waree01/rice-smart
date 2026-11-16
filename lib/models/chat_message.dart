// ============================================================
// models/chat_message.dart
// ------------------------------------------------------------
// โมเดลข้อความแชทระหว่างผู้ใช้กับพัสดี (ChatMessage) และบทบาทของผู้พูด
// ใช้ในหน้าแชทบอทและ provider ของแชท รองรับสถานะกำลังโหลด/ผิดพลาด
// และบันทึกเป็น JSON เพื่อเก็บประวัติการสนทนา
// ============================================================

/// Roles in a Pasadee chat turn.
///
/// (ภาษาไทย) user = ผู้ใช้, assistant = พัสดี (AI), system = คำสั่งระบบ
enum ChatRole { user, assistant, system }

/// A single turn in a Pasadee conversation.
///
/// (ภาษาไทย) ข้อความหนึ่งรอบในบทสนทนา มี id, ผู้พูด, เนื้อหา, เวลา และสถานะต่างๆ
class ChatMessage {
  final String id;
  final ChatRole role;
  final String content;
  final DateTime timestamp;

  /// LLM provider that generated this message, if any (e.g. 'typhoon').
  final String? provider;

  /// True while the assistant is still streaming / loading.
  final bool isLoading;

  /// True if the call errored — [content] holds a human-readable message.
  final bool isError;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.provider,
    this.isLoading = false,
    this.isError = false,
  });

  /// สำเนาที่แก้ได้เฉพาะเนื้อหา/สถานะ/ผู้ให้บริการ — ใช้อัปเดตข้อความเดิมระหว่างสตรีมคำตอบจาก LLM
  ChatMessage copyWith({
    String? content,
    bool? isLoading,
    bool? isError,
    String? provider,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      timestamp: timestamp,
      provider: provider ?? this.provider,
      isLoading: isLoading ?? this.isLoading,
      isError: isError ?? this.isError,
    );
  }

  /// แปลงเป็น JSON เพื่อบันทึก (ไม่เก็บ isLoading เพราะเป็นสถานะชั่วคราว)
  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.name,
        'content': content,
        'timestamp': timestamp.toIso8601String(),
        'provider': provider,
        'isError': isError,
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        role: ChatRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => ChatRole.assistant,
        ),
        content: json['content'] as String,
        timestamp: DateTime.parse(json['timestamp'] as String),
        provider: json['provider'] as String?,
        isError: json['isError'] as bool? ?? false,
      );
}
