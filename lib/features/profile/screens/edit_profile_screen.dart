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
import '../providers/profile_providers.dart';
import '../widgets/profile_widgets.dart';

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

  /// กำลังบันทึกอยู่หรือไม่ (ปิดปุ่มบันทึกระหว่างรอ)
  bool _saving = false;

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
    // อัปเดตตัวอักษรอวาตาร์ตามชื่อที่พิมพ์
    _nameCtrl.addListener(() => setState(() {}));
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
    setState(() => _saving = true);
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
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('บันทึกข้อมูลเรียบร้อยครับ')),
    );
    Navigator.of(context).pop();
  }

  /// ยืนยันก่อนล้างข้อมูลโปรไฟล์ แล้วล้างจริงเมื่อกดยืนยัน
  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ล้างข้อมูลโปรไฟล์?'),
        content: const Text(
          'ชื่อ จังหวัด ขนาดแปลง และตำแหน่งที่บันทึกในเครื่องจะถูกลบ',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('ล้างข้อมูล'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(profileControllerProvider.notifier).clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ล้างข้อมูลแล้ว')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // watch โปรไฟล์เพื่อให้หัวข้อและปุ่มล้างข้อมูลอัปเดตตามสถานะ
    final profile = ref.watch(profileControllerProvider);
    final name = _nameCtrl.text.trim();

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('บันทึก'),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          ProfileHeroHeader(
            title: profile == null ? 'สร้างโปรไฟล์' : 'แก้ไขโปรไฟล์',
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: name.isEmpty
                      ? const Icon(Icons.person, color: Colors.white, size: 32)
                      : Text(
                          String.fromCharCode(name.runes.first),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                const SizedBox(height: 10),
                Text(
                  'ข้อมูลนี้ช่วยให้น้องข้าวหอมแนะนำได้ตรงกับแปลงของคุณ',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                children: [
                  const ProfileSectionTitle('ข้อมูลส่วนตัว'),
                  ProfileCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _FieldLabel('ชื่อที่เรียกคุณ *'),
                            TextFormField(
                              // ช่องชื่อ (จำเป็นต้องกรอก)
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                hintText: 'เช่น ลุงสมชาย หรือ น้องนก',
                                prefixIcon: Icon(
                                  Icons.badge_outlined,
                                  color: AppColors.greenInk,
                                ),
                              ),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'กรุณาระบุชื่อ'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            const _FieldLabel('จังหวัด'),
                            TextFormField(
                              // ช่องจังหวัด (ไม่บังคับ)
                              controller: _provinceCtrl,
                              decoration: const InputDecoration(
                                hintText: 'เช่น สุโขทัย นครสวรรค์',
                                prefixIcon: Icon(
                                  Icons.location_city_outlined,
                                  color: AppColors.greenInk,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed:
                                    _locating ? null : _useCurrentLocation,
                                style: _lat == null
                                    ? null
                                    : OutlinedButton.styleFrom(
                                        backgroundColor: AppColors.greenFill,
                                        foregroundColor: AppColors.greenInk,
                                      ),
                                icon: _locating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(
                                        _lat == null
                                            ? Icons.my_location
                                            : Icons.check,
                                      ),
                                label: Text(
                                  _lat == null
                                      ? 'ใช้ตำแหน่งปัจจุบัน'
                                      : 'ได้ตำแหน่งแล้ว · จะใช้แจ้งเตือนการระบาด',
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const _FieldLabel('ขนาดแปลงนา'),
                            TextFormField(
                              // ช่องขนาดแปลงนา หน่วยไร่ (ไม่บังคับ)
                              controller: _sizeCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                hintText: 'เช่น 15',
                                suffixText: 'ไร่',
                                prefixIcon: Icon(
                                  Icons.grass_outlined,
                                  color: AppColors.greenInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const ProfileSectionTitle('น้องข้าวหอม (พัสดี)'),
                  ProfileCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _FieldLabel('ภาษาที่ใช้คุย'),
                            Row(
                              children: [
                                Expanded(
                                  child: _LanguageOption(
                                    title: 'ไทย',
                                    subtitle: 'ภาษาไทย',
                                    selected: _language == 'th',
                                    onTap: () =>
                                        setState(() => _language = 'th'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _LanguageOption(
                                    title: 'English',
                                    subtitle: 'English',
                                    selected: _language == 'en',
                                    onTap: () =>
                                        setState(() => _language = 'en'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.blueFill,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: AppColors.blueInk,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'พิกัดที่แน่นอนเก็บในเครื่องของคุณเท่านั้น ระบบส่งขึ้นเซิร์ฟเวอร์เฉพาะพื้นที่โดยประมาณ (~5 กม.) เพื่อแจ้งเตือนการระบาด',
                            style: TextStyle(
                              color: AppColors.blueInk,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (profile != null) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: _confirmClear,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('ล้างข้อมูลโปรไฟล์'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small label shown above a form field.
///
/// (ไทย) ป้ายกำกับเล็กเหนือช่องกรอก
class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// One option of the two-way language chooser.
///
/// (ไทย) ตัวเลือกภาษาแบบแท็บคู่ ไฮไลต์เมื่อถูกเลือก
class _LanguageOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageOption({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.greenInk : AppColors.textSecondary;
    return Material(
      color: selected ? AppColors.greenFill : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? const BorderSide(color: AppColors.primary, width: 1.5)
            : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(subtitle, style: TextStyle(color: fg, fontSize: 12)),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle,
                  size: 20,
                  color: AppColors.greenInk,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
