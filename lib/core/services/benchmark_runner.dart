// ============================================================
// benchmark_runner.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: เครื่องมือวัดผล (benchmark) ชุดคำถาม-คำตอบของแชตบอตพัสดี สำหรับเปรียบเทียบผู้ให้บริการ LLM หลายเจ้า
//   วนทุกคู่ (คำถาม x ผู้ให้บริการ) เรียกผ่าน LlmGateway วัดเวลาตอบ และนับคีย์เวิร์ดที่คาดหวังในคำตอบ
//   สรุปผลเป็นค่าเฉลี่ยรายผู้ให้บริการและส่งออกเป็น CSV เพื่อนำไปใส่ตารางในวิทยานิพนธ์
//   ไม่พึ่ง Flutter จึงรันด้วย dart run แบบออฟไลน์ได้ ส่วนการโหลดคำถามเป็นหน้าที่ของผู้เรียก
// ============================================================

import 'package:logger/logger.dart';

import 'llm_gateway.dart';

// Note: this file is intentionally Flutter-free so it can run under a
// plain `dart run` for offline benchmarking. Question loading happens
// in the caller (UI uses rootBundle; CLI reads from File directly).

/// A single question from the thesis Q&A benchmark.
///
/// คำถามหนึ่งข้อในชุดทดสอบ พร้อมหมวดหมู่และคำสำคัญที่คำตอบที่ดีควรมี
class BenchmarkQuestion {
  final String id;
  final String category;
  final String question;
  final List<String> expectedKeywords;
  const BenchmarkQuestion({
    required this.id,
    required this.category,
    required this.question,
    required this.expectedKeywords,
  });

  /// สร้างคำถามจาก JSON ของไฟล์ชุดคำถาม (ถ้าไม่มี expected_keywords จะเป็นรายการว่าง)
  factory BenchmarkQuestion.fromJson(Map<String, dynamic> json) =>
      BenchmarkQuestion(
        id: json['id'] as String,
        category: json['category'] as String,
        question: json['question'] as String,
        expectedKeywords:
            ((json['expected_keywords'] as List?) ?? const []).cast<String>(),
      );
}

/// Result row — one (question × provider) pair.
///
/// ผลลัพธ์หนึ่งแถวของคู่ (คำถาม x ผู้ให้บริการ) ประกอบด้วยคำตอบ เวลา และจำนวนคีย์เวิร์ดที่พบ
class BenchmarkResult {
  final String questionId;
  final String category;
  final String provider;
  final String answer;
  final int latencyMs;
  final int keywordHits;
  final int keywordTotal;

  /// คะแนนรวม 0..1 ใช้เมื่อมีเกณฑ์ตรวจ (rubric) ภายนอกมาให้คะแนนเพิ่ม
  final double? score; // 0..1, filled if a rubric is applied

  const BenchmarkResult({
    required this.questionId,
    required this.category,
    required this.provider,
    required this.answer,
    required this.latencyMs,
    required this.keywordHits,
    required this.keywordTotal,
    this.score,
  });

  /// สัดส่วนคีย์เวิร์ดที่พบต่อที่คาดหวัง (0..1) ถ้าไม่มีคีย์เวิร์ดให้เป็น 0 เพื่อกันหารด้วยศูนย์
  double get coverage => keywordTotal == 0 ? 0.0 : keywordHits / keywordTotal;

  /// Serialize to CSV — easy to paste into Excel / thesis tables.
  // escape เครื่องหมายคำพูดตามมาตรฐาน CSV และตัดการขึ้นบรรทัดใหม่ในคำตอบ เพื่อให้หนึ่งผลลัพธ์เป็นหนึ่งบรรทัด
  String toCsvRow() {
    final safeAnswer = answer.replaceAll('"', '""').replaceAll('\n', ' ');
    return '$questionId,$category,$provider,$latencyMs,'
        '$keywordHits,$keywordTotal,'
        '${coverage.toStringAsFixed(3)},'
        '"$safeAnswer"';
  }

  /// หัวคอลัมน์ CSV ต้องเรียงตรงกับ toCsvRow
  static const csvHeader =
      'question_id,category,provider,latency_ms,keyword_hits,keyword_total,coverage,answer';
}

/// Runs the benchmark — iterates all (question × provider) pairs and
/// records answers + metrics. Designed to be driven from a dev screen
/// or CI job.
///
/// ตัวรันการทดสอบ: รับ LlmGateway แล้วรวบรวมผลของทุกคู่คำถาม/ผู้ให้บริการ
class BenchmarkRunner {
  BenchmarkRunner({
    required LlmGateway gateway,
    Logger? logger,
  })  : _gateway = gateway,
        _logger = logger ?? Logger();

  /// เกตเวย์ LLM ที่ใช้ส่งคำถามจริง
  final LlmGateway _gateway;

  /// ตัวบันทึก log ของการข้าม/ความล้มเหลวระหว่างรัน
  final Logger _logger;

  /// Run [questions] across [providers] using [apiKeys]. Progress is
  /// streamed through [onProgress] (current, total).
  Future<List<BenchmarkResult>> run({
    required List<BenchmarkQuestion> questions,
    required List<String> providers,
    required Map<String, String> apiKeys,
    void Function(int done, int total)? onProgress,
  }) async {
    // เตรียมตัวแปรสะสมผลและตัวนับความคืบหน้า
    final results = <BenchmarkResult>[];
    final total = questions.length * providers.length;
    var done = 0;

    // วนทุกคำถามและทุกผู้ให้บริการ (ลำดับแบบอนุกรม เพื่อไม่ชน rate limit ของ API)
    for (final q in questions) {
      for (final provider in providers) {
        // ข้ามผู้ให้บริการที่ไม่มี API key แต่ยังนับความคืบหน้าให้ครบ
        final key = apiKeys[provider] ?? '';
        if (key.isEmpty) {
          _logger.d('Skip $provider (no key)');
          done++;
          onProgress?.call(done, total);
          continue;
        }
        try {
          // ส่งคำถามไปยังผู้ให้บริการที่ระบุ แล้วให้คะแนนจากคีย์เวิร์ดที่พบในคำตอบ
          final response = await _gateway.sendMessage(
            userMessage: q.question,
            preferredProvider: provider,
            apiKeys: {provider: key},
          );
          final hits = _countKeywordHits(response.content, q.expectedKeywords);
          results.add(
            BenchmarkResult(
              questionId: q.id,
              category: q.category,
              provider: response.provider,
              answer: response.content,
              latencyMs: response.latencyMs,
              keywordHits: hits,
              keywordTotal: q.expectedKeywords.length,
            ),
          );
        } catch (e) {
          // กรณีล้มเหลว บันทึกเป็นแถว "ERROR:" แทนการหยุดทั้งชุด เพื่อให้ได้สถิติความเสถียรด้วย
          _logger.w('Benchmark ${q.id} / $provider failed', error: e);
          results.add(
            BenchmarkResult(
              questionId: q.id,
              category: q.category,
              provider: provider,
              answer: 'ERROR: $e',
              latencyMs: 0,
              keywordHits: 0,
              keywordTotal: q.expectedKeywords.length,
            ),
          );
        }
        done++;
        onProgress?.call(done, total);
      }
    }
    return results;
  }

  /// Simple keyword-based scoring: count how many of the expected
  /// keywords appear in the answer (case-insensitive substring). Not a
  /// substitute for human evaluation but fine for quick triage.
  ///
  /// นับจำนวนคีย์เวิร์ดที่ปรากฏในคำตอบ
  int _countKeywordHits(String answer, List<String> keywords) {
    final lower = answer.toLowerCase();
    var hits = 0;
    for (final kw in keywords) {
      if (lower.contains(kw.toLowerCase())) hits++;
    }
    return hits;
  }

  /// Aggregate per-provider summary (mean latency, mean coverage).
  ///
  /// จัดกลุ่มผลตามผู้ให้บริการแล้วคำนวณสถิติสรุปของแต่ละราย
  Map<String, ProviderSummary> summarize(List<BenchmarkResult> results) {
    final byProvider = <String, List<BenchmarkResult>>{};
    for (final r in results) {
      byProvider.putIfAbsent(r.provider, () => []).add(r);
    }
    return {
      for (final entry in byProvider.entries)
        entry.key: ProviderSummary.from(entry.key, entry.value),
    };
  }

  /// แปลงผลทั้งหมดเป็นข้อความ CSV (หัวคอลัมน์ + หนึ่งแถวต่อผลลัพธ์)
  String toCsv(List<BenchmarkResult> results) {
    final buf = StringBuffer(BenchmarkResult.csvHeader)..writeln();
    for (final r in results) {
      buf.writeln(r.toCsvRow());
    }
    return buf.toString();
  }
}

/// สถิติสรุปรายผู้ให้บริการ: จำนวนรัน จำนวนข้อผิดพลาด เวลาตอบเฉลี่ย และ coverage เฉลี่ย
class ProviderSummary {
  final String provider;

  /// จำนวนรันทั้งหมด (รวมที่ผิดพลาด)
  final int runs;

  /// จำนวนรันที่ผิดพลาด (คำตอบขึ้นต้นด้วย ERROR:)
  final int errorCount;

  /// เวลาตอบเฉลี่ยเป็นมิลลิวินาที คิดเฉพาะรันที่สำเร็จ
  final double meanLatencyMs;

  /// coverage เฉลี่ย คิดเฉพาะรันที่สำเร็จ
  final double meanCoverage;

  const ProviderSummary({
    required this.provider,
    required this.runs,
    required this.errorCount,
    required this.meanLatencyMs,
    required this.meanCoverage,
  });

  /// คำนวณสถิติจากแถวผลลัพธ์ของผู้ให้บริการหนึ่งราย โดยแยกแถวที่ผิดพลาดออกจากค่าเฉลี่ย
  factory ProviderSummary.from(String provider, List<BenchmarkResult> rows) {
    if (rows.isEmpty) {
      return ProviderSummary(
        provider: provider,
        runs: 0,
        errorCount: 0,
        meanLatencyMs: 0,
        meanCoverage: 0,
      );
    }
    final errors = rows.where((r) => r.answer.startsWith('ERROR:')).length;
    final successRows =
        rows.where((r) => !r.answer.startsWith('ERROR:')).toList();
    final latency = successRows.isEmpty
        ? 0.0
        : successRows.fold<num>(0, (acc, r) => acc + r.latencyMs) /
            successRows.length;
    final cov = successRows.isEmpty
        ? 0.0
        : successRows.fold<double>(0.0, (acc, r) => acc + r.coverage) /
            successRows.length;
    return ProviderSummary(
      provider: provider,
      runs: rows.length,
      errorCount: errors,
      meanLatencyMs: latency.toDouble(),
      meanCoverage: cov,
    );
  }
}
