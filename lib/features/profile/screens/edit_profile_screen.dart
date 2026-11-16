// ============================================================
// edit_profile_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าฟอร์มแก้ไขโปรไฟล์เกษตรกร (ชื่อ จังหวัด ขนาดแปลงนา ภาษา)
//   อ่านค่าเดิมจาก profileControllerProvider และบันทึกกลับผ่าน controller
//   ข้อมูลที่บันทึกถูกเก็บในเครื่องและใช้ปรับคำแนะนำของพัสดี
//   เปิดมาจาก profile_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../core/services/auth_service.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/farmer_profile.dart';
import '../providers/profile_providers.dart';

/// Profile edit form.
///
/// Source of truth for Pasadee's personalization context — values entered
/// here flow into the chat system prompt so Pasadee's answers reflect the
/// farmer's location, plot size, and preferred language. Opened from
/// [ProfileScreen] via the edit affordance and popped on save.
///
///
/// (ไทย) เป็น StatefulWidget เพราะต้องมี TextEditingController และค่าที่เลือกในฟอร์ม
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

/// state ของหน้าแก้ไขโปรไฟล์ เก็บ controller ของช่องกรอกและภาษาที่เลือก
class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  /// key ใช้ตรวจสอบ (validate) ฟอร์มก่อนบันทึก
  final _formKey = GlobalKey<FormState>();

  /// controller ของช่อง ชื่อ / จังหวัด / ขนาดแปลง
  late TextEditingController _nameCtrl;
  late TextEditingController _provinceCtrl;
  late TextEditingController _sizeCtrl;

  /// ภาษาที่เลือก: th หรือ en
  String _language = 'th';

  /// พิกัดใหม่จาก GPS (ถ้ากดปุ่ม) และสถานะกำลังอ่านตำแหน่ง
  double? _lat;
  double? _lon;
  bool _locating = false;

  /// อ่านตำแหน่งปัจจุบันด้วย LocationService
  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    final r = await LocationService().getCurrent();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (r.isOk) {
        _lat = r.lat;
        _lon = r.lon;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(r.isOk ? 'ได้ตำแหน่งปัจจุบันแล้ว' : r.error!)),
    );
  }

  @override
  // (ไทย) เติมค่าเดิมจากโปรไฟล์ลงในช่องกรอก
  void initState() {
    super.initState();
    final profile = ref.read(profileControllerProvider);
    _nameCtrl = TextEditingController(text: profile?.name ?? '');
    _provinceCtrl = TextEditingController(text: profile?.provinceTh ?? '');
    _sizeCtrl =
        TextEditingController(text: profile?.farmSizeRai?.toString() ?? '');
    _language = profile?.language ?? 'th';
  }

  @override
  // (ไทย) คืนทรัพยากรของ controller เมื่อปิดหน้า
  void dispose() {
    _nameCtrl.dispose();
    _provinceCtrl.dispose();
    _sizeCtrl.dispose();
    super.dispose();
  }

  /// ตรวจฟอร์มแล้วบันทึกโปรไฟล์ แจ้งผลด้วย SnackBar และปิดหน้า
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    // แปลงขนาดแปลงเป็นตัวเลข (ถ้ากรอกไม่ถูกต้องจะเป็น null = ไม่เปลี่ยน)
    final size = double.tryParse(_sizeCtrl.text.trim());
    final province = _provinceCtrl.text.trim();
    // Province picked manually (no GPS): drop any stale coordinates.
    final provinceChanged = _lat == null &&
        province.isNotEmpty &&
        province != (ref.read(profileControllerProvider)?.provinceTh ?? '');
    await ref.read(profileControllerProvider.notifier).update(
          name: _nameCtrl.text.trim(),
          provinceTh: province.isEmpty ? null : province,
          farmSizeRai: size,
          language: _language,
          latitude: _lat,
          longitude: _lon,
          clearLocation: provinceChanged,
        );
    // Sync geohash/province to Firestore; failure must not block saving.
    try {
      final auth = ref.read(authServiceProvider);
      if (_lat != null && _lon != null) {
        await auth
            .syncProfileLocation(
              lat: _lat!,
              lon: _lon!,
              provinceTh: province.isEmpty ? null : province,
            )
            .timeout(const Duration(seconds: 8));
      } else if (provinceChanged) {
        await auth.syncProvince(province).timeout(const Duration(seconds: 8));
      }
    } catch (e, st) {
      // Offline: the queued Firestore write completes later.
      Logger().w('Profile location sync failed', error: e, stackTrace: st);
    }
    // กัน context ใช้หลัง widget ถูกถอดออกจากหน้าจอไปแล้ว
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('บันทึกข้อมูลเรียบร้อยครับ')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // watch โปรไฟล์เพื่อให้หัวข้อและปุ่มล้างข้อมูลอัปเดตตามสถานะ
    final profile = ref.watch(profileControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('แก้ไขข้อมูลชาวนา'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        actions: [
          // ปุ่มล้างข้อมูล จะแสดงเมื่อมีโปรไฟล์อยู่แล้ว
          if (profile != null)
            IconButton(
              tooltip: 'ล้างข้อมูล',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await ref.read(profileControllerProvider.notifier).clear();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('ล้างข้อมูลแล้ว')),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _Header(profile: profile),
              const SizedBox(height: 12),
              TextFormField(
                // ช่องชื่อ (จำเป็นต้องกรอก)
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'ชื่อที่เรียกคุณ *',
                  hintText: 'เช่น ลุงสมชาย หรือ น้องนก',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'กรุณาระบุชื่อ' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                // ช่องจังหวัด (ไม่บังคับ)
                controller: _provinceCtrl,
                decoration: const InputDecoration(
                  labelText: 'จังหวัด',
                  hintText: 'เช่น สุโขทัย นครสวรรค์',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_lat == null ? Icons.my_location : Icons.check),
                label: Text(
                  _lat == null ? 'ใช้ตำแหน่งปัจจุบัน' : 'ได้ตำแหน่งแล้ว',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                // ช่องขนาดแปลงนา หน่วยไร่ (ไม่บังคับ)
                controller: _sizeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'ขนาดแปลงนา (ไร่)',
                  hintText: 'เช่น 15',
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                // ตัวเลือกภาษาที่ใช้คุยกับพัสดี
                'ภาษาที่ใช้คุย',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
              RadioListTile<String>(
                value: 'th',
                // ignore: deprecated_member_use
                groupValue: _language,
                title: const Text('ไทย'),
                // ignore: deprecated_member_use
                onChanged: (v) => setState(() => _language = v ?? 'th'),
              ),
              RadioListTile<String>(
                value: 'en',
                // ignore: deprecated_member_use
                groupValue: _language,
                title: const Text('English'),
                // ignore: deprecated_member_use
                onChanged: (v) => setState(() => _language = v ?? 'th'),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('บันทึก'),
              ),
              const SizedBox(height: 12),
              const Text(
                'พิกัดที่แน่นอนเก็บในเครื่องของคุณเท่านั้น ระบบส่งขึ้นเซิร์ฟเวอร์เฉพาะพื้นที่โดยประมาณ (~5 กม.) เพื่อแจ้งเตือนการระบาด',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// กล่องหัวข้อด้านบนฟอร์ม เปลี่ยนข้อความตามว่ากำลังแก้ไขหรือสร้างโปรไฟล์ใหม่
class _Header extends StatelessWidget {
  final FarmerProfile? profile;
  const _Header({this.profile});

  @override
  Widget build(BuildContext context) {
    // มีโปรไฟล์อยู่แล้ว = โหมดแก้ไข, ไม่มี = โหมดสร้างใหม่
    final isEdit = profile != null;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(Icons.agriculture, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEdit ? 'แก้ไขข้อมูลชาวนา' : 'สร้างโปรไฟล์',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: AppColors.greenInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isEdit
                      ? 'แก้ข้อมูลเพื่อให้พัสดีแนะนำได้ตรงกว่าเดิม'
                      : 'พัสดีจะรู้จักคุณมากขึ้น คำแนะนำจะเจาะจงกว่าเดิม',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
