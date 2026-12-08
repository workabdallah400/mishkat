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
    this.onlineMap = true,
    Map<String, dynamic>? saved,
  }) {
    if (saved != null) _restore(saved);
  }

  final Quran? quran;
  MosqueIndex? mosques;

  static const int totalAyahs = 6236;

  int ayahIndex = 0;
  int ayahsDone = 0;
  int salawatCount = 0;
  int tasbihCount = 0;
  int todayAyahs = 0;
  int todayLetters = 0;
  int weekAyahs = 0;
  int totalLetters = 0;
  String _statsDay = '';
  String _statsWeek = '';
  String reciter = 'Alafasy_128kbps';
  int salawatInterval = 5;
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
  bool preAlert = true;
  bool glassMotion = true;
  bool paperMode = false;
  bool onLightScreen = true;
  double textScale = 1.0;
  int khatmaDays = 30;
  bool onboarded = false;
  bool permissionsAsked = false;
  final List<int> bookmarks = [];

  /// اسم المحافظة المختارة يدويًا للمواقيت؛ null ⇒ أقرب محافظة للموقع (في الذاكرة).
  String? prayerAreaName;
  final Set<String> completedPrayers = {};

  void _restore(Map<String, dynamic> saved) {
    int asInt(String key, int fallback) =>
        (saved[key] as num?)?.toInt() ?? fallback;
    bool asBool(String key, bool fallback) => saved[key] as bool? ?? fallback;
    double asDouble(String key, double fallback) =>
        (saved[key] as num?)?.toDouble() ?? fallback;

    ayahIndex = asInt('ayahIndex', ayahIndex);
    ayahsDone = asInt('ayahsDone', ayahsDone);
    salawatCount = asInt('salawatCount', salawatCount);
    tasbihCount = asInt('tasbihCount', tasbihCount);
    todayAyahs = asInt('todayAyahs', todayAyahs);
    todayLetters = asInt('todayLetters', todayLetters);
    weekAyahs = asInt('weekAyahs', weekAyahs);
    totalLetters = asInt('totalLetters', totalLetters);
    _statsDay = (saved['statsDay'] as String?) ?? '';
    _statsWeek = (saved['statsWeek'] as String?) ?? '';
    final savedReciter = saved['reciter'];
    if (savedReciter is String && savedReciter.isNotEmpty) {
      reciter = savedReciter;
    }
    _ensureStatsPeriod();
    salawatInterval = asInt('salawatInterval', salawatInterval);
    quietHours = asBool('quietHours', quietHours);
    quietStartHour = asInt('quietStartHour', quietStartHour).clamp(0, 23);
    quietEndHour = asInt('quietEndHour', quietEndHour).clamp(0, 23);
    final savedVoice = saved['salawatVoiceMode'];
    if (savedVoice is String &&
        const ['rotate', '1', '2', '3'].contains(savedVoice)) {
      salawatVoiceMode = savedVoice;
    }
    azanEnabled = asBool('azanEnabled', azanEnabled);
    fridayKahf = asBool('fridayKahf', fridayKahf);
    adhkarReminder = asBool('adhkarReminder', adhkarReminder);
    final savedBookmarks = saved['bookmarks'];
    if (savedBookmarks is List) {
      bookmarks
        ..clear()
        ..addAll(savedBookmarks.whereType<num>().map((e) => e.toInt()));
    }
    ayahOnUnlock = asBool('ayahOnUnlock', ayahOnUnlock);
    salawatLoud = asBool('salawatLoud', salawatLoud);
    final savedArea = saved['prayerAreaName'];
    prayerAreaName = savedArea is String && savedArea.isNotEmpty
        ? savedArea
        : null;
    onlineMap = asBool('onlineMap', onlineMap);
    preAlert = asBool('preAlert', preAlert);
    glassMotion = asBool('glassMotion', glassMotion);
    paperMode = asBool('paperMode', paperMode);
    onLightScreen = asBool('onLightScreen', onLightScreen);
    textScale = asDouble('textScale', textScale);
    khatmaDays = asInt('khatmaDays', khatmaDays).clamp(1, 3650);
    onboarded = asBool('onboarded', onboarded);
    permissionsAsked = asBool('permissionsAsked', permissionsAsked);
    final prayers = saved['completedPrayers'];
    if (prayers is List) {
      completedPrayers
        ..clear()
        ..addAll(prayers.whereType<String>());
    }
  }

  Map<String, dynamic> toJson() => {
    'ayahIndex': ayahIndex,
    'ayahsDone': ayahsDone,
    'salawatCount': salawatCount,
    'tasbihCount': tasbihCount,
    'todayAyahs': todayAyahs,
    'todayLetters': todayLetters,
    'weekAyahs': weekAyahs,
    'totalLetters': totalLetters,
    'statsDay': _statsDay,
    'statsWeek': _statsWeek,
    'reciter': reciter,
    'salawatInterval': salawatInterval,
    'quietHours': quietHours,
    'quietStartHour': quietStartHour,
    'quietEndHour': quietEndHour,
    'salawatVoiceMode': salawatVoiceMode,
    'azanEnabled': azanEnabled,
    'fridayKahf': fridayKahf,
    'adhkarReminder': adhkarReminder,
    'bookmarks': bookmarks,
    'ayahOnUnlock': ayahOnUnlock,
    'salawatLoud': salawatLoud,
    'prayerAreaName': prayerAreaName,
    'onlineMap': onlineMap,
    'preAlert': preAlert,
    'glassMotion': glassMotion,
    'paperMode': paperMode,
    'onLightScreen': onLightScreen,
    'textScale': textScale,
    'khatmaDays': khatmaDays,
    'onboarded': onboarded,
    'permissionsAsked': permissionsAsked,
    'completedPrayers': completedPrayers.toList(),
  };

  void _commit() {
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
  int get dayNumber => (ayahsDone / dailyTarget).floor() + 1;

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
      preAlert: preAlert,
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
        NotificationService.schedulePrayers(
          enabled: azanEnabled,
          area: prayerArea,
          preAlert: preAlert,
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
    final dayOfYear = d.difference(DateTime(d.year, 1, 1)).inDays;
    final week = (dayOfYear / 7).floor();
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
    final letters = _lettersOf(ayahIndex, 1);
    ayahIndex = (ayahIndex + 1) % totalAyahs;
    ayahsDone = (ayahsDone + 1).clamp(0, totalAyahs);
    _recordReading(1, letters);
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void previousAyah() {
    ayahIndex = (ayahIndex - 1 + totalAyahs) % totalAyahs;
    if (ayahsDone > 0) ayahsDone--;
    if (todayAyahs > 0) todayAyahs--;
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void nextAyah() {
    ayahIndex = (ayahIndex + 1) % totalAyahs;
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void completeDaily() {
    final step = dailyTarget;
    final letters = _lettersOf(ayahIndex, step);
    ayahIndex = (ayahIndex + step) % totalAyahs;
    ayahsDone = (ayahsDone + step).clamp(0, totalAyahs);
    _recordReading(step, letters);
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  /// مزامنة موضع الآية والتقدّم مع خدمة آية الفتح في Android (موجب أو سالب).
  Future<void> syncAyahFromNative() async {
    final res = await NotificationService.takeAyahAdvances();
    if (res == null) return;
    if (res.advances != 0) {
      final oldIdx = ayahIndex;
      ayahIndex = res.index % totalAyahs;
      ayahsDone = (ayahsDone + res.advances).clamp(0, totalAyahs);
      if (res.advances > 0) {
        _recordReading(res.advances, _lettersOf(oldIdx, res.advances));
      }
      _commit();
    } else if (res.index != (ayahIndex % totalAyahs)) {
      await NotificationService.setAyahIndex(ayahIndex % totalAyahs);
    }
  }

  void addSalawat() {
    salawatCount++;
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
    salawatInterval = minutes;
    NotificationService.setSalawat(minutes > 0, minutes > 0 ? minutes : 5);
    _commit();
  }

  void togglePrayer(String name) {
    if (!completedPrayers.remove(name)) completedPrayers.add(name);
    _commit();
  }

  void setDays(int days) {
    khatmaDays = days.clamp(1, 3650);
    _commit();
  }

  void setTextScale(double value) {
    textScale = value;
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
    }
    NotificationService.setAyahIndex(ayahIndex);
    _commit();
  }

  void toggleAzan(bool value) {
    azanEnabled = value;
    NotificationService.schedulePrayers(
      enabled: value,
      area: prayerArea,
      preAlert: preAlert,
    );
    _commit();
  }

  void toggleSalawatLoud(bool value) {
    salawatLoud = value;
    NotificationService.setSalawatLoud(value);
    _commit();
  }

  void togglePreAlert(bool value) {
    preAlert = value;
    NotificationService.schedulePrayers(
      enabled: azanEnabled,
      area: prayerArea,
      preAlert: value,
    );
    _commit();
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

  void restoreFromJson(Map<String, dynamic> map) {
    _restore(map);
    NotificationService.setAyahIndex(ayahIndex % totalAyahs);
    NotificationService.setQuietHours(quietHours);
    NotificationService.setQuietWindow(quietStartHour, quietEndHour);
    NotificationService.setSalawatVoiceMode(salawatVoiceMode);
    NotificationService.setSalawatLoud(salawatLoud);
    NotificationService.setSalawat(
      salawatInterval > 0,
      salawatInterval > 0 ? salawatInterval : 5,
    );
    NotificationService.schedulePrayers(
      enabled: azanEnabled,
      area: prayerArea,
      preAlert: preAlert,
    );
    NotificationService.setAyahUnlock(ayahOnUnlock);
    _commit();
  }

  void resetAll() {
    ayahIndex = 0;
    ayahsDone = 0;
    salawatCount = 0;
    tasbihCount = 0;
    todayAyahs = 0;
    todayLetters = 0;
    weekAyahs = 0;
    totalLetters = 0;
    reciter = 'Alafasy_128kbps';
    bookmarks.clear();
    salawatInterval = 5;
    quietHours = true;
    quietStartHour = 23;
    quietEndHour = 6;
    salawatVoiceMode = 'rotate';
    azanEnabled = true;
    fridayKahf = true;
    adhkarReminder = true;
    ayahOnUnlock = true;
    salawatLoud = true;
    onlineMap = true;
    preAlert = true;
    glassMotion = true;
    paperMode = false;
    onLightScreen = true;
    textScale = 1.0;
    khatmaDays = 30;
    prayerAreaName = null;
    completedPrayers.clear();
    onboarded = false;
    permissionsAsked = false;
    NotificationService.setSalawat(true, 5);
    NotificationService.setQuietHours(true);
    NotificationService.setQuietWindow(23, 6);
    NotificationService.setSalawatVoiceMode('rotate');
    NotificationService.setSalawatLoud(true);
    NotificationService.schedulePrayers(
      enabled: true,
      area: prayerArea,
      preAlert: true,
    );
    // نمسح تقدّم آية الفتح المخزَّن بالكامل، وبعدها نرجع الخدمة لحالتها
    // الافتراضية (مفعّلة) عشان تتوافق مع ayahOnUnlock = true.
    NotificationService.clearAyahPrefs();
    NotificationService.setAyahUnlock(true);
    _commit();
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
