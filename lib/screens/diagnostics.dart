import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../notifications.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// شاشة تشخيص التنبيه — بدون إنترنت وبدون أي تتبّع.
/// بتوريك كل حاجة بتحدد إذا كان صوت «صلي على النبي» هيوصل ولا لأ.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _failed = false;
  bool _slow = false;
  Timer? _slowTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _slowTimer?.cancel();
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
        _slow = false;
      });
    }
    // لو الرد اتأخر أكتر من ٤ ثوانٍ نطمّن المستخدم بدل ما يفتكر إن
    // الشاشة علّقت، والمهلة الكلية ١٠ ثوانٍ قبل إظهار الفشل وزر المحاولة.
    _slowTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _loading) setState(() => _slow = true);
    });
    Map<String, dynamic> data = const {};
    try {
      data = await NotificationService.diagnostics().timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      data = const {};
    }
    _slowTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
      _slow = false;
      _failed = data.isEmpty;
    });
  }

  Future<void> _testNow() async {
    await NotificationService.testSalawatNow();
    if (!mounted) return;
    showGlassToast(
      context,
      'شغّلنا الاختبار — لازم تسمع الصوت وتهزّ حتى لو الجهاز صامت.',
      icon: Icons.volume_up_rounded,
    );
  }

  Future<void> _testPrayer() async {
    await NotificationService.testPrayerNow();
    if (!mounted) return;
    showGlassToast(
      context,
      'شغّلنا الأذان — لازم تسمعه حتى لو الجهاز صامت.',
      icon: Icons.mosque_rounded,
    );
  }

  Future<void> _testScheduledAdhan() async {
    await NotificationService.testAlarm(seconds: 120);
    if (!mounted) return;
    showGlassToast(
      context,
      'أذان بعد دقيقتين — اقفل الشاشة واسحب التطبيق من قائمة التطبيقات.',
      icon: Icons.alarm_rounded,
    );
  }

  Future<void> _restartAyah() async {
    final running = await NotificationService.restartAyahService();
    if (!mounted) return;
    showGlassToast(
      context,
      running
          ? 'خدمة آية الفتح شغّالة دلوقتي — افتح الجهاز وهتلاقي الآية.'
          : 'الخدمة مقفولة — فعّلها الأول من الإعدادات.',
      icon: Icons.restart_alt_rounded,
    );
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final data = _data ?? const <String, dynamic>{};
    final notifications = data['notifications'] == true;
    final exact = data['exact'] == true;
    final healJob = data['healJob'] == true;
    final ringer = data['ringerMode']?.toString();
    final dnd = (data['dnd'] as num?)?.toInt() ?? 0;
    final powerSave = data['powerSave'] == true;
    final ignoringBattery = data['ignoringBattery'] == true;
    final quietEnabled = data['quietEnabled'] == true;
    final quietNow = data['quietNow'] == true;
    final loud = data['salawatLoud'] == true;
    final lastStatus = data['lastStatus']?.toString();
    final lastReason = data['lastReason']?.toString();
    final lastTime = (data['lastTime'] as num?)?.toInt();
    final nextSalawat = (data['nextSalawat'] as num?)?.toInt();
    final nextPrayer = (data['nextPrayer'] as num?)?.toInt();
    final ayahService = data['ayahService'] == true;
    final overlay = data['overlay'] == true;
    final adhanVoice = data['adhanVoice']?.toString();
    final channels = data['channels'];
    // آخر خطأ جدولة لو الطبقة الأصلية خزّنته في بيانات التشخيص
    // (المفاتيح الفعلية: lastScheduleErrorMessage + lastScheduleErrorTime
    // بالميللي — والبدائل القديمة محفوظة دفاعيًا).
    final scheduleError =
        (data['lastScheduleErrorMessage'] ??
                data['lastScheduleError'] ??
                data['scheduleError'] ??
                data['lastSchedulingError'])
            ?.toString();
    final scheduleErrorTime =
        ((data['lastScheduleErrorTime'] ?? data['scheduleErrorTime']) as num?)
            ?.toInt();
    final lastHealAt = (data['lastHealAt'] as num?)?.toInt();
    final lastPowerRecoveryAt = (data['lastPowerRecoveryAt'] as num?)?.toInt();
    final lastUpdateCheckAt = (data['lastUpdateCheckAt'] as num?)?.toInt();
    final lastUpdateResult = data['lastUpdateResult']?.toString();
    final updateResultLabel =
        (lastUpdateResult == null || lastUpdateResult.isEmpty)
        ? ''
        : ' · $lastUpdateResult';

    // قبل وصول البيانات ما نعرضش حالات افتراضية «مقفولة/غير مسموح» —
    // حالة تحميل أو فشل صريحة بس.
    if ((_loading && _data == null) || (!_loading && _failed)) {
      return GlassPage(
        title: 'تشخيص التنبيه',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: GlassPanel(
            radius: 24,
            blur: 22,
            opacity: 0.07,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loading) ...[
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _slow
                        ? 'الرد بيتأخر… لسه بنستنى النظام (ممكن توصل ١٠ ثوانٍ).'
                        : 'بنقرأ حالة التنبيهات من النظام…',
                    textAlign: TextAlign.center,
                    style: AppText.bodySoft.copyWith(fontSize: 13),
                  ),
                  if (_slow) ...[
                    const SizedBox(height: 16),
                    GlassButton(
                      label: 'إعادة المحاولة',
                      icon: Icons.refresh_rounded,
                      primary: false,
                      expand: true,
                      onTap: _load,
                    ),
                  ],
                ] else ...[
                  Icon(
                    Icons.error_outline_rounded,
                    size: 28,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'تعذّر قراءة حالة التنبيهات من النظام — جرّب تاني.',
                    textAlign: TextAlign.center,
                    style: AppText.bodySoft.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  GlassButton(
                    label: 'إعادة المحاولة',
                    icon: Icons.refresh_rounded,
                    primary: false,
                    expand: true,
                    onTap: _load,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return GlassPage(
      title: 'تشخيص التنبيه',
      child: RefreshIndicator(
        color: AppColors.gold,
        backgroundColor: AppColors.night,
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassPanel(
                radius: 24,
                blur: 22,
                opacity: 0.07,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.health_and_safety_outlined,
                          size: 18,
                          color: AppColors.goldLight,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'اختبار فوري للصلاة على النبي، والأذان بصوته الكامل — '
                            'الاتنين بيتخطوا أوقات الهدوء.',
                            style: AppText.bodySoft.copyWith(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GlassButton(
                      label: 'اختبار الآن',
                      icon: Icons.play_arrow_rounded,
                      expand: true,
                      onTap: _testNow,
                    ),
                    const SizedBox(height: 8),
                    GlassButton(
                      label: 'اختبار الأذان',
                      icon: Icons.mosque_rounded,
                      primary: false,
                      expand: true,
                      onTap: _testPrayer,
                    ),
                    const SizedBox(height: 8),
                    GlassButton(
                      label: 'أذان مجدول بعد دقيقتين',
                      icon: Icons.alarm_rounded,
                      primary: false,
                      expand: true,
                      onTap: _testScheduledAdhan,
                    ),
                    const SizedBox(height: 8),
                    GlassButton(
                      label: 'إعادة تشغيل آية الفتح',
                      icon: Icons.restart_alt_rounded,
                      primary: false,
                      expand: true,
                      onTap: _restartAyah,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionTitle(title: 'حالة النظام'),
              GlassPanel(
                radius: 24,
                blur: 20,
                opacity: 0.055,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    _DiagRow(
                      label: 'الإشعارات',
                      value: notifications ? 'مفعّلة' : 'مقفولة',
                      good: notifications,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'وضع الصوت',
                      value: _ringerLabel(ringer),
                      good: ringer != 'silent',
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'لا يزعج (DND)',
                      value: _dndLabel(dnd),
                      good: dnd == 1 || dnd == 4,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'المنبّه الدقيق',
                      value: exact ? 'مسموح' : 'غير مسموح',
                      good: exact,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'شبكة الأمان الدورية',
                      value: healJob ? 'شغّالة' : 'متوقفة',
                      good: healJob,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'آخر إصلاح (heal)',
                      value: _when(lastHealAt),
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'آخر استرجاع طاقة',
                      value: _when(lastPowerRecoveryAt),
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'آخر فحص تحديث',
                      value:
                          '${_when(lastUpdateCheckAt)}$updateResultLabel',
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'توفير البطارية',
                      value: powerSave ? 'مفعّل' : 'غير مفعّل',
                      good: !powerSave,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'استثناء البطارية',
                      value: ignoringBattery ? 'مستثنى' : 'غير مستثنى',
                      good: ignoringBattery,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'صوت الوضع الصامت',
                      value: loud ? 'مفعّل' : 'مقفول',
                      good: loud,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'أوقات الهدوء',
                      value: !quietEnabled
                          ? 'مقفولة'
                          : quietNow
                          ? 'مفعّلة الآن — الصوت متوقف'
                          : 'مفعّلة (بس مش دلوقتي)',
                      good: !quietNow,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'صوت الأذان',
                      value: _voiceLabel(adhanVoice),
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'خدمة آية الفتح',
                      value: ayahService ? 'شغّالة' : 'متوقفة',
                      good: ayahService,
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'الظهور فوق التطبيقات',
                      value: overlay ? 'مسموح' : 'غير مسموح',
                      good: overlay,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionTitle(title: 'آخر تذكير والقادم'),
              GlassPanel(
                radius: 24,
                blur: 20,
                opacity: 0.055,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    _DiagRow(label: 'آخر تشغيل', value: _when(lastTime)),
                    _divider(),
                    _DiagRow(
                      label: 'النتيجة',
                      value: _statusLabel(lastStatus),
                      good:
                          lastStatus != null &&
                          !lastStatus.contains('fail') &&
                          !lastStatus.contains('error'),
                    ),
                    if (lastReason != null && lastReason.isNotEmpty) ...[
                      _divider(),
                      _DiagRow(label: 'السبب', value: lastReason),
                    ],
                    _divider(),
                    _DiagRow(
                      label: 'المنبّه القادم للتذكير',
                      value: _when(nextSalawat),
                    ),
                    _divider(),
                    _DiagRow(
                      label: 'المنبّه القادم للأذان',
                      value: _when(nextPrayer),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionTitle(title: 'أخطاء الجدولة'),
              GlassPanel(
                radius: 24,
                blur: 20,
                opacity: 0.055,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    _DiagRow(
                      label: 'آخر خطأ جدولة',
                      value: (scheduleError == null || scheduleError.isEmpty)
                          ? 'مفيش خطأ مسجّل'
                          : scheduleError,
                      good: scheduleError == null || scheduleError.isEmpty,
                    ),
                    if (scheduleErrorTime != null &&
                        scheduleErrorTime > 0) ...[
                      _divider(),
                      _DiagRow(
                        label: 'وقت الخطأ',
                        value: _when(scheduleErrorTime),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionTitle(title: 'القنوات'),
              GlassPanel(
                radius: 24,
                blur: 20,
                opacity: 0.055,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: _channels(channels),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      label: 'تحديث',
                      icon: Icons.refresh_rounded,
                      primary: false,
                      onTap: _load,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      label: 'إعدادات الإشعارات',
                      icon: Icons.settings_outlined,
                      primary: false,
                      onTap: NotificationService.openNotificationSettings,
                    ),
                  ),
                ],
              ),
              if (_loading) ...[
                const SizedBox(height: 18),
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ],
              if (!_loading && _failed) ...[
                const SizedBox(height: 18),
                Text(
                  'تعذّر قراءة حالة التنبيهات من النظام — جرّب تاني.',
                  textAlign: TextAlign.center,
                  style: AppText.bodySoft.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 10),
                GlassButton(
                  label: 'إعادة المحاولة',
                  icon: Icons.refresh_rounded,
                  primary: false,
                  expand: true,
                  onTap: _load,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _channels(Object? raw) {
    if (raw is! List || raw.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          'مفيش بيانات قنوات متاحة على النسخة دي من أندرويد.',
          style: AppText.label.copyWith(fontSize: 11),
        ),
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final label = item['label']?.toString() ?? 'قناة';
      final importance = (item['importance'] as num?)?.toInt() ?? -1;
      if (rows.isNotEmpty) rows.add(_divider());
      rows.add(
        _DiagRow(
          label: label,
          value: _importanceLabel(importance),
          good: importance >= 3,
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _divider() =>
      Divider(height: 1, color: Colors.white.withValues(alpha: 0.05));

  String _ringerLabel(String? value) {
    switch (value) {
      case 'silent':
        return 'صامت';
      case 'vibrate':
        return 'اهتزاز';
      case 'normal':
        return 'عادي';
      default:
        return '—';
    }
  }

  String _dndLabel(int value) {
    switch (value) {
      case 1:
        return 'كل الإشعارات';
      case 2:
        return 'الأولويات فقط';
      case 3:
        return 'لا شيء';
      case 4:
        return 'المنبّهات فقط';
      default:
        return 'غير معروف';
    }
  }

  String _voiceLabel(String? id) {
    switch (id) {
      case 'harak':
        return 'مصري — عبد الناصر حرك';
      case 'fouad':
        return 'عربي — فؤاد عدن';
      case 'calm':
        return 'هادئ';
      default:
        return '—';
    }
  }

  String _importanceLabel(int value) {
    switch (value) {
      case 0:
        return 'مقفولة';
      case 1:
        return 'منخفضة';
      case 2:
        return 'منخفضة';
      case 3:
        return 'عادية';
      case 4:
        return 'عالية';
      case 5:
        return 'قصوى';
      default:
        return 'غير معروفة';
    }
  }

  String _statusLabel(String? value) {
    switch (value) {
      case 'recording':
        return 'بيتشغّل التسجيل';
      case 'recording_done':
        return 'التسجيل خلص';
      case 'recording_error':
        return 'فشل التسجيل';
      case 'recording_timeout':
        return 'انتهت مدة الأمان';
      case 'fallback_tts':
        return 'بديل: نطق';
      case 'tts':
        return 'بيتنطق التذكير';
      case 'tts_done':
        return 'النطق خلص';
      case 'tts_error':
        return 'فشل النطق';
      case 'tts_init':
      case 'tts_null':
      case 'tts_language':
      case 'tts_queue':
      case 'tts_exception':
        return 'فشل النطق';
      case 'quiet':
        return 'صامت (أوقات هدوء)';
      case 'vibrate':
        return 'اهتزاز فقط';
      default:
        return 'مفيش تشغيل مسجّل';
    }
  }

  String _when(int? millis) {
    if (millis == null || millis <= 0) return '—';
    final date = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${timeLabel(date)} · ${arabicDigits('${date.day}')}/${arabicDigits('${date.month}')}';
  }
}

class _DiagRow extends StatelessWidget {
  final String label;
  final String value;
  final bool? good;

  const _DiagRow({required this.label, required this.value, this.good});

  @override
  Widget build(BuildContext context) {
    final color = good == null
        ? AppColors.textSecondary
        : good!
        ? AppColors.emerald
        : AppColors.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 11),
      child: Row(
        children: [
          if (good != null) ...[
            Icon(
              good! ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              size: 15,
              color: color,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(label, style: AppText.body.copyWith(fontSize: 13.5)),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.left,
              style: AppText.label.copyWith(fontSize: 11, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
