// ============================================================
// outbreak_detail_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้ายืนยันและกระจายคำเตือนการระบาดของแอดมิน: แสดงสรุป cluster ที่เข้าเกณฑ์ระบาด (OutbreakCluster)
// ตัวอย่างข้อความที่จะส่ง และปุ่มปิดเคส/กระจายเตือน เมื่อกระจายเตือนจะบันทึกผ่าน AlertService
// และโพสต์ประกาศลงฟีดชุมชน เพื่อให้เกษตรกรเห็นแบนเนอร์เตือนบนแดชบอร์ด เปิดมาจาก outbreak_map_screen.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/community_report.dart';
import '../../community/providers/community_providers.dart';
import '../providers/admin_providers.dart';

/// Outbreak confirmation + broadcast (mockup screen 12).
///
/// The admin reviews a hot [OutbreakCluster] and either closes the case
/// or broadcasts a warning, which becomes the red banner farmers see on
/// their dashboard (screen 13).
/// cluster ที่ส่งมาทาง go_router extra; null ได้ (จะใช้ cluster แรกที่ระบาดแทน)
class OutbreakDetailScreen extends ConsumerStatefulWidget {
  final OutbreakCluster? cluster;
  const OutbreakDetailScreen({super.key, this.cluster});

  @override
  ConsumerState<OutbreakDetailScreen> createState() =>
      _OutbreakDetailScreenState();
}

class _OutbreakDetailScreenState extends ConsumerState<OutbreakDetailScreen> {
  /// In-flight guard: a double tap must not broadcast twice.
  bool _broadcasting = false;

  /// รัศมีเฝ้าระวังเป็นกิโลเมตร ใช้ทั้งในข้อความเตือนและข้อมูลประกาศ
  static const _radiusKm = 5.0;

  /// สร้างข้อความเตือนภาษาไทยที่จะส่งให้เกษตรกร จากชื่อโรค/ศัตรูพืชของ cluster
  String _message(OutbreakCluster c) =>
      'พบการระบาดของ${c.conditionNameTh}ใกล้พื้นที่ของคุณ '
      '(ในรัศมี ${_radiusKm.toStringAsFixed(0)} กม.) '
      'ตรวจแปลงนาและงดให้น้ำขัง';

  /// กดกระจายเตือน -> บันทึกประกาศ (AlertService) + โพสต์ลงฟีดชุมชน แล้วกลับแผนที่
  /// ขั้นตอน: 1) สร้างประกาศเตือน 2) ประกาศในฟีด 3) รีเฟรชข้อมูล 4) แจ้งผลด้วย SnackBar
  Future<void> _broadcast(OutbreakCluster c) async {
    if (_broadcasting) return;
    setState(() => _broadcasting = true);
    try {
      await _doBroadcast(c);
    } finally {
      if (mounted) setState(() => _broadcasting = false);
    }
  }

  Future<void> _doBroadcast(OutbreakCluster c) async {
    // ชื่อพื้นที่: ใช้จังหวัดถ้ามี ไม่งั้นใช้ข้อความกลาง
    final area = c.provinceTh ?? 'พื้นที่เฝ้าระวัง';
    // กันกระจายซ้ำ: มีประกาศที่ยังใช้งานอยู่สำหรับโรคนี้ใน cell เดียวกันแล้ว
    if (await ref
        .read(alertServiceProvider)
        .hasActiveFor(c.conditionId, c.geohash5)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('มีประกาศเตือนนี้อยู่แล้ว')),
      );
      return;
    }
    await ref.read(alertServiceProvider).broadcast(
          cluster: c,
          areaLabel: area,
          message: _message(c),
          radiusKm: _radiusKm,
        );
    // Also publish to the community feed as an official announcement so
    // every farmer sees the verified outbreak in their feed.
    await ref.read(communityFeedServiceProvider).postAnnouncement(
          conditionNameTh: c.conditionNameTh,
          message: _message(c),
          provinceTh: c.provinceTh,
        );
    // ล้างแคชฟีดชุมชนและข้อมูลแอดมินให้โหลดใหม่ เพื่อให้ประกาศใหม่ปรากฏ
    ref.invalidate(feedPostsProvider);
    refreshAdmin(ref);
    // กันใช้ context หลังหน้าถูกปิดระหว่างรอ await
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('กระจายเตือน${c.conditionNameTh}ไปยัง$area แล้ว')),
    );
    context.go('/admin/map');
  }

  @override
  Widget build(BuildContext context) {
    // Use the passed cluster, or fall back to the first HOT cluster (e.g.
    // after a hot-reload that drops the `extra` payload); otherwise show an
    // empty state — never broadcast a mere "watch" cluster by accident.
    final hot =
        ref.watch(outbreakClustersProvider).valueOrNull?.where((c) => c.isHot);
    final c = widget.cluster ?? (hot?.isNotEmpty == true ? hot!.first : null);

    return Scaffold(
      appBar: AppBar(
        title: const Text('รายละเอียดการระบาด'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
      ),
      body: c == null
          ? const Center(child: Text('ไม่พบข้อมูลการระบาด'))
          : _Body(
              cluster: c,
              message: _message(c),
              onClose: () => context.go('/admin/map'),
              onBroadcast: _broadcasting ? null : () => _broadcast(c),
            ),
    );
  }
}

/// เนื้อหาหน้ารายละเอียด: การ์ดเตือน, สถิติ, รายละเอียดเป็นคู่ คีย์-ค่า, ตัวอย่างข้อความ, ปุ่มปิดเคส/กระจายเตือน
class _Body extends StatelessWidget {
  final OutbreakCluster cluster;
  final String message;
  final VoidCallback onClose;
  final VoidCallback? onBroadcast;

  const _Body({
    required this.cluster,
    required this.message,
    required this.onClose,
    required this.onBroadcast,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ส่วนหัว: การ์ดสีแดงบอกว่าโรค/ศัตรูพืชนี้เข้าเกณฑ์ระบาด
          // Top alert card — redFill bg + redBorder + redInk content
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.redFill,
              borderRadius: BorderRadius.circular(12),
              border: const Border.fromBorderSide(
                BorderSide(color: AppColors.redBorder),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber, color: AppColors.redInk),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cluster.conditionNameTh,
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                          color: AppColors.redInk,
                        ),
                      ),
                      const Text(
                        'ตรวจพบเข้าเกณฑ์การระบาด',
                        style: TextStyle(color: AppColors.redInk),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // แถบสถิติ 3 ช่อง (ค่าจริงจาก cluster): จุดรายงาน, ในเซลล์นี้, ช่วงเวลา
          // Stat bar — 3 surfaceMuted tiles
          Row(
            children: [
              _Stat(
                label: 'จุดรายงาน',
                value: '${cluster.reportCount}',
                color: AppColors.redInk,
              ),
              const SizedBox(width: 8),
              _Stat(label: 'ในเซลล์นี้', value: '${cluster.cellCount}'),
              const SizedBox(width: 8),
              _Stat(
                label: 'ช่วงเวลา (ใน 14 วัน)',
                value: '${cluster.windowDays} วัน',
              ),
            ],
          ),
          const SizedBox(height: 16),
          // รายละเอียด: พื้นที่ (ไม่แสดงตัวเลขที่ไม่มีในข้อมูลจริง)
          _Kv(label: 'พื้นที่', value: cluster.provinceTh ?? '—', last: true),
          const SizedBox(height: 16),
          const Text(
            'ตัวอย่างที่จะส่งให้ผู้ใช้',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          // ตัวอย่างการแจ้งเตือนที่เกษตรกรจะเห็น (พรีวิวก่อนกดส่ง)
          // Green preview card — primaryDark bg + white text
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.notifications_active,
                  color: Colors.white,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'เตือน${cluster.conditionNameTh}ระบาด',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        message,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ปุ่มล่าง: ปิดเคส (กลับแผนที่ ไม่ส่งอะไร) / กระจายเตือน (ส่งจริง)
          // Bottom row: ghost OutlinedButton + error ElevatedButton
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                  label: const Text('ปิดเคส'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onBroadcast,
                  icon: const Icon(Icons.send),
                  label: const Text('กระจายเตือน'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ช่องสถิติเล็ก (ชื่อ + ตัวเลข) กว้างเท่ากันในแถวเดียวด้วย Expanded
class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Stat({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: color ?? AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// แถว คีย์-ค่า ชิดซ้าย/ขวา มีเส้นคั่นด้านล่าง ยกเว้นแถวสุดท้าย (last = true)
class _Kv extends StatelessWidget {
  final String label;
  final String value;
  final bool last;
  const _Kv({required this.label, required this.value, this.last = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.border),
              ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
