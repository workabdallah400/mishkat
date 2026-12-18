import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../notifications.dart';
import '../theme.dart';
import '../widgets/aurora.dart';
import '../widgets/glass.dart';

/// بوابة الإشعارات — إلزامية على أندرويد، مفيش زر تخطي.
/// بترجّع حالة `areNotificationsEnabled()` وحالة كل قناة، وبتعيد الفحص
/// كل مرة التطبيق يرجع للمقدمة (بعد ما المستخدم يفعّل من الإعدادات).
///
/// قاعدة الأمان: **fail-open**. لو حالة الإشعارات مش معروفة (فشل الاتصال
/// بالقناة الأصلية أو تأخر الرد أكتر من ٣ ثوانٍ) التطبيق بيدخل عادي مع
/// بانر إعادة المحاولة — مش spinner أبدي.
class NotificationGate extends StatefulWidget {
  const NotificationGate({
    super.key,
    required this.child,
    this.androidOverride,
    this.statusLoader,
  });

  final Widget child;

  /// للاختبارات فقط: تثبيت أن المنصة أندرويد.
  @visibleForTesting
  final bool? androidOverride;

  /// للاختبارات فقط: تحميل حالة بديل عن قناة الإشعارات الأصلية.
  @visibleForTesting
  final Future<Map<String, dynamic>> Function()? statusLoader;

  @override
  State<NotificationGate> createState() => _NotificationGateState();
}

class _NotificationGateState extends State<NotificationGate>
    with WidgetsBindingObserver {
  static const _timeout = Duration(seconds: 3);

  bool _enabled = true;
  bool _checking = true;
  bool _unknown = false;

  /// أول فحص خلص (أو فشل) — بعده بنحدّث الحالة في مكانها بدون شاشة تحميل.
  bool _didFirstCheck = false;
  Map<String, dynamic> _status = const {};
  Timer? _guard;
  int _seq = 0;

  bool get _isAndroid => widget.androidOverride ?? Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    if (_isAndroid) {
      WidgetsBinding.instance.addObserver(this);
      _check();
    }
  }

  @override
  void dispose() {
    _guard?.cancel();
    if (_isAndroid) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (!_isAndroid) return;
    final seq = ++_seq;
    final first = !_didFirstCheck;
    _guard?.cancel();
    // لو القناة الأصلية ما ردّتش في ٣ ثوانٍ، ندخل التطبيق بدل ما نعلّق.
    _guard = Timer(_timeout, () {
      if (!mounted || seq != _seq || !_checking) return;
      setState(() {
        _checking = false;
        _didFirstCheck = true;
        _unknown = true;
        _enabled = true;
      });
    });
    // شاشة التحميل في أول فحص فقط. إعادة الفحص (عند العودة للتطبيق) بتحدّث
    // الحالة في مكانها — وchild بيفضل مركّب، فلا تضيع التبويبات/التمرير.
    if (first && !_checking) {
      setState(() {
        _checking = true;
        _unknown = false;
      });
    }
    Map<String, dynamic> status = const {};
    try {
      status = await (widget.statusLoader ?? NotificationService.status)();
    } catch (_) {
      status = const {};
    }
    if (!mounted || seq != _seq) return;
    _guard?.cancel();
    final known = status.containsKey('enabled');
    setState(() {
      _checking = false;
      _didFirstCheck = true;
      _unknown = !known;
      _status = status;
      _enabled = known ? status['enabled'] == true : true;
    });
  }

  Future<void> _request() async {
    await NotificationService.requestPermission();
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAndroid) return widget.child;
    if (!_didFirstCheck && _checking && !_unknown) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: AuroraBackground(
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          ),
        ),
      );
    }

    final body = _enabled ? widget.child : _gate();
    if (!_unknown) return body;
    return Stack(
      children: [
        body,
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: _UnknownBanner(onRetry: _check),
          ),
        ),
      ],
    );
  }

  Widget _gate() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            // الشاشات القصيرة (أو خط كبير) لازم تسكرول بدل ما تتقص.
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GlassPanel(
                        radius: 26,
                        blur: 28,
                        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.gold.withValues(alpha: 0.14),
                                border: Border.all(
                                  color: AppColors.gold.withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Icon(
                                Icons.notifications_active_rounded,
                                color: AppColors.goldLight,
                                size: 30,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'فعّل الإشعارات',
                              textAlign: TextAlign.center,
                              style: AppText.headline.copyWith(fontSize: 24),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'مِشكاة محتاج إذن الإشعارات عشان الأذان وتذكير الصلاة على النبي ﷺ يوصلك في وقتهم. '
                              'من غير الإذن التطبيق مش هيتابع.',
                              textAlign: TextAlign.center,
                              style: AppText.bodySoft.copyWith(height: 1.7),
                            ),
                            const SizedBox(height: 20),
                            _ChannelRows(status: _status),
                            const SizedBox(height: 22),
                            GlassButton(
                              label: 'السماح بالإشعارات',
                              icon: Icons.notifications_active_rounded,
                              expand: true,
                              onTap: _request,
                            ),
                            const SizedBox(height: 10),
                            GlassButton(
                              label: 'فتح إعدادات الإشعارات',
                              icon: Icons.settings_suggest_rounded,
                              primary: false,
                              expand: true,
                              onTap:
                                  NotificationService.openNotificationSettings,
                            ),
                            const SizedBox(height: 10),
                            GlassButton(
                              label: 'إعادة الفحص',
                              icon: Icons.refresh_rounded,
                              primary: false,
                              expand: true,
                              onTap: _check,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'بعد التفعيل ارجع للتطبيق — الفحص بيتكرر تلقائيًا.',
                              textAlign: TextAlign.center,
                              style: AppText.label.copyWith(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// بانر صغير بيظهر فوق التطبيق لما نكون دخلنا بـfail-open.
class _UnknownBanner extends StatelessWidget {
  const _UnknownBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onRetry,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xE62A2416),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.goldLight,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'تعذّر قراءة حالة الإشعارات — اضغط لإعادة المحاولة',
                    style: AppText.bodySoft.copyWith(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChannelRows extends StatelessWidget {
  const _ChannelRows({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    const channels = <({String id, String label})>[
      (id: 'azan', label: 'الأذان'),
      (id: 'salawat_voice', label: 'الصلاة على النبي'),
      (id: 'ayah', label: 'آية الفتح'),
      (id: 'adhan_fullscreen', label: 'الأذان — شاشة كاملة'),
    ];
    return Column(
      children: [
        for (final channel in channels) ...[
          _row(channel.label, _channelEnabled(status[channel.id])),
          if (channel != channels.last) const SizedBox(height: 8),
        ],
      ],
    );
  }

  bool _channelEnabled(Object? raw) {
    if (raw is! Map) return true;
    final importance = raw['importance'];
    return importance is int && importance > 0;
  }

  Widget _row(String label, bool on) {
    return Row(
      children: [
        Icon(
          on ? Icons.check_circle_rounded : Icons.error_outline_rounded,
          size: 17,
          color: on ? AppColors.emerald : AppColors.gold,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: AppText.bodySoft.copyWith(fontSize: 13.5)),
        ),
        Text(
          on ? 'مفعّلة' : 'مقفولة',
          style: AppText.label.copyWith(
            fontSize: 11.5,
            color: on ? AppColors.textMuted : AppColors.goldLight,
          ),
        ),
      ],
    );
  }
}
