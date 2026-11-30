// ============================================================
// vector_store.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ที่เก็บเวกเตอร์ (vector store) แบบง่ายในหน่วยความจำสำหรับระบบ RAG
// เก็บ Document (ข้อความ + embedding) และค้นหา top-k ที่ใกล้เคียงคำถามด้วย cosine similarity
// ถูกใช้โดย RagService เท่านั้น มีฟังก์ชันแปลงเป็น/จาก JSON เพื่อแคช embedding ลงเครื่อง
// ============================================================
/// A single retrievable chunk: a short Thai passage plus its embedding.
/// เอกสารหนึ่งชิ้นที่ค้นคืนได้: ข้อความภาษาไทยสั้น ๆ พร้อมเวกเตอร์ embedding
class Document {
  /// รหัสเอกสาร เช่น disease_xxx
  final String id;

  /// เนื้อหาที่จะส่งให้ LLM เป็นข้อมูลอ้างอิง
  final String text;
  final String category; // 'disease', 'pest', 'stage', 'practice'
  /// ข้อมูลประกอบ เช่น แหล่งที่มาและ id เดิมในฐานความรู้
  final Map<String, dynamic> metadata;

  /// เวกเตอร์ความหมายของข้อความ (ผ่านการ normalize แล้ว)
  final List<double> embedding;

  const Document({
    required this.id,
    required this.text,
    required this.category,
    required this.metadata,
    required this.embedding,
  });

  /// แปลงเป็น JSON เพื่อบันทึกลงแคช
  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'category': category,
        'metadata': metadata,
        'embedding': embedding,
      };

  /// สร้าง Document จาก JSON ที่แคชไว้
  factory Document.fromJson(Map<String, dynamic> json) => Document(
        id: json['id'] as String,
        text: json['text'] as String,
        category: json['category'] as String,
        metadata: (json['metadata'] as Map).cast<String, dynamic>(),
        embedding: (json['embedding'] as List)
            .map((e) => (e as num).toDouble())
            .toList(),
      );
}

/// Search result with its similarity score.
/// ผลการค้นหา: เอกสารพร้อมคะแนนความคล้าย (ยิ่งสูงยิ่งเกี่ยวข้อง)
class ScoredDocument {
  final Document document;
  final double score;
  const ScoredDocument({required this.document, required this.score});
}

/// In-memory vector store. Small enough (< 1000 docs) that brute-force
/// cosine similarity is plenty fast — we don't need an HNSW index here.
///
/// Embeddings are pre-normalized by [EmbeddingService], so cosine
/// similarity reduces to a dot product.
/// (ใช้กับ RagService: เพิ่มเอกสาร ค้นหา และโหลด/บันทึก JSON)
class VectorStore {
  /// รายการเอกสารทั้งหมดในหน่วยความจำ
  final List<Document> _docs = [];

  /// จำนวนเอกสารในที่เก็บ
  int get length => _docs.length;

  /// ที่เก็บว่างหรือไม่
  bool get isEmpty => _docs.isEmpty;

  /// รายการเอกสารแบบอ่านอย่างเดียว
  List<Document> get documents => List.unmodifiable(_docs);

  /// เพิ่มเอกสารหนึ่งชิ้น
  void add(Document doc) => _docs.add(doc);

  /// เพิ่มเอกสารหลายชิ้น
  void addAll(Iterable<Document> docs) => _docs.addAll(docs);

  /// ล้างเอกสารทั้งหมด
  void clear() => _docs.clear();

  /// Top-[k] documents by cosine similarity with [query]. Returns an
  /// empty list if the store is empty or vector dims mismatch.
  /// (คืนผลเรียงจากคะแนนมากไปน้อย)
  List<ScoredDocument> search(List<double> query, {int k = 4}) {
    if (_docs.isEmpty || query.isEmpty) return const [];
    // คำนวณคะแนนความคล้ายกับทุกเอกสาร (ข้ามเอกสารที่มิติเวกเตอร์ไม่ตรงกัน)
    final scored = <ScoredDocument>[];
    for (final doc in _docs) {
      if (doc.embedding.length != query.length) continue;
      final score = _dot(query, doc.embedding);
      scored.add(ScoredDocument(document: doc, score: score));
    }
    // เรียงจากคะแนนสูงสุดและเลือกเฉพาะ k อันดับแรก
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(k).toList();
  }

  /// ผลคูณจุด (dot product) ของสองเวกเตอร์ ใช้เป็น cosine similarity เมื่อเวกเตอร์ normalize แล้ว
  static double _dot(List<double> a, List<double> b) {
    var s = 0.0;
    for (var i = 0; i < a.length; i++) {
      s += a[i] * b[i];
    }
    return s;
  }

  /// Serialize the whole store. Useful to cache embeddings to disk so
  /// we only pay the HuggingFace cost once per corpus version.
  List<Map<String, dynamic>> toJson() => _docs.map((d) => d.toJson()).toList();

  /// โหลดเอกสารจาก JSON ที่แคชไว้ (ล้างของเดิมก่อน)
  void loadJson(List<dynamic> raw) {
    _docs
      ..clear()
      ..addAll(
        raw.cast<Map<String, dynamic>>().map((m) => Document.fromJson(m)),
      );
  }
}
