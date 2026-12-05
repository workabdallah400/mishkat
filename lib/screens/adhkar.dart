import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../dhikr_data.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// شاشة الأذكار اليومية والمسبحة الإلكترونية والأدعية المختارة.
class AdhkarScreen extends StatefulWidget {
  final int initialTab;
  const AdhkarScreen({super.key, this.initialTab = 0});

  @override
  State<AdhkarScreen> createState() => _AdhkarScreenState();
}

class _AdhkarScreenState extends State<AdhkarScreen> {
  late int _section = widget.initialTab; // 0: الأذكار, 1: المسبحة, 2: الأدعية
  int _dhikrCategory =
      0; // 0: الصباح, 1: المساء, 2: بعد الصلاة, 3: النوم, 4: الاستيقاظ
  final Map<String, int> _remaining = {};
  int _tasbihPhraseIndex = 0;
  int _tasbihCycle = 0;

  List<DhikrItem> get _currentList => switch (_dhikrCategory) {
    0 => morningAdhkar,
    1 => eveningAdhkar,
    2 => afterPrayerAdhkar,
    3 => sleepAdhkar,
    _ => wakeAdhkar,
  };

  int _leftFor(int idx, DhikrItem item) =>
      _remaining['$_dhikrCategory:$idx'] ?? item.count;

  void _tapDhikr(int idx, DhikrItem item) {
    final left = _leftFor(idx, item);
    if (left <= 0) return;
    HapticFeedback.selectionClick();
    setState(() => _remaining['$_dhikrCategory:$idx'] = left - 1);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return GlassPage(
      title: 'الأذكار والمسبحة',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: GlassChip(
                    label: 'الأذكار',
                    selected: _section == 0,
                    onTap: () => setState(() => _section = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassChip(
                    label: 'المسبحة',
                    selected: _section == 1,
                    onTap: () => setState(() => _section = 1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassChip(
                    label: 'الأدعية',
                    selected: _section == 2,
                    onTap: () => setState(() => _section = 2),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_section) {
              0 => _buildAdhkar(),
              1 => _buildTasbih(state),
              _ => _buildDuas(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAdhkar() {
    final list = _currentList;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in const [
                (0, 'الصباح'),
                (1, 'المساء'),
                (2, 'بعد الصلاة'),
                (3, 'النوم'),
                (4, 'الاستيقاظ'),
              ]) ...[
                GlassChip(
                  label: cat.$2,
                  selected: _dhikrCategory == cat.$1,
                  onTap: () => setState(() => _dhikrCategory = cat.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < list.length; i++) ...[
          _DhikrCard(
            item: list[i],
            left: _leftFor(i, list[i]),
            onTap: () => _tapDhikr(i, list[i]),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildTasbih(AppState state) {
    final phrase = tasbihPhrases[_tasbihPhraseIndex];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < tasbihPhrases.length; i++)
                GlassChip(
                  label: tasbihPhrases[i],
                  selected: _tasbihPhraseIndex == i,
                  onTap: () => setState(() => _tasbihPhraseIndex = i),
                ),
            ],
          ),
          const Spacer(),
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _tasbihCycle = (_tasbihCycle + 1) % 34);
              state.addTasbih();
            },
            child: GlassPanel(
              radius: 120,
              blur: 24,
              opacity: 0.12,
              accent: AppColors.gold,
              padding: const EdgeInsets.all(34),
              child: SizedBox(
                width: 170,
                height: 170,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      arabicDigits('$_tasbihCycle'),
                      style: AppText.display.copyWith(
                        fontSize: 48,
                        color: AppColors.goldLight,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      phrase,
                      textAlign: TextAlign.center,
                      style: AppText.quran.copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'من ٣٣',
                      style: AppText.label.copyWith(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          GlassPanel(
            radius: 20,
            blur: 18,
            opacity: 0.06,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Text('إجمالي التسبيح:', style: AppText.bodySoft),
                const Spacer(),
                Text(
                  arabicDigits('${state.tasbihCount}'),
                  style: AppText.title.copyWith(
                    fontSize: 18,
                    color: AppColors.goldLight,
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => setState(() => _tasbihCycle = 0),
                  child: Text(
                    'تصفير الدورة',
                    style: AppText.label.copyWith(color: AppColors.emerald),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuas() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      itemCount: selectedDuas.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final d = selectedDuas[i];
        return GlassPanel(
          radius: 22,
          blur: 18,
          opacity: 0.06,
          padding: const EdgeInsets.all(16),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: d.text));
            if (context.mounted) {
              showGlassToast(context, 'تم نسخ الدعاء.');
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                d.text,
                style: AppText.quran.copyWith(fontSize: 20, height: 1.9),
              ),
              const SizedBox(height: 8),
              Text(
                d.source,
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.gold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DhikrCard extends StatelessWidget {
  final DhikrItem item;
  final int left;
  final VoidCallback onTap;

  const _DhikrCard({
    required this.item,
    required this.left,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final done = left <= 0;
    return GlassPanel(
      radius: 22,
      blur: 18,
      opacity: done ? 0.04 : 0.075,
      accent: done ? AppColors.emerald : AppColors.gold,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.text,
            style: AppText.quran.copyWith(
              fontSize: 19,
              height: 1.9,
              color: done ? AppColors.textMuted : AppColors.cream,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  item.source,
                  style: AppText.label.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: (done ? AppColors.emerald : AppColors.gold).withValues(
                    alpha: 0.18,
                  ),
                ),
                child: Text(
                  done ? 'تم' : arabicDigits('$left'),
                  style: AppText.title.copyWith(
                    fontSize: 13,
                    color: done ? AppColors.emerald : AppColors.goldLight,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
