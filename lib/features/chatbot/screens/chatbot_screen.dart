// ============================================================
// chatbot_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าจอแชตบอต "พัสดี" (Pasadee) — UI หลักของผู้ช่วยชาวนา
// แสดงบทสนทนาจาก chatbotControllerProvider (chatbot_providers.dart) ซึ่งส่งคำถามผ่าน LlmGateway + RAG
// รองรับพิมพ์/พูดผ่านไมค์ (VoiceService), อ่านคำตอบออกเสียง, เลือก LLM provider
// และรับ prompt เริ่มต้นจากหน้าตรวจโรค/ศัตรูพืช ผ่าน go_router extra (initialPrompt)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/llm_gateway.dart';
import '../../../core/services/voice_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/chat_message.dart';
import '../providers/chatbot_providers.dart';
import '../widgets/chat_bubble.dart';

/// Pasadee Chatbot Screen.
///
/// Lives on top of the multi-LLM [LlmGateway]: chooses a preferred
/// provider, streams (well, polls) the response, and renders markdown
/// replies. Supports a pre-seeded prompt via `GoRouterState.extra` so
/// the disease/pest detection screens can hand a diagnosis over to
/// Pasadee for follow-up. The mic button feeds Thai speech recognition
/// directly into the input; toggling auto-speak makes Pasadee read
/// replies aloud.
class ChatbotScreen extends ConsumerStatefulWidget {
  /// Optional prompt to auto-send on first build (used when navigating
  /// from disease/pest screens).
  /// ถ้ามีค่า จะถูกส่งให้พัสดีอัตโนมัติเมื่อเปิดหน้า (ส่งต่อผลวินิจฉัยมาถามต่อ)
  final String? initialPrompt;
  const ChatbotScreen({super.key, this.initialPrompt});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

/// State ของหน้าแชต: เก็บช่องพิมพ์ ตัวเลื่อน ตัวอ่านเสียง และสถานะไมค์
class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  /// ตัวควบคุมช่องพิมพ์ข้อความ
  final TextEditingController _input = TextEditingController();

  /// ตัวควบคุมการเลื่อนรายการแชต (ใช้เลื่อนลงล่างสุดเมื่อมีข้อความใหม่)
  final ScrollController _scroll = ScrollController();

  /// บริการเสียง: แปลงเสียงพูดเป็นข้อความ (STT) และอ่านข้อความออกเสียง (TTS)
  final VoiceService _voice = VoiceService();

  /// กันไม่ให้ส่ง initialPrompt ซ้ำเมื่อ widget ถูก rebuild
  bool _didSeed = false;

  /// true ขณะไมค์กำลังฟัง
  bool _listening = false;

  /// id ของข้อความล่าสุดที่อ่านออกเสียงไปแล้ว กันอ่านซ้ำ
  String? _lastSpokenMessageId;

  /// ส่ง initialPrompt ครั้งเดียวหลังเฟรมแรกวาดเสร็จ (ต้องรอเพื่อให้ ref ใช้งานได้ปลอดภัย)
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didSeed && widget.initialPrompt != null) {
      _didSeed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref
            .read(chatbotControllerProvider.notifier)
            .send(widget.initialPrompt!);
      });
    }
  }

  /// คืนทรัพยากร และหยุดเสียงที่กำลังอ่านอยู่เมื่อออกจากหน้า
  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _voice.stopSpeaking();
    super.dispose();
  }

  /// ส่งข้อความที่พิมพ์ไปยัง ChatbotController แล้วล้างช่องพิมพ์ (ข้ามถ้าว่าง)
  void _handleSend() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    ref.read(chatbotControllerProvider.notifier).send(text);
  }

  /// สลับเปิด/ปิดไมค์: เมื่อกำลังฟังให้หยุด, ไม่เช่นนั้นเริ่มฟังภาษาไทย
  /// และใส่ผลถอดเสียงลงช่องพิมพ์แบบเรียลไทม์ (ผู้ใช้กดส่งเองได้)
  Future<void> _toggleMic() async {
    if (_listening) {
      await _voice.stopListening();
      setState(() => _listening = false);
      return;
    }
    // เริ่มฟัง: onResult ถูกเรียกทุกครั้งที่ได้ข้อความบางส่วน/สุดท้ายจากตัวรู้จำเสียง
    final ok = await _voice.startListening(
      onResult: (text, isFinal) {
        setState(() => _input.text = text);
        if (isFinal) {
          setState(() => _listening = false);
        }
      },
    );
    // เปิดไมค์ไม่ได้ (เช่น ไม่ได้ให้สิทธิ์) -> แจ้งผู้ใช้
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('เปิดไมค์ไม่สำเร็จ — ตรวจสอบ permission')),
      );
    } else if (mounted) {
      setState(() => _listening = true);
    }
  }

  /// เลื่อนรายการแชตลงล่างสุดแบบนุ่มนวล เพื่อให้เห็นข้อความล่าสุด
  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// อ่านคำตอบล่าสุดของพัสดีออกเสียง เฉพาะเมื่อเปิด auto-speak
  /// และเป็นข้อความที่เสร็จสมบูรณ์ (ไม่ใช่กำลังโหลด/ผิดพลาด) และยังไม่เคยอ่านมาก่อน
  void _maybeSpeakLatest(List<ChatMessage> messages, bool autoSpeak) {
    if (!autoSpeak || messages.isEmpty) return;
    final last = messages.last;
    if (last.role != ChatRole.assistant) return;
    if (last.isLoading || last.isError) return;
    if (last.id == _lastSpokenMessageId) return;
    _lastSpokenMessageId = last.id;
    _voice.speak(last.content);
  }

  @override
  Widget build(BuildContext context) {
    // อ่านสถานะที่ UI ต้องใช้: ข้อความ, LLM ที่เลือก, โหมดอ่านออกเสียง, RAG พร้อมหรือยัง
    final messages = ref.watch(chatbotControllerProvider);
    final preferred = ref.watch(preferredLlmProvider);
    final autoSpeak = ref.watch(autoSpeakProvider);
    final ragReady = ref.watch(ragReadyProvider);

    // เมื่อมีข้อความเปลี่ยน: เลื่อนลงล่างสุดและอ่านออกเสียง (หลังวาดเฟรมเสร็จ)
    ref.listen(chatbotControllerProvider, (_, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
        _maybeSpeakLatest(next, autoSpeak);
      });
    });

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.chatHeader,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        // หัว AppBar: อวาตาร์ "พ" ชื่อพัสดี ไอคอน RAG และป้ายชื่อ LLM ที่เลือก
        title: Row(
          children: [
            const CircleAvatar(
              backgroundColor: Colors.white24,
              radius: 16,
              child: Text(
                'พ',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'พัสดี',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Text(
                  'ผู้ช่วยชาวนาอัจฉริยะ',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            const Spacer(),
            // ไอคอนหนังสือ = ฐานความรู้ RAG พร้อมใช้งาน
            if (ragReady)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: 'RAG พร้อมใช้',
                  child: Icon(
                    Icons.auto_stories,
                    size: 16,
                    color: Colors.white70,
                  ),
                ),
              ),
            Flexible(
              child: _ProviderPill(selected: preferred),
            ),
          ],
        ),
        // ปุ่มบน AppBar: ไมค์ / เปิด-ปิดอ่านออกเสียง / ล้างประวัติ / เปลี่ยน LLM
        actions: [
          // Microphone toggle — kept as a visible action per spec
          IconButton(
            tooltip: _listening ? 'หยุดฟัง' : 'พูดคำถามของคุณ',
            icon: Icon(_listening ? Icons.mic : Icons.mic_none),
            onPressed: _toggleMic,
          ),
          IconButton(
            tooltip: autoSpeak ? 'ปิดเสียงพัสดี' : 'ให้พัสดีพูด',
            icon: Icon(autoSpeak ? Icons.volume_up : Icons.volume_off),
            onPressed: () {
              final next = !autoSpeak;
              ref.read(autoSpeakProvider.notifier).state = next;
              if (!next) _voice.stopSpeaking();
            },
          ),
          IconButton(
            tooltip: 'ล้างประวัติ',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () =>
                ref.read(chatbotControllerProvider.notifier).clear(),
          ),
          IconButton(
            tooltip: 'เปลี่ยนผู้ช่วย',
            icon: const Icon(Icons.tune),
            onPressed: () => _showProviderSheet(context),
          ),
        ],
      ),
      // ส่วนเนื้อหา: รายการแชต (รายการแรกคือคำถามยอดนิยม) + แถบพิมพ์ข้อความด้านล่าง
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return const _SuggestedPrompts();
                  return ChatBubble(message: messages[index - 1]);
                },
              ),
            ),
            _InputBar(
              controller: _input,
              onSend: _handleSend,
              onMic: _toggleMic,
              listening: _listening,
            ),
          ],
        ),
      ),
    );
  }

  /// เปิด bottom sheet ให้เลือก LLM provider ที่พัสดีจะใช้ (เพื่อเปรียบเทียบคุณภาพคำตอบ)
  /// แล้วเก็บค่าที่เลือกลง preferredLlmProvider
  Future<void> _showProviderSheet(BuildContext context) async {
    final selected = ref.read(preferredLlmProvider);
    final providers = LlmGateway.providers;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 4),
              child: Row(
                children: [
                  Icon(Icons.psychology_outlined),
                  SizedBox(width: 8),
                  Text(
                    'เลือกผู้ช่วยของพัสดี',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'พัสดีใช้ LLM แต่ละตัวต่างกัน เพื่อเปรียบเทียบคุณภาพคำตอบ',
                style: TextStyle(color: AppColors.textMuted),
              ),
            ),
            const Divider(),
            ...providers.map(
              (p) => RadioListTile<String>(
                value: p.id,
                // ignore: deprecated_member_use
                groupValue: selected,
                title: Text(p.displayName),
                subtitle: Text(p.model),
                // ignore: deprecated_member_use
                onChanged: (v) => Navigator.of(ctx).pop(v),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      ref.read(preferredLlmProvider.notifier).state = picked;
    }
  }
}

/// ป้ายเล็กบน AppBar แสดงชื่อ LLM provider ที่เลือกอยู่ (ถ้าไม่พบ id ใช้ตัวแรกของรายการ)
class _ProviderPill extends StatelessWidget {
  final String selected;
  const _ProviderPill({required this.selected});

  @override
  Widget build(BuildContext context) {
    final display = LlmGateway.providers
        .firstWhere(
          (p) => p.id == selected,
          orElse: () => LlmGateway.providers.first,
        )
        .displayName;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        display,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// แถบป้อนข้อความด้านล่าง: ช่องพิมพ์ + ปุ่มส่ง (ส่งได้ทั้งกดปุ่มและกด Enter)
/// ฮินต์เปลี่ยนเป็น "กำลังฟัง..." เมื่อไมค์เปิดอยู่
class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onMic;
  final bool listening;
  const _InputBar({
    required this.controller,
    required this.onSend,
    required this.onMic,
    required this.listening,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: listening ? 'กำลังฟัง...' : 'พิมพ์ข้อความ…',
                hintStyle: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 14,
                ),
                filled: true,
                fillColor: AppColors.background,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 1.6),
                ),
              ),
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: 8),
          // ปุ่มส่งทรงกลม
          // Circular send button — primary bg, white icon
          Material(
            color: AppColors.primary,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSend,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.send, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ชิปคำถามยอดนิยม กดแล้วส่งคำถามนั้นให้พัสดีทันที
class _SuggestedPrompts extends ConsumerWidget {
  const _SuggestedPrompts();

  /// รายการคำถามตัวอย่างที่แสดงเป็นชิป
  static const _prompts = [
    'ข้าวพันธุ์ไหนเหมาะกับภาคกลางในช่วงฝนแล้ง',
    'ฝนตกหนักติดต่อกัน 3 วัน ควรดูแลนาอย่างไร',
    'ลดต้นทุนปุ๋ยเคมีได้อย่างไรบ้าง',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'คำถามยอดนิยม',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _prompts)
                ActionChip(
                  label: Text(p),
                  onPressed: () =>
                      ref.read(chatbotControllerProvider.notifier).send(p),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
