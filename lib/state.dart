import 'dart:async';

import 'package:flutter/material.dart';

import 'data.dart';
import 'location.dart';
import 'mosques.dart';
import 'notifications.dart';
import 'quran.dart';
import 'store.dart';
import 'theme.dart';

class AppState extends ChangeNotifier {
  AppState({
    this.quran,
    this.mosques,
    this.onlineMap = false,
    Map<String, dynamic>? saved,
  }) {
    // وضع حماية البيانات (فشل/تلف تحميل) بييجي من Store.load في main —
    // الحفظ وقتها بيتحوّل لمفتاح منفصل ومش بيكتب فوق الأصل/النسخة.
    dataWriteProtected = Store.writeProtected;
    corruptDataRaw = Store.corruptRaw;
    if (saved != null) _restore(saved);
    _ensureSalawatDay();
  }

  final Quran? quran;
  MosqueIndex? mosques;

  static const int totalAyahs = 6236;

  int ayahIndex = 0;
  int ayahsDone = 0;

  /// عدّاد الصلاة على النبي «النهارده» — بيتصفّر مع تغيّر اليوم
  /// (المفتاح المحفوظ salawatDay). بيانات قديمة بدون يوم بتترحّل
  /// باعتبارها عدّاد النهارده بدل ما تتمسح.
  int salawatCount = 0;
  String _salawatDay = '';
  int tasbihCount = 0;

  /// عدّادات الأذكار/الحصن/المسبحة المحفوظة — مفتاح حر لكل عدّاد
  /// (مثلًا 'adhkar:morning:0' أو 'hisn:<باب>:<ذكر>' أو 'tasbih:cycle')
  /// والقيمة العدد الحالي. بتتحفظ في JSON تحت adhkarCounters وبتفضل
  /// بعد الخروج من الشاشة وإعادة تشغيل التطبيق. عدّلها بس عن طريق
  /// [setAdhkarCounter] عشان الحفظ والإشعار يحصلوا.
  final Map<String, int> adhkarCounters = {};

  /// true لو تحميل البيانات فشل/تلف ومفيش نسخة صالحة: الحفظ محوّل
  /// لمفتاح منفصل لحد قرار صريح من المستخدم (شوف Store).
  bool dataWriteProtected = false;

  /// النص التالف الأصلي لو متاح — لعرض خيار نسخه/استرجاعه يدويًا.
  String? corruptDataRaw;
  int todayAyahs = 0;
  int todayLetters = 0;
  int weekAyahs = 0;
  int totalLetters = 0;
  String _statsDay = '';
  String _statsWeek = '';
  String reciter = 'Alafasy_128kbps';
  /// 0 = التذكير متوقف. آخر فترة اختارها المستخدم محفوظة في [salawatLastInterval].
  int salawatInterval = 5;
  int salawatLastInterval = 5;
  bool quietHours = true;
  int quietStartHour = 23;
  int quietEndHour = 6;
  String salawatVoiceMode = 'rotate';
  bool azanEnabled = true;
  bool fridayKahf = true;
  bool adhkarReminder = true;
  bool ayahOnUnlock = true;
  bool salawatLoud = true;
  bool onlineMap;
  bool preAlertEnabled = true;
  int preAlertMinutes = preAlertMinutesDefault;
  bool adhanVibration = false;
  int adhanVibrationDuration = adhanVibrationDurationDefault;
  bool glassMotion = true;
  bool paperMode = false;
  bool onLightScreen = true;
  double textScale = 1.0;
  int khatmaDays = 30;
  bool onboarded = false;
  bool permissionsAsked = false;
  final List<int> bookmarks = [];

  /// معرّفات الأحاديث المحفوظة — الأحدث في الأول. متوافقة مع النسخ
  /// الاحتياطي والاستيراد؛ النسخ القديمة بدون المفتاح بتبدأ فاضية.
  final List<int> savedHadeeths = [];

  /// اسم المحافظة المختارة يدويًا للمواقيت؛ null ⇒ أقرب محافظة للموقع (في الذاكرة).
  String? prayerAreaName;
  final Set<String> completedPrayers = {};
  String _completedPrayersDay = '';

  // ─── إعداد التنبيه قبل الأذان (٠–٣٠ دقيقة) ───────────────────────────────
  /// حدود مدّة التنبيه قبل الأذان بالدقائق. ٠ يعني «متوقف» حتى لو العَلم مفتوح.
  static const int preAlertMinutesMin = 0;
  static const int preAlertMinutesMax = 30;
  static const int preAlertMinutesDefault = 10;

  /// القيمة الفعلية المستخدمة في الجدولة: ٠ لو العَلم مقفول، وإلا الدقائق المختارة.
  int get effectivePreAlertMinutes =>
      preAlertEnabled ? preAlertMinutes : 0;

  /// توافق خلفي مع المفتاح القديم `preAlert` (عَلم مفتوح = فيه تنبيه).
  bool get preAlert => preAlertEnabled && preAlertMinutes > 0;

  // ─── اهتزاز الأذان (مدّة قصوى بالدقائق) ──────────────────────────────────
  static const int adhanVibrationDurationMin = 1;
  static const int adhanVibrationDurationMax = 30;
  static const int adhanVibrationDurationDefault = 30;

  /// عدد أوراد الختمة المكتملة فعليًا (للتقويم)، ومنع تكرار ورد نفس اليوم.
  int completedWards = 0;
  String _lastWardDate = '';

  /// بيتغيّر مع كل تعديل — بيستخدم لمنع الجدولة القديمة من الكتابة فوق الأحدث.
  int get settingsRevision => _settingsRevision;
  int _settingsRevision = 0;

  /// قراءة آمنة لأي قيمة — بترجع الافتراضي لو النوع مش متوقع
  /// (بيانات تالفة أو مستوردة أو من إصدار قديم) بدل ما ترمي TypeError.
  static int _safeInt(Object? value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static double _safeDouble(Object? value, double fallback) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static bool _safeBool(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  static String? _safeString(Object? value) =>
      value is String ? value : null;

  void _restore(Map<String, dynamic> saved) {
    int asInt(String key, int fallback) =>
        _safeInt(saved[key], fallback);
    bool asBool(String key, bool fallback) =>
        _safeBool(saved[key], fallback);
    double asDouble(String key, double fallback) =>
        _safeDouble(saved[key], fallback);

    ayahIndex = asInt('ayahIndex', ayahIndex).clamp(0, totalAyahs - 1);
    ayahsDone = asInt('ayahsDone', ayahsDone).clamp(0, totalAyahs);
    salawatCount = asInt('salawatCount', salawatCount).clamp(0, 1000000000);
    _salawatDay = _safeString(saved['salawatDay']) ?? '';
    tasbihCount = asInt('tasbihCount', tasbihCount).clamp(0, 1000000000);
    adhkarCounters.clear();
    final savedCounters = saved['adhkarCounters'];
    if (savedCounters is Map) {
      for (final entry in savedCounters.entries) {
        if (adhkarCounters.length >= 500) break;
        final key = entry.key.toString();
        if (key.isEmpty || key.length > 200) continue;
        final value = _safeInt(entry.value, 0).clamp(0, 1000000000);
        if (value > 0) adhkarCounters[key] = value;
      }
    }
    todayAyahs = asInt('todayAyahs', todayAyahs).clamp(0, totalAyahs);
    todayLetters = asInt('todayLetters', todayLetters).clamp(0, 1000000);
    weekAyahs = asInt('weekAyahs', weekAyahs).clamp(0, totalAyahs);
    totalLetters = asInt('totalLetters', totalLetters).clamp(0, 50000000);
    _statsDay = _safeString(saved['statsDay']) ?? '';
    _statsWeek = _safeString(saved['statsWeek']) ?? '';

    final savedReciter = _safeString(saved['reciter']);
    if (savedReciter != null &&
        quranReciters.any((r) => r.id == savedReciter)) {
      reciter = savedReciter;
    }

    salawatInterval = asInt('salawatInterval', salawatInterval)
        .clamp(0, 1440);
    salawatLastInterval = asInt(
      'salawatLastInterval',
      salawatInterval > 0 ? salawatInterval : 5,
    ).clamp(1, 1440);

    quietHours = asBool('quietHours', quietHours);
    quietStartHour = asInt('quietStartHour', quietStartHour).clamp(0, 23);
    quietEndHour = asInt('quietEndHour', quietEndHour).clamp(0, 23);
    final savedVoice = _safeString(saved['salawatVoiceMode']);
    if (savedVoice != null &&
        const ['rotate', '1', '2', '3'].contains(savedVoice)) {
      salawatVoiceMode = savedVoice;
    }
    azanEnabled = asBool('azanEnabled', azanEnabled);
    fridayKahf = asBool('fridayKahf', fridayKahf);
    adhkarReminder = asBool('adhkarReminder', adhkarReminder);

    bookmarks.clear();
    final savedBookmarks = saved['bookmarks'];
    if (savedBookmarks is List) {
      for (final value in savedBookmarks) {
        if (value is! num) continue;
        final index = value.toInt();
        if (index < 0 || index >= totalAyahs) continue;
        if (!bookmarks.contains(index)) bookmarks.add(index);
      }
    }

    savedHadeeths.clear();
    final savedHadeethList = saved['savedHadeeths'];
    if (savedHadeethList is List) {
      for (final value in savedHadeethList) {
        if (value is! num) continue;
        final id = value.toInt();
        if (id <= 0 || id > 1000000000) continue;
        if (!savedHadeeths.contains(id)) savedHadeeths.add(id);
        if (savedHadeeths.length >= 5000) break;
      }
    }

    ayahOnUnlock = asBool('ayahOnUnlock', ayahOnUnlock);
    salawatLoud = asBool('salawatLoud', salawatLoud);
    final savedArea = _safeString(saved['prayerAreaName']);
    prayerAreaName = egyptAreaByName(savedArea) != null ? savedArea : null;
    onlineMap = asBool('onlineMap', onlineMap);
    // ترحيل: النسخ القديمة كان فيها `preAlert` عَلمًا فقط. لو مفيش مفتاح
    // دقائق، نعتبر العَلم القديم: true ⇒ ١٠ دقائق، false ⇒ تنبيه متوقف.
    final savedPreAlert = saved['preAlert'];
    if (saved['preAlertEnabled'] == null &&
        saved['preAlertMinutes'] == null &&
        savedPreAlert is bool) {
      preAlertEnabled = savedPreAlert;
    } else {
      preAlertEnabled = asBool('preAlertEnabled', preAlertEnabled);
    }
    preAlertMinutes = asInt('preAlertMinutes', preAlertMinutes)
        .clamp(preAlertMinutesMin, preAlertMinutesMax);
    adhanVibration = asBool('adhanVibration', adhanVibration);
    adhanVibrationDuration = asInt(
      'adhanVibrationDuration',
      adhanVibrationDuration,
    ).clamp(adhanVibrationDurationMin, adhanVibrationDurationMax);
    glassMotion = asBool('glassMotion', glassMotion);
    paperMode = asBool('paperMode', paperMode);
    onLightScreen = asBool('onLightScreen', onLightScreen);
    // نفس مدى سلايدر الإعدادات بالظبط — قيمة مستوردة بره المدى كانت
    // بتكسر تأكيد السلايدر وبتعرض المؤشر بره المسار.
    textScale = asDouble('textScale', textScale).clamp(0.9, 1.3);
    khatmaDays = asInt('khatmaDays', khatmaDays).clamp(1, 3650);
    onboarded = asBool('onboarded', onboarded);
    permissionsAsked = asBool('permissionsAsked', permissionsAsked);

    completedPrayers.clear();
    final prayers = saved['completedPrayers'];
    if (prayers is List) {
      for (final value in prayers) {
        if (value is String && value.trim().isNotEmpty) {
          completedPrayers.add(value);
        }
      }
    }
    // ترحيل آمن: بيانات قديمة بدون تاريخ تُعتبر «النهارده» بدل ما تتمسح.
    final storedPrayerDay = _safeString(saved['completedPrayersDay']);
    _completedPrayersDay = storedPrayerDay ?? '';
    if (_completedPrayersDay.isEmpty && completedPrayers.isNotEmpty) {
      _completedPrayersDay = _dayKey(appNow());
    } else {
      _ensurePrayerDay();
    }

    // ترحيل عدد الأوراد القديم: من التقدّم الفعلي لو المفتاح مش موجود.
    final savedWards = saved['completedWards'];
    completedWards = savedWards == null
        ? (ayahsDone / dailyTarget).floor().clamp(0, khatmaDays)
        : _safeInt(savedWards, 0).clamp(0, khatmaDays);
    _lastWardDate = _safeString(saved['lastWardDate']) ?? '';

    _ensureStatsPeriod();
    _ensureSalawatDay();
  }

  Map<String, dynamic> toJson() => {
    'ayahIndex': ayahIndex,
    'ayahsDone': ayahsDone,
    'salawatCount': salawatCount,
    'salawatDay': _salawatDay,
    'tasbihCount': tasbihCount,
    'adhkarCounters': Map<String, int>.from(adhkarCounters),
    'todayAyahs': todayAyahs,
    'todayLetters': todayLetters,
    'weekAyahs': weekAyahs,
    'totalLetters': totalLetters,
    'statsDay': _statsDay,
    'statsWeek': _statsWeek,
    'reciter': reciter,
    'salawatInterval': salawatInterval,
    'salawatLastInterval': salawatLastInterval,
    'quietHours': quietHours,
    'quietStartHour': quietStartHour,
    'quietEndHour': quietEndHour,
    'salawatVoiceMode': salawatVoiceMode,
    'azanEnabled': azanEnabled,
    'fridayKahf': fridayKahf,
    'adhkarReminder': adhkarReminder,
    'bookmarks': bookmarks,
    'savedHadeeths': savedHadeeths,
    'ayahOnUnlock': ayahOnUnlock,
    'salawatLoud': salawatLoud,
    'prayerAreaName': prayerAreaName,
    'onlineMap': onlineMap,
    'preAlert': preAlert,
    'preAlertEnabled': preAlertEnabled,
    'preAlertMinutes': preAlertMinutes,
    'adhanVibration': adhanVibration,
    'adhanVibrationDuration': adhanVibrationDuration,
    'glassMotion': glassMotion,
    'paperMode': paperMode,
    'onLightScreen': onLightScreen,
    'textScale': textScale,
    'khatmaDays': khatmaDays,
    'onboarded': onboarded,
    'permissionsAsked': permissionsAsked,
    'completedPrayers': completedPrayers.toList(),
    'completedPrayersDay': _completedPrayersDay,
    'completedWards': completedWards,
    'lastWardDate': _lastWardDate,
  };

  /// إصدار صيغة النسخة الاحتياطية المُصدّرة. النسخ القديمة (خريطة حالة
  /// مسطّحة بدون غلاف) لسه مقبولة في الاستيراد لو صالحة فعلًا.
  static const int backupVersion = 1;

  /// مفاتيح حالة معروفة — للتمييز بين نسخة حقيقية وأي JSON عشوائي.
  static const Set<String> _knownStateKeys = {
    'ayahIndex', 'ayahsDone', 'salawatCount', 'salawatDay', 'tasbihCount',
    'adhkarCounters', 'todayAyahs', 'todayLetters', 'weekAyahs',
    'totalLetters', 'statsDay', 'statsWeek', 'reciter', 'salawatInterval',
    'salawatLastInterval', 'quietHours', 'quietStartHour', 'quietEndHour',
    'salawatVoiceMode', 'azanEnabled', 'fridayKahf', 'adhkarReminder',
    'bookmarks', 'ayahOnUnlock', 'salawatLoud', 'prayerAreaName',
    'onlineMap', 'preAlert', 'preAlertEnabled', 'preAlertMinutes',
    'adhanVibration', 'adhanVibrationDuration',
    'glassMotion', 'paperMode', 'onLightScreen',
    'textScale', 'khatmaDays', 'onboarded', 'permissionsAsked',
    'completedPrayers', 'completedPrayersDay', 'completedWards',
    'lastWardDate', 'savedHadeeths',
  };

  /// النسخة المُصدّرة: غلاف فيه رقم إصدار + الحالة كاملة.
  Map<String, dynamic> toBackupJson() => {
    'mishkatBackupVersion': backupVersion,
    'app': 'mishkat',
    'data': toJson(),
  };

  /// يتحقق إن الخريطة نسخة احتياطية صالحة ويرجع خريطة الحالة الداخلية،
  /// أو null لو مش نسخة (حتى {} أو JSON فيه مفاتيح غريبة). النسخة
  /// الحقيقية دايمًا فيها مفاتيح حالة كتير معروفة؛ أقل من كده مرفوض.
  static Map<String, dynamic>? validateBackup(Map<String, dynamic> map) {
    Map<String, dynamic> data = map;
    if (map.containsKey('mishkatBackupVersion') ||
        map.containsKey('data')) {
      final version = _safeInt(map['mishkatBackupVersion'], -1);
      if (version < 1 || version > backupVersion) return null;
      final inner = map['data'];
      if (inner is Map<String, dynamic>) {
        data = inner;
      } else if (inner is Map) {
        data = Map<String, dynamic>.from(inner);
      } else {
        return null;
      }
    }
    var known = 0;
    for (final key in data.keys) {
      if (_knownStateKeys.contains(key)) known++;
    }
    if (known < 8) return null;
    return data;
  }

  void _commit() {
    _settingsRevision++;
    notifyListeners();
    _persist();
  }

  /// حفظ مضمون: بنستنى الكتابة ونسجّل أي فشل بدل ما نبلّعه.
  Future<void> _persist() async {
    try {
      await Store.save(toJson());
    } catch (error, stack) {
      debugPrint('Mishkat: فشل حفظ الحالة — $error\n$stack');
    }
  }

  void finishOnboarding() {
    onboarded = true;
    _commit();
  }

  void markPermissionsAsked() {
    if (permissionsAsked) return;
    permissionsAsked = true;
    _commit();
  }

  /// هل فشل تحميل المصحف؟ يُعرض للمستخدم بدل الوقوع في آيات وهمية.
  bool get quranLoadFailed => quran == null;

  Ayah get currentAyah {
    final q = quran;
    if (q != null) return q.at(ayahIndex).toAyah();
    // المصحف لم يُحمَّل — نرجع آية محايدة بدون مرجع رقمي خاطئ.
    return const Ayah(
      text: 'تعذّر تحميل المصحف — أعد تشغيل التطبيق.',
      surah: '',
      reference: '',
    );
  }

  double get khatmaProgress => (ayahsDone / totalAyahs).clamp(0.0, 1.0);
  int get dailyTarget => (totalAyahs / khatmaDays.clamp(1, 3650)).ceil();
  bool get khatmaComplete => ayahsDone >= totalAyahs;
  int get dayNumber =>
      ((ayahsDone / dailyTarget).floor() + 1).clamp(1, khatmaDays);

  /// يُستدعى بعد ما فهرس المساجد يتحمّل في الخلفية (أول إطار مش بيتأخر).
  void attachMosques(MosqueIndex index) {
    mosques = index;
    _nearestComputed = false;
    _nearest = null;
    notifyListeners();
  }

  MosquePlace? _nearest;
  bool _nearestComputed = false;
  GeoPoint? _myLocation;
  bool _locating = false;

  /// آخر موقع معروف للجهاز (لا يُخزَّن ولا يُرسَل).
  GeoPoint? get myLocation => _myLocation;
  bool get hasLocation => _myLocation != null;

  /// هل المستخدم اختار محافظة المواقيت يدويًا؟
  bool get prayerAreaIsManual => prayerAreaName != null;

  /// محافظة حساب المواقيت: اليدوية، وإلا الأقرب للموقع (في الذاكرة)، وإلا القاهرة.
  EgyptArea get prayerArea {
    final saved = egyptAreaByName(prayerAreaName);
    if (saved != null) return saved;
    final location = _myLocation;
    if (location != null) return nearestEgyptArea(location.lat, location.lon);
    return egyptAreas.first;
  }

  /// هل إحنا حاليًا داخل أوقات الهدوء المخصّصة؟
  bool get quietNow {
    if (!quietHours) return false;
    final hour = appNow().hour;
    if (quietStartHour == quietEndHour) return false;
    if (quietStartHour > quietEndHour) {
      return hour >= quietStartHour || hour < quietEndHour;
    }
    return hour >= quietStartHour && hour < quietEndHour;
  }

  void setPrayerArea(String? name) {
    prayerAreaName = (name == null || name.trim().isEmpty) ? null : name;
    NotificationService.schedulePrayers(
      enabled: azanEnabled,
      area: prayerArea,
      preAlertMinutes: effectivePreAlertMinutes,
    );
    _commit();
  }

  /// يطلب الموقع مرة واحدة عند فتح التطبيق عشان «أقرب جامع» يظهر صح.
  Future<void> locateForNearest({bool requestPermission = true}) async {
    if (_locating) return;
    _locating = true;
    try {
      final services = await LocationService.servicesEnabled();
      if (!services) return;
      var allowed = await LocationService.granted();
      if (!allowed) {
        if (!requestPermission) return;
        allowed = await LocationService.requestPermission();
      }
      if (!allowed) return;
      final point = await LocationService.current();
      if (point == null) return;
      _myLocation = point;
      _nearestComputed = false;
      // لو مفيش اختيار يدوي، المواقيت بتتبع أقرب محافظة — نعيد الجدولة.
      if (prayerAreaName == null) {
        unawaited(
          NotificationService.schedulePrayers(
            enabled: azanEnabled,
            area: prayerArea,
            preAlertMinutes: effectivePreAlertMinutes,
          ),
        );
      }
      notifyListeners();
    } finally {
      _locating = false;
    }
  }

  /// نقطة حساب المسافة: موقعك لو متاح، وإلا القاهرة كافتراضي.
  GeoPoint get _origin =>
      _myLocation ?? const GeoPoint(defaultLatitude, defaultLongitude);

  /// أقرب جامع حقيقي من البيانات المضمّنة حول موقعك (أو القاهرة افتراضيًا).
  /// يُحسب مرة واحدة بعد تحميل الفهرس، وبيتكاش.
  MosquePlace? get nearestMosque {
    if (!_nearestComputed) {
      _nearest = _computeNearest();
      _nearestComputed = true;
    }
    return _nearest;
  }

  MosquePlace? _computeNearest() {
    final index = mosques;
    if (index == null) return null;
    final origin = _origin;
    final list = index.nearest(origin.lat, origin.lon, limit: 1, maxKm: 80);
    return list.isEmpty ? null : list.first;
  }

  double get nearestMosqueMeters {
    final mosque = nearestMosque;
    if (mosque == null) return 0;
    final origin = _origin;
    return mosque.distanceMeters(origin.lat, origin.lon);
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _weekKey(DateTime d) {
    // UTC للتواريخ فقط: الفروق بين أيام التوقيت الصيفي (٢٣/٢٥ ساعة)
    // ما تأثرش على رقم اليوم/الأسبوع.
    final dayOfYear = DateTime.utc(d.year, d.month, d.day)
        .difference(DateTime.utc(d.year, 1, 1))
        .inDays;
    final week = dayOfYear ~/ 7;
    return '${d.year}-W$week';
  }

  void _ensureStatsPeriod() {
    final now = appNow();
    final dk = _dayKey(now);
    final wk = _weekKey(now);
    if (_statsDay != dk) {
      _statsDay = dk;
      todayAyahs = 0;
      todayLetters = 0;
    }
    if (_statsWeek != wk) {
      _statsWeek = wk;
      weekAyahs = 0;
    }
  }

  /// عدّاد الصلاة على النبي عدّاد «النهارده»: أول ما اليوم يتغير بيتصفّر.
  /// بيانات قديمة بدون يوم محفوظ بتترحّل باعتبار عدّادها بتاع النهارده
  /// (نفس ترحيل علامات الصلوات) بدل ما يتمسح فجأة.
  void _ensureSalawatDay() {
    final today = _dayKey(appNow());
    if (_salawatDay.isEmpty) {
      _salawatDay = today;
    } else if (_salawatDay != today) {
      _salawatDay = today;
      salawatCount = 0;
    }
  }

  /// علامات الصلوات مرتبطة بتاريخ اليوم — أول ما اليوم يتغير بتتصفّر.
  void _ensurePrayerDay() {
    final today = _dayKey(appNow());
    if (_completedPrayersDay != today) {
      _completedPrayersDay = today;
      completedPrayers.clear();
    }
  }

  /// يتنادى عند رجوع التطبيق للمقدمة وعند تغيّر اليوم (مؤقّت كل دقيقة).
  /// بيحدّث فترات الإحصائيات وعلامات الصلوات من غير ما يمسح أي حاجة تانية.
  void refreshDaily() {
    final oldStatsDay = _statsDay;
    final oldPrayerDay = _completedPrayersDay;
    final oldSalawatDay = _salawatDay;
    final wasComplete = ayahsDone >= totalAyahs;
    _ensureStatsPeriod();
    _ensurePrayerDay();
    _ensureSalawatDay();
    if (_statsDay != oldStatsDay ||
        _completedPrayersDay != oldPrayerDay ||
        _salawatDay != oldSalawatDay ||
        (ayahsDone >= totalAyahs) != wasComplete) {
      notifyListeners();
      _persist();
    }
  }

  int _lettersOf(int startIndex, int count) {
    if (count <= 0) return 0;
    final q = quran;
    if (q == null) return count * 35;
    var sum = 0;
    for (var i = 0; i < count; i++) {
      final t = q.at(startIndex + i).text;
      for (final r in t.runes) {
        if (r >= 0x0621 && r <= 0x064A) sum++;
      }
    }
    return sum;
  }

  void _recordReading(int ayahs, int letters) {
    _ensureStatsPeriod();
    todayAyahs = (todayAyahs + ayahs).clamp(0, totalAyahs);
    todayLetters = (todayLetters + letters).clamp(0, 1000000);
    weekAyahs = (weekAyahs + ayahs).clamp(0, totalAyahs);
    totalLetters = (totalLetters + letters).clamp(0, 50000000);
  }

  void setReciter(String id) {
    reciter = id;
    NotificationService.setReciter(id);
    _commit();
  }

  void completeAyah() {
    if (khatmaComplete) {
      // الختمة خلصت: تنقّل بس، من غير آيات/إحصائيات بلا حد.
      ayahIndex = (ayahIndex + 1) % totalAyahs;
      NotificationService.setAyahIndex(ayahIndex);
      _commit();
      return;
    }
    final letters = _lettersOf(ayahIndex, 1);
    ayahIndex = (ayahIndex + 1) % totalAyahs;
    ayahsDone = (ayahsDone + 1).clamp(0, totalAyahs);
    _recordReading(1, letters);
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void previousAyah() {
    final previousIndex = (ayahIndex - 1 + totalAyahs) % totalAyahs;
    ayahIndex = previousIndex;
    if (ayahsDone > 0) {
      ayahsDone--;
      // ننقص بنفس منطق الزيادة: اليوم والأسبوع والحروف، مقصوصة عند صفر.
      _ensureStatsPeriod();
      final letters = _lettersOf(previousIndex, 1);
      todayAyahs = (todayAyahs - 1).clamp(0, totalAyahs);
      weekAyahs = (weekAyahs - 1).clamp(0, totalAyahs);
      todayLetters = (todayLetters - letters).clamp(0, 1000000);
      totalLetters = (totalLetters - letters).clamp(0, 50000000);
    }
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void nextAyah() {
    ayahIndex = (ayahIndex + 1) % totalAyahs;
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  /// ينهي ورد اليوم. يرجع false لو الورد اتسجّل بالفعل النهارده أو الختمة
  /// خلصت — عشان الضغط المتكرر ما يخلصش الختمة في ثوانٍ.
  bool completeDaily() {
    _ensureStatsPeriod();
    if (khatmaComplete) return false;
    final today = _dayKey(appNow());
    if (_lastWardDate == today) return false;
    final remaining = totalAyahs - ayahsDone;
    if (remaining <= 0) return false;
    // القصّ عند نهاية المصحف: ما نضيفش ورد كامل لو الباقي أقل منه.
    final step = dailyTarget < remaining ? dailyTarget : remaining;
    final letters = _lettersOf(ayahIndex, step);
    ayahIndex = (ayahIndex + step) % totalAyahs;
    ayahsDone = (ayahsDone + step).clamp(0, totalAyahs);
    completedWards = (completedWards + 1).clamp(0, khatmaDays);
    _lastWardDate = today;
    _recordReading(step, letters);
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
    return true;
  }

  /// يبدأ ختمة جديدة من أول المصحف مع الحفاظ على الإحصائيات والعدّادات.
  void startNewKhatma() {
    ayahIndex = 0;
    ayahsDone = 0;
    completedWards = 0;
    _lastWardDate = '';
    NotificationService.setAyahIndex(0);
    _commit();
  }

  /// مزامنة موضع الآية والتقدّم مع خدمة آية الفتح في Android (موجب أو سالب).
  Future<void> syncAyahFromNative() async {
    final res = await NotificationService.takeAyahAdvances();
    if (res == null) return;
    if (res.advances != 0) {
      final oldIdx = ayahIndex;
      final doneBefore = ayahsDone;
      ayahIndex = res.index % totalAyahs;
      ayahsDone = (ayahsDone + res.advances).clamp(0, totalAyahs);
      if (res.advances > 0) {
        // ما نسجّلش إحصائيات بعد نهاية المصحف مهما كان عدد التقدّمات.
        final remaining = totalAyahs - doneBefore;
        final counted = res.advances < remaining ? res.advances : remaining;
        if (counted > 0) {
          _recordReading(counted, _lettersOf(oldIdx, counted));
        }
      }
      _commit();
    } else if (res.index != (ayahIndex % totalAyahs)) {
      await NotificationService.setAyahIndex(ayahIndex % totalAyahs);
    }
  }

  void addSalawat() {
    _ensureSalawatDay();
    salawatCount++;
    _commit();
  }

  /// يحدّث عدّاد ذكر/حصن/مسبحة محفوظ ويحفظه فورًا. القيمة صفر أو أقل
  /// بتشيل المفتاح (القراءة الافتراضية عند الشاشات صفر). المفتاح حر
  /// لكن ثابت لكل عدّاد — مثال: 'adhkar:morning:0'، 'hisn:باب:ذكر'،
  /// 'tasbih:cycle'. القراءة: state.adhkarCounters[key] ?? 0.
  void setAdhkarCounter(String key, int value) {
    final safeKey = key.trim();
    if (safeKey.isEmpty || safeKey.length > 200) return;
    if (value <= 0) {
      adhkarCounters.remove(safeKey);
    } else {
      adhkarCounters[safeKey] = value.clamp(0, 1000000000);
    }
    _commit();
  }

  void addTasbih() {
    tasbihCount++;
    _commit();
  }

  bool isBookmarked(int index) => bookmarks.contains(index % totalAyahs);

  void toggleBookmark(int index) {
    final safe = index % totalAyahs;
    if (!bookmarks.remove(safe)) {
      bookmarks.insert(0, safe);
    }
    _commit();
  }

  bool isHadeethSaved(int id) => savedHadeeths.contains(id);

  /// حفظ/إلغاء حفظ حديث — الأحدث في أول القائمة، بحد أقصى ٥٠٠٠ حديث.
  void toggleSavedHadeeth(int id) {
    if (id <= 0) return;
    if (!savedHadeeths.remove(id)) {
      savedHadeeths.insert(0, id);
      if (savedHadeeths.length > 5000) savedHadeeths.removeLast();
    }
    _commit();
  }

  void toggleFridayKahf(bool value) {
    fridayKahf = value;
    NotificationService.setKahfReminder(value);
    _commit();
  }

  void toggleAdhkarReminder(bool value) {
    adhkarReminder = value;
    NotificationService.setAdhkarReminder(value);
    _commit();
  }

  void setInterval(int minutes) {
    final safe = minutes.clamp(0, 1440);
    if (safe > 0) {
      salawatInterval = safe;
      // نحفظ آخر فترة اختارها المستخدم عشان الرجوع مش يفرض ٥ دقايق.
      salawatLastInterval = safe;
    } else {
      salawatInterval = 0;
    }
    NotificationService.setSalawat(
      safe > 0,
      safe > 0 ? safe : salawatLastInterval,
    );
    _commit();
  }

  void togglePrayer(String name) {
    _ensurePrayerDay();
    if (!completedPrayers.remove(name)) completedPrayers.add(name);
    _commit();
  }

  void setDays(int days) {
    khatmaDays = days.clamp(1, 3650);
    completedWards = completedWards.clamp(0, khatmaDays);
    _commit();
  }

  void setTextScale(double value) {
    textScale = value.clamp(0.9, 1.3);
    _commit();
  }

  void toggleGlassMotion(bool value) {
    glassMotion = value;
    _commit();
  }

  void jumpToAyah(int index, {bool updateDone = false}) {
    final safe = index % totalAyahs;
    ayahIndex = safe < 0 ? safe + totalAyahs : safe;
    if (updateDone) {
      ayahsDone = ayahIndex.clamp(0, totalAyahs);
      // لو المستخدم عدّل بداية الختمة، أوراد التقويم تتزامن مع التقدّم.
      completedWards = (ayahsDone / dailyTarget).floor().clamp(0, khatmaDays);
    }
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void toggleAzan(bool value) {
    azanEnabled = value;
    NotificationService.schedulePrayers(
      enabled: value,
      area: prayerArea,
      preAlertMinutes: effectivePreAlertMinutes,
    );
    _commit();
  }

  void toggleSalawatLoud(bool value) {
    salawatLoud = value;
    NotificationService.setSalawatLoud(value);
    _commit();
  }

  void togglePreAlert(bool value) => togglePreAlertEnabled(value);

  void togglePreAlertEnabled(bool value) {
    preAlertEnabled = value;
    _reschedulePrayers();
    _commit();
  }

  /// يضبط دقائق التنبيه قبل الأذان داخل المدى ٠–٣٠. القيمة > ٠ بتفعّل التنبيه.
  void setPreAlertMinutes(int minutes) {
    final clamped = minutes.clamp(preAlertMinutesMin, preAlertMinutesMax);
    preAlertMinutes = clamped;
    if (clamped > 0) preAlertEnabled = true;
    _reschedulePrayers();
    _commit();
  }

  void _reschedulePrayers() {
    NotificationService.schedulePrayers(
      enabled: azanEnabled,
      area: prayerArea,
      preAlertMinutes: effectivePreAlertMinutes,
    );
  }

  void toggleAdhanVibration(bool value) {
    adhanVibration = value;
    _syncAdhanVibration();
    _commit();
  }

  void setAdhanVibrationDuration(int minutes) {
    adhanVibrationDuration =
        minutes.clamp(adhanVibrationDurationMin, adhanVibrationDurationMax);
    _syncAdhanVibration();
    _commit();
  }

  void _syncAdhanVibration() {
    NotificationService.setAdhanVibration(
      adhanVibration,
      adhanVibrationDuration,
    );
  }

  void toggleAyahOnUnlock(bool value) {
    ayahOnUnlock = value;
    NotificationService.setAyahUnlock(value);
    _commit();
  }

  void toggleOnlineMap(bool value) {
    onlineMap = value;
    _commit();
  }

  void toggleQuietHours(bool value) {
    quietHours = value;
    NotificationService.setQuietHours(value);
    _commit();
  }

  void setQuietWindow(int startHour, int endHour) {
    quietStartHour = startHour.clamp(0, 23);
    quietEndHour = endHour.clamp(0, 23);
    NotificationService.setQuietWindow(quietStartHour, quietEndHour);
    _commit();
  }

  void setSalawatVoiceMode(String mode) {
    if (!const ['rotate', '1', '2', '3'].contains(mode)) return;
    salawatVoiceMode = mode;
    NotificationService.setSalawatVoiceMode(mode);
    _commit();
  }

  void togglePaperMode(bool value) {
    paperMode = value;
    _commit();
  }

  /// يرجّع كل الحقول للافتراضي — أساس الاستبدال الكامل في الاستيراد
  /// والحذف، عشان أي قيمة ناقصة ما تتسربش من الحالة الحالية.
  void _resetToDefaults() {
    ayahIndex = 0;
    ayahsDone = 0;
    salawatCount = 0;
    _salawatDay = '';
    tasbihCount = 0;
    adhkarCounters.clear();
    todayAyahs = 0;
    todayLetters = 0;
    weekAyahs = 0;
    totalLetters = 0;
    _statsDay = '';
    _statsWeek = '';
    reciter = 'Alafasy_128kbps';
    salawatInterval = 5;
    salawatLastInterval = 5;
    quietHours = true;
    quietStartHour = 23;
    quietEndHour = 6;
    salawatVoiceMode = 'rotate';
    azanEnabled = true;
    fridayKahf = true;
    adhkarReminder = true;
    bookmarks.clear();
    savedHadeeths.clear();
    ayahOnUnlock = true;
    salawatLoud = true;
    prayerAreaName = null;
    onlineMap = false;
    preAlertEnabled = true;
    preAlertMinutes = preAlertMinutesDefault;
    adhanVibration = false;
    adhanVibrationDuration = adhanVibrationDurationDefault;
    glassMotion = true;
    paperMode = false;
    onLightScreen = true;
    textScale = 1.0;
    khatmaDays = 30;
    onboarded = false;
    permissionsAsked = false;
    completedPrayers.clear();
    _completedPrayersDay = '';
    completedWards = 0;
    _lastWardDate = '';
  }

  /// الاستيراد بيستبدل الحالة كلها — مفيش أي بقايا من الحالة القديمة
  /// (علامات مرجعية/صلوات/أوراد) لو الملف المستورد مش حاوي عليها:
  /// القيم الناقصة ترجع للافتراضي. بيرجع false من غير ما يلمس أي حاجة
  /// لو الخريطة مش نسخة احتياطية صالحة (شوف validateBackup). الترتيب:
  /// إنهاء الحماية (قرار صريح) ثم استبدال الحالة وإشعار الواجهة ثم
  /// مزامنة التذكيرات/آية الفتح أصلًا ثم الحفظ.
  Future<bool> restoreFromJson(Map<String, dynamic> map) async {
    final data = validateBackup(map);
    if (data == null) return false;
    if (dataWriteProtected) await _clearProtectionIfNeeded();
    _resetToDefaults();
    _restore(data);
    _settingsRevision++;
    notifyListeners();
    await applyNativeSettings();
    await _persist();
    return true;
  }

  /// إنهاء وضع حماية البيانات لو شغّال (بقرار صريح: استيراد/حذف/اعتماد
  /// الحالي). لو الطبقة الأصلية ما أكّدتش، الحماية بتفضل والحفظ بيروح
  /// لمفتاح الاسترجاع — مفيش فقد صامت في أي حالة.
  Future<void> _clearProtectionIfNeeded() async {
    if (!dataWriteProtected) return;
    try {
      await Store.clearWriteProtection();
      dataWriteProtected = false;
      corruptDataRaw = null;
    } catch (error) {
      debugPrint('Mishkat: تعذّر إنهاء وضع الحماية — $error');
    }
  }

  /// اعتماد البيانات الحالية كبيانات رئيسية وإنهاء وضع الحماية — قرار
  /// صريح من المستخدم من الإعدادات بعد تأكيد. بيرجع false لو الحماية
  /// ما انتهتش فعليًا.
  Future<bool> acceptCurrentDataAsMain() async {
    await _clearProtectionIfNeeded();
    if (dataWriteProtected) return false;
    _commit();
    return true;
  }

  /// مزامنة كل الإعدادات مع الطبقة الأصلية (إشعارات/جدولة/قارئ/آية فتح).
  /// بتعيد المحاولة لو المستخدم عدّل حاجة أثناء المزامنة عشان ما تكتبش
  /// فوق إعدادات أحدث منها.
  Future<void> applyNativeSettings() async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final rev = _settingsRevision;
      await _applyNativeOnce();
      if (_settingsRevision == rev) return;
    }
    await _applyNativeOnce();
  }

  Future<void> _applyNativeOnce() async {
    await NotificationService.setAyahIndex(ayahIndex % totalAyahs);
    await NotificationService.setQuietHours(quietHours);
    await NotificationService.setQuietWindow(quietStartHour, quietEndHour);
    await NotificationService.setSalawatVoiceMode(salawatVoiceMode);
    await NotificationService.setSalawatLoud(salawatLoud);
    await NotificationService.setReciter(reciter);
    await NotificationService.setKahfReminder(fridayKahf);
    await NotificationService.setAdhkarReminder(adhkarReminder);
    await NotificationService.setSalawat(
      salawatInterval > 0,
      salawatInterval > 0 ? salawatInterval : salawatLastInterval,
    );
    await NotificationService.schedulePrayers(
      enabled: azanEnabled,
      area: prayerArea,
      preAlertMinutes: effectivePreAlertMinutes,
    );
    await NotificationService.setAyahUnlock(ayahOnUnlock);
    await NotificationService.setAdhanVibration(
      adhanVibration,
      adhanVibrationDuration,
    );
  }

  /// حذف كل البيانات بقرار صريح. الترتيب المتزامن مهم: إنهاء الحماية
  /// ثم تصفير الحالة وإشعار الواجهة ثم مسح تقدّم آية الفتح الأصلي
  /// بالكامل ثم مزامنة التذكيرات/الخدمة على الافتراضي ثم الحفظ —
  /// عشان مفيش خطوة قديمة ترجع تكتب فوق اللي بعدها.
  Future<void> resetAll() async {
    if (dataWriteProtected) await _clearProtectionIfNeeded();
    _resetToDefaults();
    _settingsRevision++;
    notifyListeners();
    await NotificationService.clearAyahPrefs();
    await applyNativeSettings();
    await _persist();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope غير موجود فوق الشجرة');
    return scope!.notifier!;
  }
}

const _weekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

const _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String todayLabel(DateTime now) {
  final weekday = _weekdays[(now.weekday - 1).clamp(0, 6)];
  final month = _months[(now.month - 1).clamp(0, 11)];
  return '$weekday · ${arabicDigits('${now.day}')} $month';
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'قيام الليل';
  if (h < 12) return 'صباح النور';
  if (h < 16) return 'طاب نهارك';
  if (h < 19) return 'مساء النور';
  return 'طاب مساؤك';
}
