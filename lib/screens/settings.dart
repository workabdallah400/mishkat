import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/prayer_area_sheet.dart';
import '../widgets/settings_row.dart';
import 'diagnostics.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _toggleAyah(
    BuildContext context,
    AppState state,
    bool value,
  ) async {
    state.toggleAyahOnUnlock(value);
    if (!value) return;
    final overlay = await NotificationService.canDrawOverlays();
    if (!context.mounted || overlay) return;
    showGlassToast(
      context,
      'فعّل «الظهور فوق التطبيقات» عشان الآية تظهر كاملة مع كل فتحة.',
      icon: Icons.layers_outlined,
    );
  }

  Future<void> _backgroundPermission(BuildContext context) async {
    final ignored = await NotificationService.isIgnoringBattery();
    if (!context.mounted) return;
    if (ignored) {
      showGlassToast(
        context,
        'الخدمة مستثناة من توفير البطارية بالفعل ✅',
        icon: Icons.battery_full_rounded,
      );
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.night,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('تشغيل دائم في الخلفية', style: AppText.title),
        content: Text(
          'عشان آية الفتح وتذكير الصلاة على النبي يوصلك حتى لو قفلت التطبيق أو شلته من قائمة التطبيقات، '
          'مِشكاة محتاجة تفضل شغّالة في الخلفية.\n\n'
          'هتفتحلك نافذة النظام — اختار «السماح» أو «بلا قيود». الاستثناء ده مش بيستهلك بطارية زيادة.',
          style: AppText.bodySoft.copyWith(height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'بعدين',
              style: AppText.label.copyWith(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'افتح الإعدادات',
              style: AppText.label.copyWith(color: AppColors.gold),
            ),
          ),
        ],
      ),
    );
    if (go == true) await NotificationService.requestIgnoreBattery();
  }

  Future<void> _showPrivacy(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.night,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('خصوصيتك', style: AppText.title),
        content: Text(
          '• الختمة والعدّادات والإعدادات محفوظة على جهازك وحده.\n'
          '• موقعك يُستخدم لحظة عرض أقرب جامع، ولا يُخزَّن ولا يُرسَل.\n'
          '• الإنترنت لعرض الخريطة فقط عند فتح الخريطة الأونلاين، ويمكن تعطيلها.\n'
          '• لا إعلانات، لا تحليلات، لا حساب، لا سيرفر.',
          style: AppText.bodySoft.copyWith(height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'فهمت',
              style: AppText.label.copyWith(color: AppColors.gold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('المزيد', style: AppText.display.copyWith(fontSize: 28)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'كل حاجة على مزاجك — وكلها على جهازك.',
            style: AppText.bodySoft.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 22),
          SectionTitle(title: 'التجربة'),
          GlassPanel(
            radius: 24,
            blur: 22,
            opacity: 0.06,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.format_size_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'حجم الخط',
                      style: AppText.body.copyWith(fontSize: 14.5),
                    ),
                    const Spacer(),
                    Text(
                      '${arabicDigits('${(state.textScale * 100).round()}')}٪',
                      style: AppText.label.copyWith(
                        fontSize: 11,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: state.textScale,
                  min: 0.9,
                  max: 1.3,
                  divisions: 4,
                  onChanged: state.setTextScale,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'حركة الخلفية',
                  subtitle: 'النور اللي بيتحرك ورا الزجاج',
                  icon: Icons.blur_on_rounded,
                  value: state.glassMotion,
                  onChanged: state.toggleGlassMotion,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'خلفية دافئة للقراءة',
                  subtitle: 'درجة دافئة مريحة للعين بدل السواد العميق',
                  icon: Icons.wb_twilight_rounded,
                  value: state.paperMode,
                  onChanged: state.togglePaperMode,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'قارئ التلاوة',
                  subtitle: quranReciters
                      .firstWhere(
                        (r) => r.id == state.reciter,
                        orElse: () => quranReciters.first,
                      )
                      .name,
                  icon: Icons.record_voice_over_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => _pickReciter(context, state),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SectionTitle(title: 'الإشعارات'),
          GlassPanel(
            radius: 24,
            blur: 20,
            opacity: 0.055,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                GlassSwitchRow(
                  title: 'الأذان',
                  subtitle: 'أذان كامل عند وقت كل صلاة — يسمّع حتى في الصامت',
                  icon: Icons.volume_up_rounded,
                  value: state.azanEnabled,
                  onChanged: state.toggleAzan,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'تنبيه قبل الصلاة',
                  subtitle: 'إشعار هادئ قبل وقت كل صلاة بـ ١٠ دقائق',
                  icon: Icons.notifications_active_outlined,
                  value: state.preAlert,
                  onChanged: state.togglePreAlert,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'تذكير سورة الكهف',
                  subtitle: 'كل يوم جمعة الساعة ١٠ صباحًا',
                  icon: Icons.auto_awesome_outlined,
                  value: state.fridayKahf,
                  onChanged: state.toggleFridayKahf,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'تذكير أذكار الصباح والمساء',
                  subtitle: 'تنبيه يومي ٧ صباحًا و٥ مساءً',
                  icon: Icons.wb_sunny_outlined,
                  value: state.adhkarReminder,
                  onChanged: state.toggleAdhkarReminder,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'مواقيت الصلاة',
                  subtitle:
                      '${state.prayerArea.name} · الهيئة المصرية العامة للمساحة',
                  icon: Icons.location_city_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => showPrayerAreaSheet(context, state),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'دقة الأذان',
                  subtitle: 'اسمح بالمنبّهات الدقيقة من إعدادات النظام',
                  icon: Icons.alarm_on_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => _exactAlarmHelp(context),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'الصلاة على النبي ﷺ',
                  subtitle:
                      'كل ${arabicDigits('${state.salawatInterval}')} دقيقة',
                  icon: Icons.favorite_rounded,
                  value: state.salawatInterval > 0,
                  onChanged: (v) {
                    state.setInterval(v ? 5 : 0);
                    showGlassToast(
                      context,
                      v
                          ? 'التنبيه اتفعّل — كل ٥ دقايق، ومعاه صوت.'
                          : 'التنبيه اتوقف.',
                    );
                  },
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'صوّت حتى في الوضع الصامت',
                  subtitle:
                      'التذكير يسمّع حتى لو الموبايل صامت أو على الاهتزاز',
                  icon: Icons.phonelink_ring_rounded,
                  value: state.salawatLoud,
                  onChanged: state.toggleSalawatLoud,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'أوقات الهدوء',
                  subtitle:
                      '${_fmtHour(state.quietStartHour)} – ${_fmtHour(state.quietEndHour)}: الصوت يتوقف — الإشعار يفضل يوصل',
                  icon: Icons.bedtime_outlined,
                  value: state.quietHours,
                  onChanged: state.toggleQuietHours,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'تشخيص التنبيه',
                  subtitle: 'اعرف سبب أي مشكلة في الصوت أو الجدولة',
                  icon: Icons.monitor_heart_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DiagnosticsScreen(),
                    ),
                  ),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'آية عند فتح الجهاز',
                  subtitle: 'آية فوق شاشة القفل — وكل مرة جديدة',
                  icon: Icons.auto_stories_outlined,
                  value: state.ayahOnUnlock,
                  onChanged: (v) => _toggleAyah(context, state, v),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'شاشة الآية كاملة',
                  subtitle: 'اسمح بعرضها فوق شاشة القفل من إعدادات النظام',
                  icon: Icons.fullscreen_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => NotificationService.openFullScreenSettings(),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'الظهور فوق التطبيقات',
                  subtitle: 'مطلوب لعرض شاشة الآية فور فتح الجهاز',
                  icon: Icons.layers_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => NotificationService.openOverlaySettings(),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'تشغيل دائم في الخلفية',
                  subtitle: 'اسمح للنظام إنه ما يوقفش الخدمة — عشان الآية والتذكير يوصلوا دائمًا',
                  icon: Icons.battery_saver_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => _backgroundPermission(context),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'التشغيل التلقائي',
                  subtitle:
                      'شاومي/أوبو: اسمح بالبدء التلقائي من إعدادات الشركة',
                  icon: Icons.restart_alt_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => NotificationService.openAutostartSettings(),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'جرّب آية الفتح',
                  subtitle: 'تعرض الآية الحالية فورًا',
                  icon: Icons.visibility_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => NotificationService.showAyahNow(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SectionTitle(title: 'الخصوصية'),
          GlassPanel(
            radius: 24,
            blur: 20,
            opacity: 0.055,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                const GlassSettingRow(
                  title: 'بدون حساب',
                  subtitle: 'مفيش تسجيل ولا بريد ولا رقم',
                  icon: Icons.person_off_outlined,
                  trailing: Icon(
                    Icons.check_rounded,
                    size: 17,
                    color: AppColors.emerald,
                  ),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                const GlassSettingRow(
                  title: 'بدون تتبّع',
                  subtitle: 'صفر تحليلات وصفر إعلانات',
                  icon: Icons.visibility_off_outlined,
                  trailing: Icon(
                    Icons.check_rounded,
                    size: 17,
                    color: AppColors.emerald,
                  ),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'الخريطة الأونلاين',
                  subtitle: 'الاتصال الوحيد: عرض الخريطة (Esri/OpenStreetMap) — اقفلها لأوفلاين كامل',
                  icon: Icons.map_outlined,
                  value: state.onlineMap,
                  onChanged: state.toggleOnlineMap,
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'تصدير نسخة احتياطية',
                  subtitle: 'احفظ تقدم الختمة والعدّادات كملف نصي على جهازك',
                  icon: Icons.upload_file_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => _exportBackup(context, state),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'استيراد نسخة احتياطية',
                  subtitle: 'استرجع تقدمك من نسخة محفوظة سابقًا',
                  icon: Icons.download_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => _importBackup(context, state),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'حذف كل البيانات',
                  subtitle: 'يمسح تقدمك وعدّاداتك من الجهاز',
                  icon: Icons.delete_outline_rounded,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.danger,
                  ),
                  onTap: () => _confirmReset(context, state),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SectionTitle(title: 'عن مِشكاة'),
          GlassPanel(
            radius: 24,
            blur: 20,
            opacity: 0.055,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                GlassSettingRow(
                  title: 'سياسة الخصوصية',
                  subtitle: 'مكتوبة بلغة واضحة',
                  icon: Icons.shield_outlined,
                  onTap: () => _showPrivacy(context),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'ادعم المشروع',
                  subtitle: 'التطبيق مجاني — الدعاء يكفي',
                  icon: Icons.volunteer_activism_outlined,
                  trailing: const Icon(
                    Icons.favorite_rounded,
                    size: 17,
                    color: AppColors.gold,
                  ),
                  onTap: () => showGlassToast(
                    context,
                    'جزاك الله خيرًا — التطبيق صدقة جارية.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Center(
            child: Column(
              children: [
                Text(
                  'مِشكاة',
                  style: AppText.title.copyWith(
                    fontSize: 16,
                    color: AppColors.goldLight,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'نورك اليومي · بدون إعلانات · بدون تتبّع',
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
    );
  }

  Future<void> _exactAlarmHelp(BuildContext context) async {
    final exact = await NotificationService.canExact();
    if (!context.mounted) return;
    if (exact) {
      showGlassToast(
        context,
        'المنبّه الدقيق مسموح — الأذان في وقته بالثانية.',
        icon: Icons.alarm_on_rounded,
      );
      return;
    }
    await NotificationService.openExactSettings();
    if (!context.mounted) return;
    showGlassToast(
      context,
      'فعّل «المنبّهات والتذكيرات» لمِشكاة، وبعدها ارجع.',
      icon: Icons.alarm_on_rounded,
    );
  }

  Future<void> _confirmReset(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.night,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('حذف كل البيانات؟', style: AppText.title),
        content: Text(
          'هيتشال تقدم الختمة وعدّاد الصلاة على النبي وكل الإعدادات. مفيش رجوع.',
          style: AppText.bodySoft,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'إلغاء',
              style: AppText.label.copyWith(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'احذف',
              style: AppText.label.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      state.resetAll();
      if (context.mounted) {
        showGlassToast(
          context,
          'كل البيانات اتمسحت من جهازك.',
          icon: Icons.delete_outline_rounded,
        );
      }
    }
  }

  Future<void> _pickReciter(BuildContext context, AppState state) async {
    await showGlassSheet<void>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('اختر قارئ التلاوة', style: AppText.title),
          const SizedBox(height: 12),
          for (final r in quranReciters) ...[
            ListTile(
              dense: true,
              title: Text(r.name, style: AppText.body.copyWith(fontSize: 14)),
              trailing: state.reciter == r.id
                  ? const Icon(Icons.check_rounded, color: AppColors.gold)
                  : null,
              onTap: () {
                state.setReciter(r.id);
                Navigator.pop(context);
                showGlassToast(context, 'تم اختيار ${r.name}.');
              },
            ),
          ],
        ],
      ),
    );
  }

  String _fmtHour(int h) {
    final hour = h % 24;
    if (hour == 0) return '١٢ ص';
    if (hour < 12) return '${arabicDigits('$hour')} ص';
    if (hour == 12) return '١٢ م';
    return '${arabicDigits('${hour - 12}')} م';
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final raw = jsonEncode(state.toJson());
    await Clipboard.setData(ClipboardData(text: raw));
    try {
      await const MethodChannel('mishkat/store')
          .invokeMethod('shareBackup', {'json': raw});
    } catch (_) {}
    if (context.mounted) {
      showGlassToast(context, 'تم نسخ وحفظ بيانات النسخة الاحتياطية.');
    }
  }

  Future<void> _importBackup(BuildContext context, AppState state) async {
    var input = '';
    await showGlassSheet<void>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('استيراد نسخة احتياطية', style: AppText.title),
          const SizedBox(height: 8),
          Text(
            'الصق نص النسخة الاحتياطية هنا لاسترجاع تقدم الختمة والإعدادات.',
            style: AppText.bodySoft.copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          TextField(
            maxLines: 4,
            style: AppText.body.copyWith(fontSize: 12.5),
            decoration: InputDecoration(
              hintText: '{"ayahIndex": ...}',
              hintStyle: AppText.bodySoft.copyWith(fontSize: 12),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.06),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
            ),
            onChanged: (v) => input = v,
          ),
          const SizedBox(height: 14),
          GlassButton(
            label: 'استرجاع البيانات',
            icon: Icons.restore_rounded,
            expand: true,
            onTap: () {
              try {
                final decoded = jsonDecode(input.trim());
                if (decoded is! Map<String, dynamic>) {
                  throw const FormatException('invalid');
                }
                state.restoreFromJson(decoded);
                Navigator.pop(context);
                showGlassToast(context, 'تم استرجاع النسخة الاحتياطية بنجاح.');
              } catch (_) {
                showGlassToast(
                  context,
                  'النص غير صالح — تأكد من لصق النسخة كاملة.',
                  icon: Icons.error_outline_rounded,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
