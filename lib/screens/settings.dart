import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notifications.dart';
import '../state.dart';
import '../store.dart';
import '../theme.dart';
import '../updater.dart';
import '../widgets/adhan_screen_sheet.dart';
import '../widgets/adhan_voice_sheet.dart';
import '../widgets/glass.dart';
import '../widgets/prayer_area_sheet.dart';
import '../widgets/settings_row.dart';
import 'diagnostics.dart';
import 'permissions.dart';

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
          '• الإنترنت بيُستخدم في تلات حاجات بس: بلاطات الخريطة عند فتح الخريطة الأونلاين (ويمكن تعطيلها)، تنزيل/تشغيل تلاوة الآية من everyayah.com عند طلب الاستماع، وفحص وتنزيل تحديث التطبيق من GitHub عند توفر الإنترنت.\n'
          '• التحديث بيتحمّل من GitHub الرسمي، وبيتفحص توقيعه وبصمته قبل ما يطلب موافقتك على التثبيت.',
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
                        'التحميل فشل أو البيانات تالفة، فالحفظ مؤقتًا في مكان منفصل ومش بيكتب فوق الأصل. انسخ النص التالف، أو اعتمد البيانات الحالية.',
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
                GlassSettingRow(
                  title: 'الأذونات',
                  subtitle: 'الإشعارات والمنبّهات الدقيقة والخلفية والموقع',
                  icon: Icons.verified_user_outlined,
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PermissionsScreen(),
                    ),
                  ),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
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
                const _VibrateAfterAdhanBlock(),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'صوت الأذان',
                  subtitle: 'أصوات مصرية وعربية — اسمع واختار',
                  icon: Icons.graphic_eq_rounded,
                  onTap: () => showAdhanVoiceSheet(context),
                ),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
                GlassSettingRow(
                  title: 'شاشة الأذان',
                  subtitle: '٣ أشكال تختار منها + تفعيل ظهورها وقت الأذان',
                  icon: Icons.fullscreen_rounded,
                  onTap: () => showAdhanScreenSheet(context),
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
                GlassSwitchRow(
                  title: 'الخريطة الأونلاين',
                  subtitle: 'مطفية افتراضياً — فعّلها لعرض بلاطات الخريطة (Esri/OSM) أونلاين',
                  icon: Icons.map_outlined,
                  value: state.onlineMap,
                  onChanged: state.toggleOnlineMap,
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
                const _UpdateRow(),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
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
                  'نورك اليومي · بدون إعلانات',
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
    final shareOpened = await Store.shareText(
      raw,
      subject: 'نص البيانات المحفوظة — مِشكاة',
    );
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
          'هيتنهي وضع الحماية، والبيانات اللي شايفها دلوقتي هتبقى هي الأساس وتتحفظ فوق الأصل. النص التالف المحفوظ هيتشال.',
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
}

/// صف «تحديث التطبيق»: الفحص والتنزيل تلقائيان في الخلفية (Kotlin)،
/// والضغط هنا يفحص فورًا أو يفتح مثبّت النظام لو النسخة جاهزة.
/// التنزيل على Wi‑Fi افتراضيًا؛ بيانات الهاتف تحتاج موافقة صريحة بعد عرض الحجم.
class _UpdateRow extends StatefulWidget {
  const _UpdateRow();

  @override
  State<_UpdateRow> createState() => _UpdateRowState();
}

class _UpdateRowState extends State<_UpdateRow> with WidgetsBindingObserver {
  UpdateInfo? _info;
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // الرجوع من مثبّت النظام أو من شاشة الإعدادات لازم يحدّث الصف فورًا.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _syncPoll(UpdateInfo? info) {
    if (info?.isDownloading == true) {
      _poll ??= Timer.periodic(
        const Duration(seconds: 4),
        (_) => _refresh(),
      );
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _refresh() async {
    final info = await AppUpdater.status();
    if (!mounted) return;
    setState(() => _info = info);
    _syncPoll(info);
  }

  Future<void> _confirmMeteredDownload(UpdateInfo info) async {
    final size = _formatUpdateSize(info.sizeBytes);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.night,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('تنزيل على بيانات الهاتف؟', style: AppText.title),
        content: Text(
          'حجم التحديث $size. تنزيله دلوقتي على بيانات الهاتف هيستهلك من باقة الإنترنت. '
          'لو مش مستعجل، خليه على Wi‑Fi وهينزّل لوحده.',
          style: AppText.bodySoft.copyWith(height: 1.6),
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
              'تنزيل ($size)',
              style: AppText.label.copyWith(color: AppColors.gold),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final started = await AppUpdater.downloadOnMetered();
    if (!mounted) return;
    setState(() => _busy = false);
    await _refresh();
    if (!mounted) return;
    showGlassToast(
      context,
      started
          ? 'جارٍ التنزيل على بيانات الهاتف — هنبلغك لما يجهز.'
          : 'تعذّر بدء التنزيل. جرّب تاني أو استنى Wi‑Fi.',
      icon: Icons.system_update_alt_rounded,
    );
  }

  Future<void> _onTap() async {
    if (_busy) return;
    final info = _info;
    if (info?.hasDownload == true) {
      setState(() => _busy = true);
      final opened = await AppUpdater.installNow();
      if (!mounted) return;
      setState(() => _busy = false);
      await _refresh();
      if (!mounted) return;
      showGlassToast(
        context,
        opened
            ? 'أكّد التثبيت من شاشة النظام.'
            : 'تعذّر فتح شاشة التثبيت — الملف اترفض أو محتاج إذن «التطبيقات غير المعروفة».',
        icon: Icons.system_update_alt_rounded,
      );
      return;
    }
    if (info?.needsMeteredConsent == true) {
      await _confirmMeteredDownload(info!);
      return;
    }
    if (info?.isDownloading == true) {
      await _refresh();
      if (!mounted) return;
      showGlassToast(
        context,
        'التحديث بينزل في الخلفية — هنبلغك لما يجهز.',
        icon: Icons.system_update_alt_rounded,
      );
      return;
    }
    setState(() => _busy = true);
    final newer = await AppUpdater.checkNow();
    if (!mounted) return;
    setState(() => _busy = false);
    await _refresh();
    if (!mounted) return;
    final after = _info;
    if (newer && after?.needsMeteredConsent == true) {
      await _confirmMeteredDownload(after!);
      return;
    }
    showGlassToast(
      context,
      newer
          ? (after?.hasDownload == true
                ? 'التحديث جاهز — اضغط للتثبيت.'
                : 'فيه إصدار أحدث — جارٍ تنزيله، وهنبلغك لما يجهز.')
          : 'مفيش تحديث جديد الآن، أو تعذّر الفحص.',
      icon: Icons.system_update_alt_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final ready = info?.hasDownload == true;
    final needsMobile = info?.needsMeteredConsent == true;
    final downloading = info?.isDownloading == true;
    final size = _formatUpdateSize(info?.sizeBytes ?? 0);
    final subtitle = _busy
        ? 'جارٍ التنفيذ...'
        : ready
        ? 'جاهز للتثبيت — اضغط لفتح شاشة التثبيت'
        : needsMobile
        ? 'حجمه $size — ينتظر Wi‑Fi أو موافقتك على بيانات الهاتف'
        : downloading
        ? 'جارٍ تنزيل التحديث…'
        : info == null
        ? 'فحص وتنزيل تلقائي من GitHub — التثبيت بموافقتك'
        : info.error != null
        ? 'آخر محاولة تعذّرت — اضغط لإعادة الفحص'
        : 'النسخة ${info.versionName} · فحص تلقائي عند توفر الإنترنت';
    return GlassSettingRow(
      title: ready ? 'تثبيت التحديث' : 'تحديث التطبيق',
      subtitle: subtitle,
      icon: Icons.system_update_alt_rounded,
      trailing: const Icon(
        Icons.chevron_left_rounded,
        size: 20,
        color: AppColors.goldLight,
      ),
      onTap: _onTap,
    );
  }
}

/// وصف مختصر لحجم ملف التحديث (من غير أرقام طويلة).
String _formatUpdateSize(int bytes) {
  if (bytes <= 0) return 'غير معروف';
  const mb = 1024 * 1024;
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} ميجابايت';
  final kb = (bytes / 1024).ceil();
  return '$kb كيلوبايت';
}

/// وصف مدة التنبيه قبل الأذان بالعربي (٠ = متوقف).
String _preAlertLabel(int minutes) =>
    minutes <= 0 ? 'متوقف' : arabicMinutes(minutes);

/// وصف مدة اهتزاز الأذان بالعربي.
String _vibrationLabel(int minutes) => arabicMinutes(minutes);

/// «اهتزاز بعد الأذان»: المفتاح + مدة التحويل + تنبيه إذن «الوصول إلى عدم
/// الإزعاج». بيتابع حالة الإذن لما المستخدم يرجع من إعدادات النظام.
class _VibrateAfterAdhanBlock extends StatefulWidget {
  const _VibrateAfterAdhanBlock();

  @override
  State<_VibrateAfterAdhanBlock> createState() =>
      _VibrateAfterAdhanBlockState();
}

class _VibrateAfterAdhanBlockState extends State<_VibrateAfterAdhanBlock>
    with WidgetsBindingObserver {
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAllowed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAllowed();
  }

  Future<void> _refreshAllowed() async {
    final s = await NotificationService.ringerState();
    if (!mounted) return;
    final allowed = s['allowed'];
    if (allowed is bool && allowed != _allowed) {
      setState(() => _allowed = allowed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        GlassSwitchRow(
          title: 'اهتزاز بعد الأذان',
          subtitle: state.vibrateAfterAdhan
              ? 'يحوّل الموبايل لاهتزاز ${arabicMinutes(state.vibrateAfterAdhanMinutes)} بعد الأذان ويرجع عادي'
              : 'يحوّل وضع الموبايل لاهتزاز بعد ما الأذان يخلص',
          icon: Icons.phone_iphone_rounded,
          value: state.vibrateAfterAdhan,
          onChanged: (v) {
            state.toggleVibrateAfterAdhan(v);
            if (v && !_allowed) {
              showGlassToast(
                context,
                'فعّل إذن «الوصول إلى عدم الإزعاج» من تحت عشان الميزة تشتغل.',
                icon: Icons.info_outline_rounded,
              );
            }
          },
        ),
        if (state.vibrateAfterAdhan) ...[
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.05)),
          GlassSliderRow(
            title: 'مدة الاهتزاز بعد الأذان',
            icon: Icons.timer_outlined,
            value: state.vibrateAfterAdhanMinutes,
            min: AppState.vibrateAfterAdhanMinutesMin,
            max: AppState.vibrateAfterAdhanMinutesMax,
            label: arabicMinutes,
            onChanged: state.setVibrateAfterAdhanMinutes,
          ),
          if (!_allowed)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'محتاج إذن «الوصول إلى عدم الإزعاج» عشان التطبيق يقدر يغيّر وضع الرنين.',
                      style: AppText.label.copyWith(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await NotificationService.openNotificationPolicySettings();
                    },
                    child: Text(
                      'السماح',
                      style: AppText.label.copyWith(
                        fontSize: 11,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
