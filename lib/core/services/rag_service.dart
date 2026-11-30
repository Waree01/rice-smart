// ============================================================
// rag_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการ RAG (Retrieval-Augmented Generation) ของแชตบอทพัสดี
// แปลงฐานความรู้ภาษาไทย (โรค ศัตรูพืช ระยะการเติบโต แนวปฏิบัติ) เป็นข้อความสั้น ๆ แล้วสร้าง embedding
// เก็บใน VectorStore และแคชลงเครื่อง จากนั้นตอนผู้ใช้ถามจะค้นข้อความที่ใกล้เคียงที่สุด
// แล้วประกอบเป็นส่วนต่อท้าย prompt ส่งให้ LlmGateway เพื่อให้ LLM ตอบอิงข้อมูลจริง
// ทำงานร่วมกับ EmbeddingService (สร้างเวกเตอร์) และ KnowledgeBase (ข้อมูลต้นทาง)
// ============================================================
import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/knowledge_base.dart';
import 'embedding_service.dart';
import 'vector_store.dart';

/// Retrieval-Augmented Generation service.
///
/// Index: the Thai KB (diseases, pests, stages, practices) is flattened
/// into short passages, embedded, and cached on disk so subsequent app
/// launches avoid the HuggingFace cost.
///
/// At query time we embed the user's question, pull the top-k closest
/// passages, and return a formatted prompt suffix that the
/// [LlmGateway] can inject as additional system context.
/// บริการ RAG: สร้างดัชนีเวกเตอร์จากฐานความรู้ และค้นข้อมูลอ้างอิงมาประกอบ prompt
class RagService {
  RagService({
    required EmbeddingService embedder,
    Logger? logger,
  })  : _embedder = embedder,
        _logger = logger ?? Logger();

  /// ตัวสร้าง embedding (เวกเตอร์ความหมาย) ของข้อความ
  final EmbeddingService _embedder;
  final Logger _logger;

  /// ที่เก็บเวกเตอร์ในหน่วยความจำ ใช้ค้นหาด้วย cosine similarity
  final VectorStore _store = VectorStore();

  /// คำนำหน้าคีย์แคชใน SharedPreferences (ต่อด้วยชื่อ backend; เปลี่ยน v1 เมื่อโครงสร้างดัชนีเปลี่ยน)
  static const _cacheKeyPrefix = 'rag_index_v1_';

  /// backend ของ embedding ที่ใช้ล่าสุด ต้องใช้ตัวเดียวกันตอนสร้างดัชนีและตอนค้น เพื่อให้เวกเตอร์เทียบกันได้
  EmbeddingBackend _lastBackend = EmbeddingBackend.wangchanberta;

  /// ดัชนีพร้อมใช้งานหรือยัง
  bool get isIndexed => !_store.isEmpty;

  /// จำนวนข้อความ (passage) ในดัชนี
  int get indexSize => _store.length;

  /// backend ที่กำลังใช้งานอยู่
  EmbeddingBackend get activeBackend => _lastBackend;

  /// Build the in-memory index. Reuses a cached copy if the cached
  /// backend matches [backend]; otherwise re-embeds the whole corpus.
  /// [apiKey] is an optional developer override; empty = use the server proxy.
  /// (คืน true เมื่อดัชนีพร้อมใช้ ไม่ว่าจะโหลดจากแคชหรือสร้างใหม่)
  Future<bool> buildIndex({
    required EmbeddingBackend backend,
    String apiKey = '',
  }) async {
    _lastBackend = backend;

    // ลองโหลดจากแคชก่อน เพื่อไม่ต้องเสียเวลา/ค่าเรียก API สร้าง embedding ซ้ำ
    final cacheKey = '$_cacheKeyPrefix${backend.name}';
    final cached = await _loadCache(cacheKey);
    if (cached) {
      _logger.i('RAG index loaded from cache (${_store.length} docs)');
      return true;
    }

    // ไม่มีแคช: แตกฐานความรู้เป็น passage แล้วสร้าง embedding ทีละรายการ
    final passages = await _buildPassages();
    _store.clear();
    // ลอง embed passage แรกก่อน ถ้า backend ใช้ไม่ได้ (เช่น เซิร์ฟเวอร์ยังไม่ตั้งคีย์) ไม่ต้องเสียเวลาทำที่เหลือ
    if (passages.isNotEmpty) {
      final probe = await _embedder.embed(
        text: passages.first.text,
        backend: backend,
        apiKey: apiKey,
      );
      if (probe == null) {
        _logger.w('RAG disabled: embedding backend $backend not available');
        return false;
      }
    }
    for (final p in passages) {
      final embedding = await _embedder.embed(
        text: p.text,
        backend: backend,
        apiKey: apiKey,
      );
      if (embedding == null) {
        _logger.w('Skipping passage ${p.id} — embedding failed');
        continue;
      }
      _store.add(
        Document(
          id: p.id,
          text: p.text,
          category: p.category,
          metadata: p.metadata,
          embedding: embedding,
        ),
      );
    }
    // บันทึกดัชนีลงแคชสำหรับการเปิดแอปครั้งถัดไป
    await _persistCache(cacheKey);
    _logger.i('RAG index built: ${_store.length} docs');
    return !_store.isEmpty;
  }

  /// Retrieve the top-[k] most relevant passages for [query] and wrap
  /// them into a Thai prompt suffix. Returns `null` if RAG isn't
  /// available so callers can degrade gracefully.
  /// (ใช้เป็น systemPromptSuffix ของ LlmGateway.sendMessage)
  Future<String?> buildPromptSuffix({
    required String query,
    String apiKey = '',
    int k = 3,
  }) async {
    if (_store.isEmpty) return null;
    // แปลงคำถามเป็นเวกเตอร์ด้วย backend เดียวกับตอนสร้างดัชนี
    final queryEmb = await _embedder.embed(
      text: query,
      backend: _lastBackend,
      apiKey: apiKey,
    );
    if (queryEmb == null) return null;
    // ค้นหา k passage ที่ใกล้เคียงคำถามที่สุด
    final hits = _store.search(queryEmb, k: k);
    if (hits.isEmpty) return null;
    // สร้างข้อความอ้างอิงภาษาไทยจาก passage ที่ค้นได้ เพื่อต่อท้าย prompt
    final buf = StringBuffer()
      ..writeln('ข้อมูลอ้างอิงจากฐานความรู้ (เรียงตามความเกี่ยวข้อง):');
    for (var i = 0; i < hits.length; i++) {
      final h = hits[i];
      buf.writeln('[${i + 1}] ${h.document.text.trim()}');
    }
    buf.writeln(
      'ให้ใช้ข้อมูลอ้างอิงข้างต้นประกอบการตอบ และถ้าข้อมูลไม่ครอบคลุมให้บอกตรง ๆ ครับ',
    );
    return buf.toString();
  }

  /// Flatten the KB into short, topic-focused passages for retrieval.
  /// (แต่ละ passage รวมชื่อ อาการ คำแนะนำ ฯลฯ ไว้ในข้อความเดียว เพื่อให้ค้นหาตรงหัวข้อ)
  Future<List<_Passage>> _buildPassages() async {
    final kb = KnowledgeBase.instance;
    final out = <_Passage>[];

    // passage ของโรคข้าว: ชื่อ อาการ คำแนะนำ และการป้องกัน
    for (final d in await kb.diseases()) {
      final name = d['nameTh'];
      final symptoms = (d['symptoms'] as List?)?.join(' ') ?? '';
      final rec = d['recommendation'] ?? '';
      final tips = (d['preventiveTips'] as List?)?.join(' ') ?? '';
      out.add(
        _Passage(
          id: 'disease_${d['id']}',
          category: 'disease',
          text: 'โรค$name: $symptoms คำแนะนำ: $rec การป้องกัน: $tips',
          metadata: {'source': 'disease', 'id': d['id']},
        ),
      );
    }

    // passage ของศัตรูพืช: ชื่อ ความเสียหาย และคำแนะนำ
    for (final p in await kb.pests()) {
      final name = p['nameTh'];
      final dmg = p['damage'] ?? '';
      final rec = p['recommendation'] ?? '';
      out.add(
        _Passage(
          id: 'pest_${p['id']}',
          category: 'pest',
          text: 'ศัตรูพืช$name: $dmg คำแนะนำ: $rec',
          metadata: {'source': 'pest', 'id': p['id']},
        ),
      );
    }

    // passage ของระยะการเติบโต: กิจกรรมหลักและข้อควรระวัง
    for (final s in await kb.stages()) {
      final name = s['nameTh'];
      final actions = (s['key_actions'] as List?)?.join(' ') ?? '';
      final alerts = (s['alerts'] as List?)?.join(' ') ?? '';
      out.add(
        _Passage(
          id: 'stage_${s['id']}',
          category: 'stage',
          text: 'ระยะ$name: $actions ข้อควรระวัง: $alerts',
          metadata: {'source': 'stage', 'id': s['id']},
        ),
      );
    }

    // passage ของแนวปฏิบัติทั่วไป: หัวข้อและเนื้อหา
    for (final b in await kb.practices()) {
      out.add(
        _Passage(
          id: 'practice_${b['id']}',
          category: 'practice',
          text: '${b['title']}: ${b['body']}',
          metadata: {'source': 'practice', 'id': b['id']},
        ),
      );
    }

    return out;
  }

  /// โหลดดัชนีที่แคชไว้ใน SharedPreferences (คืน false ถ้าไม่มีหรืออ่านไม่ได้)
  Future<bool> _loadCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return false;
      final decoded = json.decode(raw) as List<dynamic>;
      _store.loadJson(decoded);
      return !_store.isEmpty;
    } catch (e) {
      _logger.w('RAG cache load failed', error: e);
      return false;
    }
  }

  /// บันทึกดัชนีปัจจุบัน (รวม embedding) เป็น JSON ลง SharedPreferences
  Future<void> _persistCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, json.encode(_store.toJson()));
    } catch (e) {
      _logger.w('RAG cache persist failed', error: e);
    }
  }
}

/// ข้อความหนึ่งชิ้นที่ยังไม่ได้ใส่ embedding (ใช้ภายในไฟล์ระหว่างสร้างดัชนี)
class _Passage {
  final String id;
  final String category;
  final String text;
  final Map<String, dynamic> metadata;
  const _Passage({
    required this.id,
    required this.category,
    required this.text,
    required this.metadata,
  });
}
