// ============================================================
// chat_bubble.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ตฟองข้อความแชตหนึ่งฟอง ใช้ในหน้า chatbot_screen.dart
// ผู้ใช้อยู่ขวา (สีหลัก) พัสดีอยู่ซ้าย (สีเทา) ข้อความผิดพลาดใช้สีแดง
// คำตอบของพัสดีแสดงเป็น Markdown และมีแอนิเมชันจุดสามจุดระหว่างรอคำตอบ
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/chat_message.dart';

/// One chat message bubble — user on the right, Pasadee on the left.
/// ข้อมูลของข้อความ (บทบาท เนื้อหา สถานะกำลังโหลด/ผิดพลาด ผู้ให้บริการ LLM)
class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  const ChatBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    // กำหนดฝั่งของฟอง (ขวา = ผู้ใช้, ซ้าย = พัสดี)
    final isUser = message.role == ChatRole.user;
    final align = isUser ? Alignment.centerRight : Alignment.centerLeft;

    // เลือกสีพื้นฟอง: ผิดพลาด = แดง, ผู้ใช้ = สีหลัก, พัสดี = เทา
    final Color bg;
    if (message.isError) {
      bg = AppColors.redFill;
    } else if (isUser) {
      bg = AppColors.primary;
    } else {
      bg = AppColors.surfaceMuted;
    }

    final Color fg = isUser ? Colors.white : AppColors.textPrimary;

    // Bubble shape: radius 12 all corners, small corner on the tail side.
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(12),
      topRight: const Radius.circular(12),
      bottomLeft: Radius.circular(isUser ? 12 : 3),
      bottomRight: Radius.circular(isUser ? 3 : 12),
    );

    // ตัวฟอง: จำกัดความกว้าง 78% ของจอ เพื่อให้ข้อความยาวขึ้นบรรทัดใหม่
    return Align(
      alignment: align,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: borderRadius,
        ),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            // เนื้อหา: กำลังโหลด = จุดกระพริบ / ผู้ใช้ = ข้อความธรรมดา / พัสดี = Markdown (เลือกคัดลอกได้)
            if (message.isLoading)
              const _TypingIndicator()
            else if (isUser)
              SelectableText(
                message.content,
                style: TextStyle(
                  color: fg,
                  fontSize: 14,
                  height: 1.45,
                ),
              )
            else
              MarkdownBody(
                data: message.content,
                selectable: true,
                styleSheet:
                    MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                  p: TextStyle(
                    color: fg,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ),
            // ป้ายบอกว่าคำตอบมาจาก LLM เจ้าไหน (ใช้เปรียบเทียบคุณภาพในงานวิจัย)
            if (!isUser && message.provider != null && !message.isLoading) ...[
              const SizedBox(height: 6),
              Text(
                'via ${message.provider}',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// แอนิเมชัน "กำลังพิมพ์" แบบจุดสามจุดไล่ความจางทีละจุด แสดงตอนรอคำตอบจาก LLM
class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator();
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  /// ตัวควบคุมแอนิเมชันที่วนซ้ำทุก 1.2 วินาที
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  /// คืนทรัพยากรของ AnimationController เพื่อกัน memory leak
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // วาดจุด 3 จุด แต่ละจุดเลื่อนเฟสต่างกันตามลำดับ i ทำให้ดูเหมือนคลื่น
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = ((_ctrl.value * 3) - i).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: 0.3 + 0.7 * (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0),
                child: const Text(
                  '•',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
