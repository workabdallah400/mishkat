import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../notifications.dart';
import '../theme.dart';
import 'glass.dart';

/// ورقة اختيار صوت الأذان — أصوات كاملة مرفقة داخل التطبيق (بدون إنترنت).
Future<void> showAdhanVoiceSheet(BuildContext context) {
  return showGlassSheet<void>(context, child: const _AdhanVoiceSheet());
}

class _AdhanVoiceSheet extends StatefulWidget {
  const _AdhanVoiceSheet();

  @override
  State<_AdhanVoiceSheet> createState() => _AdhanVoiceSheetState();
}

class _AdhanVoiceSheetState extends State<_AdhanVoiceSheet> {
  List<Map<String, dynamic>> _voices = const [];
  String _current = 'harak';
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    List<Map<String, dynamic>> voices = const [];
    var current = _current;
    try {
      voices = await NotificationService.adhanVoices().timeout(
        const Duration(seconds: 5),
      );
      current = await NotificationService.adhanVoice().timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {
      voices = const [];
    }
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _current = current;
      _loading = false;
      // الأصوات مرفقة جوه التطبيق — قائمة فاضية معناها فشل تحميل.
      _failed = voices.isEmpty;
    });
  }

  Future<void> _select(String id) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _current = id);
    await NotificationService.setAdhanVoice(id);
    if (!mounted) return;
    showGlassToast(context, 'صوت الأذان اتحفظ — هيشتغل في وقت الصلاة.');
  }

  Future<void> _preview(String id) async {
    unawaited(HapticFeedback.lightImpact());
    await NotificationService.testAdhanVoice(id);
    if (!mounted) return;
    showGlassToast(
      context,
      'الأذان شغّال دلوقتي — اسمعه، حتى لو الجهاز صامت.',
      icon: Icons.volume_up_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('صوت الأذان', style: AppText.title.copyWith(fontSize: 18)),
        const SizedBox(height: 4),
        Text(
          'اختار المؤذن اللي تحبه. كل الأصوات مرفقة جوه التطبيق وتشتغل أوفلاين.',
          style: AppText.bodySoft.copyWith(fontSize: 12),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 26),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          )
        else if (_failed) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'تعذّر تحميل أصوات الأذان — جرّب تاني.',
              textAlign: TextAlign.center,
              style: AppText.bodySoft.copyWith(fontSize: 13),
            ),
          ),
          GlassButton(
            label: 'إعادة المحاولة',
            icon: Icons.refresh_rounded,
            primary: false,
            expand: true,
            onTap: _load,
          ),
          const SizedBox(height: 8),
        ] else
          for (final voice in _voices) ...[
            _VoiceRow(
              id: (voice['id'] ?? '').toString(),
              title: (voice['title'] ?? '').toString(),
              reciter: (voice['reciter'] ?? '').toString(),
              note: (voice['note'] ?? '').toString(),
              selected: _current == (voice['id'] ?? '').toString(),
              onSelect: _select,
              onPreview: _preview,
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'التسجيلات بإذن أصحابها أو بترخيص يسمح بالتوزيع — التفاصيل في ملف الإسناد.',
                style: AppText.label.copyWith(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VoiceRow extends StatelessWidget {
  final String id;
  final String title;
  final String reciter;
  final String note;
  final bool selected;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onPreview;

  const _VoiceRow({
    required this.id,
    required this.title,
    required this.reciter,
    required this.note,
    required this.selected,
    required this.onSelect,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'صوت الأذان: $title — $reciter',
      child: InkWell(
        onTap: () => onSelect(id),
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected
                ? AppColors.gold.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.04),
            border: Border.all(
              color: selected
                  ? AppColors.goldLight.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.07),
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? AppColors.goldLight : AppColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.body.copyWith(fontSize: 14)),
                    const SizedBox(height: 1),
                    Text(
                      '$reciter · $note',
                      style: AppText.label.copyWith(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => onPreview(id),
                tooltip: 'اسمع',
                icon: const Icon(
                  Icons.play_circle_outline_rounded,
                  size: 26,
                  color: AppColors.goldLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
