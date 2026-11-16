// ============================================================
// cloud_second_opinion.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ต "ความเห็นที่สองจากคลาวด์": เมื่อผู้ใช้กดปุ่มเอง จะส่งรูปไปให้ LLM แบบ multimodal
//             (Claude หรือ Gemini ผ่าน MultimodalVisionService) ช่วยตรวจซ้ำผลของโมเดลบนเครื่อง
//             ใช้ทั้งกับโรค (DiseaseResultCard) และศัตรูพืช โดยรูปจะออกนอกเครื่องเฉพาะเมื่อผู้ใช้กดยืนยัน
//             เพื่อรักษาความเป็นส่วนตัว
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/env.dart';
import '../../../core/services/multimodal_vision_service.dart';
import '../../../core/theme/app_colors.dart';

/// Button + inline panel that asks a cloud vision LLM for a second
/// opinion on the image. Kept as an opt-in action so the default on-
/// device path stays privacy-preserving — a photo only leaves the
/// device when the farmer explicitly taps "ถามผู้เชี่ยวชาญคลาวด์".
///
/// มี 2 สถานะหลัก: ก่อนถาม (แสดงปุ่ม+ตัวเลือก provider) และหลังได้คำตอบ (แสดงข้อความแบบ Markdown)
class CloudSecondOpinion extends ConsumerStatefulWidget {
  /// พาธรูปที่จะส่งไปให้ LLM วิเคราะห์
  final String imagePath;

  /// true = วิเคราะห์ศัตรูพืช, false = วิเคราะห์โรคข้าว (เลือก prompt ต่างกัน)
  final bool isPest;
  const CloudSecondOpinion({
    super.key,
    required this.imagePath,
    this.isPest = false,
  });

  @override
  ConsumerState<CloudSecondOpinion> createState() => _CloudSecondOpinionState();
}

/// state ของวิดเจ็ต เก็บผลลัพธ์ ข้อผิดพลาด สถานะโหลด และ provider ที่เลือก
class _CloudSecondOpinionState extends ConsumerState<CloudSecondOpinion> {
  /// service ที่เรียก API ของ LLM แบบรับภาพ
  final _service = MultimodalVisionService();
  // ผลที่ได้จากคลาวด์ (null = ยังไม่ได้ถาม)
  CloudVisionResult? _result;
  // ข้อความผิดพลาดล่าสุด (ถ้ามี)
  String? _error;
  // กำลังรอคำตอบจากคลาวด์หรือไม่ (ใช้ปิดปุ่มและแสดงตัวหมุน)
  bool _loading = false;
  // provider ที่ผู้ใช้เลือก (ค่าเริ่มต้น Claude)
  String _provider = 'claude';

  /// รายการ provider ที่เลือกได้: คีย์ที่ส่งให้ service -> ชื่อที่แสดง
  static const _providers = {
    'claude': 'Claude',
    'gemini': 'Gemini',
  };

  /// ส่งรูปไปถามคลาวด์: เลือก API key ตาม provider แล้วเรียก analyzePest/analyzeDisease
  /// จัดการสถานะ loading/error ให้ UI อัปเดตตามไปด้วย
  Future<void> _run() async {
    // เริ่มโหลด และล้าง error เดิม
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // เลือก API key ตาม provider (อ่านจาก Env ไม่ฝังในโค้ด)
      final apiKey =
          _provider == 'claude' ? Env.claudeApiKey : Env.geminiApiKey;
      // เลือกว่าจะวิเคราะห์เป็นศัตรูพืชหรือโรคข้าว
      final result = widget.isPest
          ? await _service.analyzePest(
              imagePath: widget.imagePath,
              provider: _provider,
              apiKey: apiKey,
            )
          : await _service.analyzeDisease(
              imagePath: widget.imagePath,
              provider: _provider,
              apiKey: apiKey,
            );
      setState(() => _result = result);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      // ไม่ว่าสำเร็จหรือล้มเหลว ต้องหยุดสถานะโหลดเสมอ
      setState(() => _loading = false);
    }
  }

  @override
  // ถ้าได้คำตอบแล้ว -> แสดงกล่องผลลัพธ์จากผู้เชี่ยวชาญคลาวด์ (Markdown เลือกคัดลอกได้)
  Widget build(BuildContext context) {
    if (_result != null) {
      return Container(
        decoration: BoxDecoration(
          color: AppColors.blueFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.cloud_done,
                  color: AppColors.blueInk,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'ผู้เชี่ยวชาญคลาวด์ '
                  '(${_providers[_result!.provider] ?? _result!.provider})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    color: AppColors.blueInk,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // เนื้อหาคำตอบจาก LLM เป็น Markdown
            MarkdownBody(data: _result!.text, selectable: true),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.help_outline,
                color: AppColors.blueInk,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ไม่แน่ใจผลการวินิจฉัย?',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'ขอความเห็นที่สองจาก LLM บนคลาวด์ — ภาพจะถูกส่งออกนอกเครื่องเฉพาะเมื่อคุณกดปุ่มนี้',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // ตัวเลือก provider (Claude / Gemini)
              DropdownButton<String>(
                value: _provider,
                underline: const SizedBox.shrink(),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                ),
                items: [
                  for (final entry in _providers.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (v) => setState(() => _provider = v ?? 'claude'),
              ),
              const Spacer(),
              // ปุ่มส่งภาพไปถามคลาวด์ (ปิดขณะกำลังโหลด และแสดงตัวหมุนแทนไอคอน)
              ElevatedButton.icon(
                onPressed: _loading ? null : _run,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined),
                label: const Text('ถามคลาวด์'),
              ),
            ],
          ),
          // แสดงข้อความผิดพลาดใต้ปุ่มเมื่อเรียกคลาวด์ไม่สำเร็จ
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.redInk, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
