// ============================================================
// benchmark_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าจอเบนช์มาร์กสำหรับนักพัฒนา/งานวิจัย (thesis) เปรียบเทียบ LLM หลายเจ้า
// โหลดชุดคำถามจาก assets/knowledge_base/benchmark_questions.json แล้วให้ BenchmarkRunner
// ส่งแต่ละคำถามผ่าน LlmGateway (จาก chatbot_providers.dart) ไปยัง provider ที่เลือก
// สรุปผล: จำนวนครั้ง ข้อผิดพลาด latency และความครอบคลุมของคีย์เวิร์ด พร้อมคัดลอกเป็น CSV
// ============================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/env.dart';
import '../../../core/services/benchmark_runner.dart';
import '../../../core/services/llm_gateway.dart';
import '../../../core/theme/app_colors.dart';
import '../../chatbot/providers/chatbot_providers.dart';

/// Load benchmark_questions.json from the asset bundle.
/// Lives here (not in BenchmarkRunner) so the runner stays Flutter-free
/// and can run under a plain `dart run` from `scripts/run_benchmark.dart`.
Future<List<BenchmarkQuestion>> _loadBundledQuestions() async {
  final raw = await rootBundle
      .loadString('assets/knowledge_base/benchmark_questions.json');
  final root = json.decode(raw) as Map<String, dynamic>;
  final list = (root['questions'] as List).cast<Map<String, dynamic>>();
  return list.map(BenchmarkQuestion.fromJson).toList();
}

/// Developer / thesis screen: runs every benchmark question against
/// every configured LLM provider and tabulates the results.
/// หน้าจอเบนช์มาร์ก: ใช้ ConsumerStatefulWidget เพราะมี state ของการรัน/ผลลัพธ์ และต้องอ่าน provider
class BenchmarkScreen extends ConsumerStatefulWidget {
  const BenchmarkScreen({super.key});

  @override
  ConsumerState<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

/// State ของหน้าเบนช์มาร์ก เก็บ provider ที่เลือก สถานะการรัน และผลลัพธ์
class _BenchmarkScreenState extends ConsumerState<BenchmarkScreen> {
  /// provider ที่ผู้ใช้ติ๊กเลือกไว้วัด (เริ่มต้นเลือกทุกตัว)
  final Set<String> _selectedProviders = {
    for (final p in LlmGateway.providers) p.id,
  };

  /// true ขณะกำลังรันเบนช์มาร์ก (ล็อกปุ่มและแสดงแถบความคืบหน้า)
  bool _running = false;

  /// ความคืบหน้า 0.0-1.0 (จำนวนที่ทำเสร็จ / ทั้งหมด)
  double _progress = 0;

  /// ผลรายคำถามต่อ provider (หนึ่งแถวต่อหนึ่งคู่ provider x คำถาม)
  List<BenchmarkResult> _results = [];

  /// ผลสรุปรายค่าย provider (ค่าเฉลี่ย latency/coverage, จำนวน error)
  Map<String, ProviderSummary> _summary = {};

  /// ชุดคำถามที่โหลดจาก asset
  List<BenchmarkQuestion> _questions = [];

  /// รันเบนช์มาร์ก: ล้างผลเก่า -> โหลดคำถาม -> ให้ runner ถามทุก provider ที่เลือก
  /// -> อัปเดตแถบความคืบหน้า -> สรุปผล (ถ้าล้มเหลวแจ้งผ่าน SnackBar)
  Future<void> _run() async {
    // สร้าง runner โดยใช้ gateway ตัวเดียวกับแชตบอต เพื่อให้ผลวัดตรงกับที่ผู้ใช้ได้รับจริง
    final runner = BenchmarkRunner(gateway: ref.read(llmGatewayProvider));
    setState(() {
      _running = true;
      _progress = 0;
      _results = [];
      _summary = {};
    });
    try {
      _questions = await _loadBundledQuestions();
      final results = await runner.run(
        questions: _questions,
        providers: _selectedProviders.toList(),
        apiKeys: Env.providerKeys,
        // callback รายงานความคืบหน้าทุกครั้งที่ทำเสร็จหนึ่งรายการ
        onProgress: (done, total) {
          setState(() => _progress = total == 0 ? 0 : done / total);
        },
      );
      setState(() {
        _results = results;
        _summary = runner.summarize(results);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เบนช์มาร์กล้มเหลว: $e')),
      );
    } finally {
      setState(() => _running = false);
    }
  }

  /// คัดลอกผลทั้งหมดเป็น CSV ลงคลิปบอร์ด เพื่อนำไปวางใน Excel วิเคราะห์ต่อ
  Future<void> _copyCsv() async {
    final runner = BenchmarkRunner(gateway: ref.read(llmGatewayProvider));
    final csv = runner.toCsv(_results);
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('คัดลอก CSV แล้ว — วางลง Excel ได้เลย')),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ส่วนบน: คำอธิบาย + กล่องเลือก provider (checkbox)
    return Scaffold(
      appBar: AppBar(
        title: const Text('LLM Benchmark'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'เปรียบเทียบคำตอบของ LLM แต่ละตัวกับชุดคำถามเกษตรภาษาไทย ใช้สำหรับงานวิจัย thesis',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'เลือก provider ที่จะวัด',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final p in LlmGateway.providers)
                    CheckboxListTile(
                      value: _selectedProviders.contains(p.id),
                      title: Text(p.displayName),
                      subtitle: Text(p.model),
                      dense: true,
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selectedProviders.add(p.id);
                          } else {
                            _selectedProviders.remove(p.id);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // แถบความคืบหน้า (แสดงเฉพาะตอนรัน) และปุ่มเริ่ม/คัดลอก CSV
          if (_running) LinearProgressIndicator(value: _progress),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed:
                      _running || _selectedProviders.isEmpty ? null : _run,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('เริ่มเบนช์มาร์ก'),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _results.isEmpty ? null : _copyCsv,
                icon: const Icon(Icons.copy),
                label: const Text('Copy CSV'),
              ),
            ],
          ),
          // แสดงตารางสรุปและรายละเอียดคำตอบ เมื่อมีผลแล้วเท่านั้น
          if (_summary.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SummaryTable(summary: _summary),
            const SizedBox(height: 16),
            Text(
              'รายละเอียดคำตอบ (${_results.length} แถว)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final r in _results) _ResultTile(result: r),
          ],
        ],
      ),
    );
  }
}

/// ตารางสรุปผลต่อ provider: จำนวนรัน, error, latency เฉลี่ย (ms) และ coverage เฉลี่ย (%)
/// coverage = สัดส่วนคีย์เวิร์ดที่คาดหวังซึ่งปรากฏในคำตอบ
class _SummaryTable extends StatelessWidget {
  final Map<String, ProviderSummary> summary;
  const _SummaryTable({required this.summary});

  @override
  Widget build(BuildContext context) {
    final rows = summary.values.toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            const Text(
              'สรุปต่อ provider',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DataTable(
              columns: const [
                DataColumn(label: Text('Provider')),
                DataColumn(label: Text('Runs')),
                DataColumn(label: Text('Err'), numeric: true),
                DataColumn(label: Text('Latency'), numeric: true),
                DataColumn(label: Text('Coverage'), numeric: true),
              ],
              rows: [
                for (final s in rows)
                  DataRow(
                    cells: [
                      DataCell(Text(s.provider)),
                      DataCell(Text('${s.runs}')),
                      DataCell(Text('${s.errorCount}')),
                      DataCell(
                        Text('${s.meanLatencyMs.toStringAsFixed(0)} ms'),
                      ),
                      DataCell(
                        Text('${(s.meanCoverage * 100).toStringAsFixed(0)}%'),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// แถวผลรายคำถามแบบพับได้: หัวข้อแสดง provider/รหัสคำถาม/สถิติ กางออกดูคำตอบเต็ม
class _ResultTile extends StatelessWidget {
  final BenchmarkResult result;
  const _ResultTile({required this.result});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ExpansionTile(
        title: Text('[${result.provider}] ${result.questionId}'),
        subtitle: Text(
          'coverage ${(result.coverage * 100).toStringAsFixed(0)}% · '
          '${result.latencyMs} ms · ${result.keywordHits}/${result.keywordTotal} keywords',
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(result.answer),
          ),
        ],
      ),
    );
  }
}
