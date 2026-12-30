import 'package:flutter/material.dart';

import '../location.dart';
import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// كل أذونات التطبيق في مكان واحد بحالتها الحالية.
/// الحالات بتتحدّث تلقائيًا عند الرجوع للتطبيق (بعد إعدادات النظام)،
/// وفيه سحب لتحت لعمل refresh يدوي.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen>
    with WidgetsBindingObserver {
  bool? _notifications;
  bool? _exact;
  bool? _overlay;
  bool? _fullScreen;
  bool? _battery;
  bool? _location;
  bool? _install;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final status = await NotificationService.status();
    final exact = await NotificationService.canExact();
    final overlay = await NotificationService.canDrawOverlays();
    final full = await NotificationService.canFullScreen();
    final battery = await NotificationService.isIgnoringBattery();
    final location = await LocationService.granted();
    final install = await NotificationService.canInstallPackages();
    if (!mounted) return;
    setState(() {
      _notifications = status['enabled'] == true;
      _exact = exact;
      _overlay = overlay;
      _fullScreen = full;
      _battery = battery;
      _location = location;
      _install = install;
      _loading = false;
    });
  }

  Future<void> _askNotifications() async {
    await NotificationService.requestPermission();
    await _load();
  }

  Future<void> _askLocation() async {
    await AppScope.of(context).locateForNearest();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final pending = [
      _notifications != true,
      _exact != true,
      _overlay != true,
      _fullScreen != true,
      _battery != true,
      _location != true,
      _install != true,
    ].where((value) => value).length;

    return GlassPage(
      title: 'الأذونات',
      child: RefreshIndicator(
        color: AppColors.gold,
        backgroundColor: AppColors.night,
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassPanel(
                radius: 24,
                blur: 22,
                opacity: 0.07,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.gold.withValues(alpha: 0.14),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.30),
                            ),
                          ),
                          child: const Icon(
                            Icons.verified_user_outlined,
                            size: 22,
                            color: AppColors.goldLight,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'أذونات التطبيق',
                                style: AppText.title.copyWith(fontSize: 18),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _loading
                                    ? 'بنتأكد من حالة الأذونات...'
                                    : pending == 0
                                    ? 'كل حاجة جاهزة ✅'
                                    : 'عشان الأذان وآية الفتح وأقرب جامع يشتغلوا صح.',
                                style: AppText.bodySoft.copyWith(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _PermissionRow(
                      label: 'الإشعارات',
                      subtitle: 'الأذان والصلاة على النبي وآية الفتح',
                      icon: Icons.notifications_active_rounded,
                      on: _notifications,
                      actionLabel: 'سماح',
                      onTap: _askNotifications,
                      secondaryLabel: 'فتح الإعدادات',
                      onSecondaryTap:
                          NotificationService.openNotificationSettings,
                    ),
                    _PermissionRow(
                      label: 'المنبّهات الدقيقة',
                      subtitle: 'الأذان في وقته بالثانية',
                      icon: Icons.alarm_on_rounded,
                      on: _exact,
                      onTap: NotificationService.openExactSettings,
                    ),
                    _PermissionRow(
                      label: 'الظهور فوق التطبيقات',
                      subtitle: 'شاشة الآية تظهر فور فتح الجهاز',
                      icon: Icons.layers_outlined,
                      on: _overlay,
                      onTap: NotificationService.openOverlaySettings,
                    ),
                    _PermissionRow(
                      label: 'شاشة كاملة فوق القفل',
                      subtitle: 'تظهر وقت الأذان وآية الفتح',
                      icon: Icons.fullscreen_rounded,
                      on: _fullScreen,
                      onTap: NotificationService.openFullScreenSettings,
                    ),
                    _PermissionRow(
                      label: 'تشغيل دائم في الخلفية',
                      subtitle:
                          'استثناء من توفير البطارية — ما يتوقفش لما تشيل التطبيق من قائمة التشغيل',
                      icon: Icons.battery_saver_outlined,
                      on: _battery,
                      onTap: NotificationService.requestIgnoreBattery,
                    ),
                    _PermissionRow(
                      label: 'التشغيل التلقائي (شاومي/HyperOS)',
                      subtitle:
                          'مش ممكن نكشف حالته من التطبيق — اضغط لفتح الإعدادات وتأكيده بنفسك',
                      icon: Icons.restart_alt_rounded,
                      on: null,
                      actionLabel: 'فتح الإعدادات',
                      onTap: NotificationService.openAutostartSettings,
                    ),
                    _PermissionRow(
                      label: 'تثبيت التحديثات',
                      subtitle: 'السماح بتثبيت نسخة التطبيق الجديدة بعد فحصها',
                      icon: Icons.system_update_alt_rounded,
                      on: _install,
                      onTap: NotificationService.openInstallSettings,
                    ),
                    _PermissionRow(
                      label: 'الموقع',
                      subtitle: 'لعرض أقرب جامع ليك — مش بيتخزّن ولا بيتشارك',
                      icon: Icons.my_location_rounded,
                      on: _location,
                      actionLabel: 'سماح',
                      onTap: _askLocation,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: AppColors.gold.withValues(alpha: 0.07),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        'على شاومي/HyperOS مهم كمان: فعّل «التشغيل التلقائي»، واختار '
                        '«توفير البطارية» ← «بلا قيود»، واقفل التطبيق في شاشة التطبيقات '
                        'الأخيرة (اسحبه لتحت واضغط القفل 🔒). لو فعّلت «توفير الطاقة '
                        'الفائق» النظام بيمنع التنبيهات كلها — اقفله أو استثني مِشكاة.',
                        style: AppText.label.copyWith(
                          fontSize: 10.5,
                          height: 1.6,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'بعد ما ترجع من إعدادات النظام الحالة بتتحدّث لوحدها — '
                      'أو اسحب لتحت لعمل تحديث.',
                      textAlign: TextAlign.center,
                      style: AppText.label.copyWith(
                        fontSize: 10,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.on,
    required this.onTap,
    this.actionLabel = 'تفعيل',
    this.secondaryLabel,
    this.onSecondaryTap,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final bool? on;
  final VoidCallback onTap;
  final String actionLabel;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final enabled = on == true;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (enabled ? AppColors.emerald : AppColors.gold).withValues(
                alpha: 0.13,
              ),
            ),
            child: Icon(
              enabled ? Icons.check_rounded : icon,
              size: 17,
              color: enabled ? AppColors.emerald : AppColors.goldLight,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.body.copyWith(fontSize: 13.5)),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (enabled)
            Text(
              'مفعّل',
              style: AppText.label.copyWith(
                fontSize: 10.5,
                color: AppColors.emerald,
              ),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _actionButton(actionLabel, onTap),
                if (secondaryLabel != null && onSecondaryTap != null)
                  _actionButton(secondaryLabel!, onSecondaryTap!),
              ],
            ),
        ],
      ),
    );
  }

  Widget _actionButton(String label, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.goldLight,
        minimumSize: const Size(44, 34),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: AppText.label.copyWith(
          fontSize: 11,
          color: AppColors.goldLight,
        ),
      ),
    );
  }
}
