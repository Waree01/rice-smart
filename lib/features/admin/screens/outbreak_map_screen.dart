// ============================================================
// outbreak_map_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าแผนที่เฝ้าระวังการระบาดของแอดมิน: แผนที่จริง (flutter_map + OpenStreetMap)
// วาดวงรัศมี 5 กม. และหมุดของแต่ละ cluster (แดง = ระบาด, เหลือง = เฝ้าระวัง)
// พร้อมการ์ดเตือนของ cluster ที่เกินเกณฑ์ แตะเพื่อไปหน้า outbreak_detail_screen.dart
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/community_report.dart';
import '../../community/providers/community_providers.dart';
import '../widgets/admin_bottom_nav.dart';

/// Outbreak surveillance map (mockup screen 11).
///
/// Draws every [OutbreakCluster] on a real OpenStreetMap map with a 5 km
/// circle, plus a card per hot cluster that opens the broadcast screen.
class OutbreakMapScreen extends ConsumerWidget {
  const OutbreakMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clusters = ref.watch(outbreakClustersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('แผนที่เฝ้าระวัง'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
      ),
      body: clusters.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดแผนที่ไม่สำเร็จ: $e')),
        data: (list) {
          final hot = list.where((c) => c.isHot).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _MapView(
                clusters: list,
                onTap: (c) => context.push('/admin/outbreak', extra: c),
              ),
              const SizedBox(height: 12),
              const _Legend(),
              const SizedBox(height: 16),
              if (hot.isEmpty)
                const Card(
                  color: AppColors.greenFill,
                  child: ListTile(
                    leading: Icon(
                      Icons.verified_outlined,
                      color: AppColors.greenInk,
                    ),
                    title: Text('ยังไม่พบการระบาดเกินเกณฑ์'),
                    subtitle: Text(
                      'ระบบจะรวมจุดที่ AI ยืนยันโรคเดียวกันโดยอัตโนมัติ',
                    ),
                  ),
                )
              else
                for (final c in hot)
                  _OutbreakAlertCard(
                    cluster: c,
                    onTap: () => context.push('/admin/outbreak', extra: c),
                  ),
            ],
          );
        },
      ),
      bottomNavigationBar: const AdminBottomNav(current: 3),
    );
  }
}

/// Real map: one 5 km circle + tappable marker per cluster.
/// ไม่มี cluster -> กึ่งกลางประเทศไทย; มี -> ปรับกรอบให้เห็นทุก cluster
class _MapView extends StatefulWidget {
  final List<OutbreakCluster> clusters;
  final void Function(OutbreakCluster) onTap;
  const _MapView({required this.clusters, required this.onTap});

  @override
  State<_MapView> createState() => _MapViewState();
}

class _MapViewState extends State<_MapView> {
  static const _radiusM = 5000.0;

  final _controller = MapController();

  List<LatLng> _points(List<OutbreakCluster> l) =>
      l.map((c) => LatLng(c.centerLat, c.centerLng)).toList();

  /// Re-fit the camera when the cluster set changes (e.g. clusters arriving
  /// after the first empty snapshot).
  @override
  void didUpdateWidget(covariant _MapView old) {
    super.didUpdateWidget(old);
    if (!listEquals(_points(old.clusters), _points(widget.clusters))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refit());
    }
  }

  void _refit() {
    if (!mounted) return;
    final points = _points(widget.clusters);
    try {
      if (points.isEmpty) {
        _controller.move(const LatLng(15.87, 100.99), 5.5);
      } else if (points.length == 1) {
        _controller.move(points.first, 11);
      } else {
        _controller.fitCamera(
          CameraFit.coordinates(
            coordinates: points,
            padding: const EdgeInsets.all(48),
            maxZoom: 12,
          ),
        );
      }
    } catch (_) {
      // Map not ready yet; the next cluster change will refit.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clusters = widget.clusters;
    final onTap = widget.onTap;
    final points = _points(clusters);
    final options = points.isEmpty
        ? const MapOptions(
            initialCenter: LatLng(15.87, 100.99),
            initialZoom: 5.5,
          )
        : (points.length == 1
            ? MapOptions(initialCenter: points.first, initialZoom: 11)
            : MapOptions(
                initialCameraFit: CameraFit.coordinates(
                  coordinates: points,
                  padding: const EdgeInsets.all(48),
                  maxZoom: 12,
                ),
              ));

    Color colorOf(OutbreakCluster c) =>
        c.isHot ? AppColors.error : AppColors.adminAmber;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 1.1,
        child: FlutterMap(
          mapController: _controller,
          options: options,
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.nenoteerawat.rice_smart',
            ),
            CircleLayer(
              circles: [
                for (final c in clusters)
                  CircleMarker(
                    point: LatLng(c.centerLat, c.centerLng),
                    radius: _radiusM,
                    useRadiusInMeter: true,
                    color: colorOf(c).withValues(alpha: 0.18),
                    borderColor: colorOf(c),
                    borderStrokeWidth: 1.5,
                  ),
              ],
            ),
            MarkerLayer(
              markers: [
                for (final c in clusters)
                  Marker(
                    point: LatLng(c.centerLat, c.centerLng),
                    width: 40,
                    height: 40,
                    child: GestureDetector(
                      onTap: () => onTap(c),
                      child: Icon(
                        Icons.location_on,
                        color: colorOf(c),
                        size: 36,
                      ),
                    ),
                  ),
              ],
            ),
            const SimpleAttributionWidget(
              source: Text('© OpenStreetMap contributors'),
            ),
          ],
        ),
      ),
    );
  }
}

/// คำอธิบายสีหมุด: แดง = กำลังระบาด, เหลือง = เฝ้าระวัง
class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        _Dot(color: AppColors.error, label: 'กำลังระบาด'),
        SizedBox(width: 16),
        _Dot(color: AppColors.adminAmber, label: 'เฝ้าระวัง'),
      ],
    );
  }
}

/// จุดสี + ข้อความ 1 รายการในคำอธิบาย
class _Dot extends StatelessWidget {
  final Color color;
  final String label;
  const _Dot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

/// การ์ดเตือนของ cluster หนึ่งรายการ (ชื่อโรค · จังหวัด · จำนวนจุด) แตะเพื่อเปิดรายละเอียด
class _OutbreakAlertCard extends StatelessWidget {
  final OutbreakCluster cluster;
  final VoidCallback onTap;
  const _OutbreakAlertCard({required this.cluster, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.redFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.redBorder),
      ),
      child: ListTile(
        leading: const Icon(Icons.warning_amber, color: AppColors.redInk),
        title: Text(
          '${cluster.conditionNameTh} · ${cluster.provinceTh ?? 'พื้นที่เฝ้าระวัง'}',
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            color: AppColors.redInk,
          ),
        ),
        subtitle: Text(
          '${cluster.reportCount} ราย ใน 5 กม. · เกินเกณฑ์การระบาด',
          style: const TextStyle(color: AppColors.redInk),
        ),
        trailing: const Icon(Icons.chevron_right, color: AppColors.redInk),
        onTap: onTap,
      ),
    );
  }
}
