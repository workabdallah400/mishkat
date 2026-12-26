import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../hisn.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// «حصن المسلم» الكامل: ١٣٣ بابًا بأذكارها وأدعيتها، مع بحث وتصفّح
/// وعدّاد لكل ذكر. كل حاجة محمّلة من assets/hisn.json — أوفلاين بالكامل.
class HisnScreen extends StatefulWidget {
  const HisnScreen({super.key});

  @override
  State<HisnScreen> createState() => _HisnScreenState();
}

class _HisnScreenState extends State<HisnScreen> {
  HisnData? _data;
  bool _loading = true;
  String _query = '';
  int? _openCategory;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  // العدّادات محفوظة في الحالة (adhkarCounters) عشان ترجع بعد الخروج.
  static String _key(int cat, int idx) => 'hisn:$cat:$idx';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    Hisn.load().then((data) {
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    }).catchError((Object _) {
      if (!mounted) return;
      setState(() => _loading = false);
    });
  }

  // بنخزّن «المنجز» مش «المتبقي»: setAdhkarCounter بيشيل المفتاح عند
  // صفر والقراءة الافتراضية صفر، فالمتبقي صفر (ذكر مكتمل) كان هيتقرأ
  // كأنه لسه ما بدأش.
  int _doneFor(AppState state, int cat, int idx, HisnItem item) =>
      (state.adhkarCounters[_key(cat, idx)] ?? 0).clamp(0, item.count);

  int _leftFor(AppState state, int cat, int idx, HisnItem item) =>
      item.count - _doneFor(state, cat, idx, item);

  void _tap(AppState state, int cat, int idx, HisnItem item) {
    final done = _doneFor(state, cat, idx, item);
    if (done >= item.count) return;
    HapticFeedback.selectionClick();
    state.setAdhkarCounter(_key(cat, idx), done + 1);
  }

  void _resetCategory(AppState state, int cat, HisnCategory category) {
    for (var i = 0; i < category.items.length; i++) {
      // صفر بيشيل المفتاح — الذكر يرجع لعدده الكامل.
      state.setAdhkarCounter(_key(cat, i), 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final open = _openCategory;
    // الرجوع (زر الشاشة أو رجوع أندرويد) من باب مفتوح يرجّع لقائمة
    // الأبواب الأول، مش يخرج من شاشة الحصن كلها.
    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openCategory != null) {
          setState(() => _openCategory = null);
        }
      },
      child: GlassPage(
        title: open == null
            ? 'حصن المسلم'
            : (_data?.categories[open].name ?? ''),
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.gold),
              )
            : _data == null
            ? Center(
                child: Text('تعذّر تحميل الأذكار.', style: AppText.bodySoft),
              )
            : open == null
            ? _buildIndex(_data!)
            : _buildReader(state, _data!, open),
      ),
    );
  }

  Widget _buildIndex(HisnData data) {
    // بحث ضد الكاش المطبّع اللي اتبنى وقت التحميل — من غير تطبيع
    // كل النصوص مع كل حرف.
    final cats = <({int index, HisnCategory category})>[
      for (final i in data.searchCategories(_query))
        (index: i, category: data.categories[i]),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        GlassPanel(
          radius: 20,
          blur: 18,
          opacity: 0.055,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.source,
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.goldLight,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${arabicChapters(data.categories.length)} · '
                '${arabicAdhkar(data.itemCount)} ودعاءً · '
                '${data.review}',
                style: AppText.label.copyWith(
                  fontSize: 10,
                  height: 1.6,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _searchCtrl,
          // تأجيل قصير: البحث ضد كاش مطبّع، وبعد ما الكتابة تقف لحظة
          // مش مع كل حرف.
          onChanged: (value) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 250), () {
              if (mounted) setState(() => _query = value);
            });
          },
          style: AppText.body.copyWith(fontSize: 14),
          cursorColor: AppColors.gold,
          decoration: InputDecoration(
            hintText: 'ابحث في الأبواب أو الأذكار...',
            hintStyle: AppText.bodySoft.copyWith(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 20,
              color: AppColors.goldLight,
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (cats.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 30),
            child: Text(
              'مفيش نتائج لـ «${_query.trim()}»',
              textAlign: TextAlign.center,
              style: AppText.bodySoft,
            ),
          ),
        for (final entry in cats) ...[
          GlassPanel(
            radius: 20,
            blur: 18,
            opacity: 0.06,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => setState(() => _openCategory = entry.index),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    entry.category.name,
                    style: AppText.body.copyWith(fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  arabicDigits('${entry.category.items.length}'),
                  style: AppText.label.copyWith(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_left_rounded,
                  size: 18,
                  color: AppColors.goldLight,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildReader(AppState state, HisnData data, int cat) {
    final category = data.categories[cat];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        Row(
          children: [
            GlassChip(
              label: 'كل الأبواب',
              selected: false,
              onTap: () => setState(() => _openCategory = null),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => _resetCategory(state, cat, category),
              child: Text(
                'تصفير العدّادات',
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.emerald,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '${arabicAdhkar(category.items.length)} — اضغط على الذكر للعدّ',
          style: AppText.label.copyWith(
            fontSize: 10.5,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < category.items.length; i++) ...[
          _HisnCard(
            item: category.items[i],
            left: _leftFor(state, cat, i, category.items[i]),
            source: data.source,
            onTap: () => _tap(state, cat, i, category.items[i]),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _HisnCard extends StatelessWidget {
  final HisnItem item;
  final int left;
  final String source;
  final VoidCallback onTap;

  const _HisnCard({
    required this.item,
    required this.left,
    required this.source,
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
                  source,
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