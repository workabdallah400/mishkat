import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notifications.dart';
import '../state.dart';
import '../store.dart';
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
          '• الإنترنت بيُستخدم في حاجتين بس وبطلبك: بلاطات الخريطة عند فتح الخريطة الأونلاين (ويمكن تعطيلها)، وتنزيل/تشغيل تلاوة الآية من everyayah.com عند طلب الاستماع.\n'
          '• لا حسابات، لا تتبّع، لا تحليلات، لا إعلانات.',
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
          if (state.dataWriteProtected) ...[
            SectionTitle(title: 'حماية البيانات'),
            GlassPanel(
              radius: 24,
              blur: 20,
              opacity: 0.055,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  const GlassSettingRow(
                    title: 'بياناتك الأصلية محمية',
                    subtitle:
                        'التحميل فشل أو البيانات تالفة، فالحفظ مؤقتًا في مكان منفصل ومش بيكتب فوق الأصل. استورد نسخة احتياطية، أو انسخ النص التالف، أو اعتمد البيانات الحالية.',
                    icon: Icons.shield_outlined,
                    trailing: Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                  ),
                  if (state.corruptDataRaw != null) ...[
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                    GlassSettingRow(
                      title: 'نسخ النص التالف للاسترجاع',
                      subtitle: 'ينسخه ويفتح المشاركة عشان تحفظه بره التطبيق',
                      icon: Icons.content_copy_rounded,
                      onTap: () => _copyCorruptData(context, state),
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSettingRow(
                    title: 'اعتماد البيانات الحالية',
                    subtitle: 'ينهي الحماية ويخلي اللي شايفه دلوقتي هو الأساسي',
                    icon: Icons.check_circle_outline_rounded,
                    onTap: () => _confirmAcceptCurrent(context, state),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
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
                  value: state.textScale.clamp(0.9, 1.3),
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
                  subtitle: state.preAlertEnabled
                      ? (state.preAlertMinutes == 0
                          ? 'التنبيه متوقف على ٠ دقيقة — حرّك الشريط تحت'
                          : 'إشعار هادئ قبل الأذان بـ ${_preAlertLabel(state.preAlertMinutes)}')
                      : 'إشعار هادئ قبل وقت كل صلاة',
                  icon: Icons.notifications_active_outlined,
                  value: state.preAlertEnabled,
                  onChanged: state.togglePreAlertEnabled,
                ),
                if (state.preAlertEnabled) ...[
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSliderRow(
                    title: 'مدة التنبيه قبل الأذان',
                    icon: Icons.timer_outlined,
                    value: state.preAlertMinutes,
                    min: AppState.preAlertMinutesMin,
                    max: AppState.preAlertMinutesMax,
                    label: _preAlertLabel,
                    onChanged: state.setPreAlertMinutes,
                  ),
                ],
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSwitchRow(
                  title: 'اهتزاز مع الأذان',
                  subtitle: state.adhanVibration
                      ? 'يهتزّ مع الأذان حتى ${_vibrationLabel(state.adhanVibrationDuration)} كحد أقصى'
                      : 'اهتزاز الجهاز مع صوت الأذان',
                  icon: Icons.vibration_rounded,
                  value: state.adhanVibration,
                  onChanged: state.toggleAdhanVibration,
                ),
                if (state.adhanVibration) ...[
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSliderRow(
                    title: 'مدة الاهتزاز',
                    icon: Icons.timer_outlined,
                    value: state.adhanVibrationDuration,
                    min: AppState.adhanVibrationDurationMin,
                    max: AppState.adhanVibrationDurationMax,
                    label: _vibrationLabel,
                    onChanged: state.setAdhanVibrationDuration,
                  ),
                ],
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
                  subtitle: state.salawatInterval > 0
                      ? 'كل ${arabicMinutes(state.salawatInterval)}'
                      : 'متوقف — آخر فترة ${arabicMinutes(state.salawatLastInterval)}',
                  icon: Icons.favorite_rounded,
                  value: state.salawatInterval > 0,
                  onChanged: (v) {
                    final minutes = v ? state.salawatLastInterval : 0;
                    state.setInterval(minutes);
                    showGlassToast(
                      context,
                      v
                          ? 'التنبيه اتفعّل — كل ${arabicMinutes(minutes)}، ومعاه صوت.'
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
                      'شاومي/HyperOS: «التشغيل التلقائي» + قفل التطبيق في «الأخيرة» + بلا قيود بطارية',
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
                  subtitle: 'مطفية افتراضياً — فعّلها لعرض بلاطات الخريطة (Esri/OSM) أونلاين',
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
      await state.resetAll();
      if (context.mounted) {
        showGlassToast(
          context,
          state.dataWriteProtected
              ? 'البيانات اتصفّرت، لكن وضع الحماية لسه شغّال والحفظ في مكان منفصل.'
              : 'كل البيانات اتمسحت من جهازك.',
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
    final raw = jsonEncode(state.toBackupJson());
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: raw));
      copied = true;
    } catch (_) {
      copied = false;
    }
    // نتيجة الطبقة الأصلية بتتفحص فعليًا: true معناها قائمة المشاركة
    // اتفتحت بس — الحفظ بيتم لما المستخدم يختار وجهة، فمفيش إعلان
    // نجاح حفظ قبل اختياره.
    final shareOpened = await Store.shareBackup(raw);
    if (!context.mounted) return;
    if (shareOpened) {
      showGlassToast(
        context,
        copied
            ? 'اختر مكان حفظ النسخة من القائمة — وهي منسوخة كمان في الحافظة.'
            : 'اختر مكان حفظ النسخة الاحتياطية من القائمة.',
      );
    } else if (copied) {
      showGlassToast(
        context,
        'تعذّر فتح المشاركة، لكن النسخة منسوخة في الحافظة — الصقها في مكان آمن.',
        icon: Icons.content_copy_rounded,
      );
    } else {
      showGlassToast(
        context,
        'تعذّر تجهيز النسخة الاحتياطية — بياناتك لم تتغيّر، جرّب تاني.',
        icon: Icons.error_outline_rounded,
      );
    }
  }

  Future<void> _copyCorruptData(BuildContext context, AppState state) async {
    final raw = state.corruptDataRaw;
    if (raw == null || raw.isEmpty) return;
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: raw));
      copied = true;
    } catch (_) {
      copied = false;
    }
    final shareOpened = await Store.shareBackup(raw);
    if (!context.mounted) return;
    showGlassToast(
      context,
      shareOpened
          ? 'اختر مكان حفظ النص التالف من القائمة${copied ? ' — وهو منسوخ كمان في الحافظة' : ''}.'
          : copied
          ? 'النص التالف منسوخ في الحافظة — الصقه في مكان آمن.'
          : 'تعذّر نسخ النص التالف — جرّب تاني.',
      icon: Icons.content_copy_rounded,
    );
  }

  Future<void> _confirmAcceptCurrent(
    BuildContext context,
    AppState state,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.night,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('اعتماد البيانات الحالية؟', style: AppText.title),
        content: Text(
          'هيتنهي وضع الحماية، والبيانات اللي شايفها دلوقتي هتبقى هي الأساس وتتحفظ فوق الأصل. النص التالف المحفوظ هيتشال. لو عندك نسخة احتياطية، الاستيراد أأمن.',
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
              'اعتمد الحالية',
              style: AppText.label.copyWith(color: AppColors.gold),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await state.acceptCurrentDataAsMain();
    if (!context.mounted) return;
    showGlassToast(
      context,
      ok
          ? 'تم اعتماد البيانات الحالية وإنهاء الحماية.'
          : 'لسه وضع الحماية شغّال — بياناتك الأصلية ما اتلمستش.',
      icon: ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
    );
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
            onTap: () async {
              Map<String, dynamic>? decoded;
              try {
                final parsed = jsonDecode(input.trim());
                if (parsed is Map<String, dynamic>) decoded = parsed;
              } catch (_) {
                decoded = null;
              }
              // أي JSON مش نسخة صالحة (حتى {}) بيترفض من غير ما يلمس
              // البيانات الحالية.
              if (decoded == null ||
                  AppState.validateBackup(decoded) == null) {
                showGlassToast(
                  context,
                  'النص ده مش نسخة احتياطية صالحة من مِشكاة — بياناتك الحالية ما اتغيّرتش.',
                  icon: Icons.error_outline_rounded,
                );
                return;
              }
              final backup = decoded;
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: AppColors.night,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                  title: Text('استبدال البيانات الحالية؟', style: AppText.title),
                  content: Text(
                    'النسخة المستوردة هتحل محل تقدمك وإعداداتك الحالية بالكامل. مفيش رجوع بعد التأكيد.',
                    style: AppText.bodySoft,
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(
                        'إلغاء',
                        style: AppText.label.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(
                        'استبدل واسترجع',
                        style: AppText.label.copyWith(color: AppColors.gold),
                      ),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              final ok = await state.restoreFromJson(backup);
              if (!context.mounted) return;
              if (ok) Navigator.pop(context);
              showGlassToast(
                context,
                ok && state.dataWriteProtected
                    ? 'تم الاسترجاع، لكن وضع الحماية لسه شغّال والحفظ في مكان منفصل.'
                    : ok
                    ? 'تم استرجاع النسخة الاحتياطية بنجاح.'
                    : 'النسخة غير صالحة — بياناتك الحالية ما اتغيّرتش.',
                icon: ok
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
              );
            },
          ),
        ],
      ),
    );
  }
}

/// وصف مدة التنبيه قبل الأذان بالعربي (٠ = متوقف).
String _preAlertLabel(int minutes) =>
    minutes <= 0 ? 'متوقف' : arabicMinutes(minutes);

/// وصف مدة اهتزاز الأذان بالعربي.
String _vibrationLabel(int minutes) => arabicMinutes(minutes);
