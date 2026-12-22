import 'package:flutter/material.dart';

import '../notifications.dart';
import '../quran.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// فهرس السور الكامل (١١٤ سورة) + العلامات المرجعية وقراءة أي سورة كاملة.
class SurahsScreen extends StatefulWidget {
  const SurahsScreen({super.key});

  @override
  State<SurahsScreen> createState() => _SurahsScreenState();
}

class _SurahsScreenState extends State<SurahsScreen> {
  int _tab = 0; // 0: السور, 1: المحفوظات
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final quran = state.quran;
    if (quran == null) {
      return const GlassPage(
        title: 'المصحف والسور',
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return GlassPage(
      title: 'المصحف والسور',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: GlassChip(
                    label: 'السور (١١٤)',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassChip(
                    label:
                        'المحفوظات (${arabicDigits('${state.bookmarks.length}')})',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ),
              ],
            ),
          ),
          if (_tab == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _searchCtrl,
                style: AppText.body.copyWith(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم السورة...',
                  hintStyle: AppText.bodySoft.copyWith(fontSize: 13),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.goldLight,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
          Expanded(
            child: _tab == 0
                ? _buildSurahList(quran, state)
                : _buildBookmarks(quran, state),
          ),
        ],
      ),
    );
  }

  Widget _buildSurahList(Quran quran, AppState state) {
    final normalizedQuery = Quran.normalizeArabic(_query);
    // أسماء السور مطبّعة مرة واحدة في فهرس المصحف — مش مع كل حرف.
    final normalizedNames = quran.normalizedSurahNames;
    final items = <int>[
      for (var i = 0; i < quran.surahNames.length; i++)
        if (normalizedQuery.isEmpty ||
            normalizedNames[i].contains(normalizedQuery))
          i + 1,
    ];
    if (items.isEmpty) {
      return Center(
        child: Text(
          'مفيش سورة بالاسم ده — جرّب كلمة تانية.',
          textAlign: TextAlign.center,
          style: AppText.bodySoft.copyWith(fontSize: 13),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final surah = items[i];
        final name = quran.surahNames[surah - 1];
        final count = quran.surahLength(surah);
        return GlassPanel(
          radius: 18,
          blur: 0,
          opacity: 0.06,
          elevated: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _SurahReaderPage(surah: surah),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.gold.withValues(alpha: 0.14),
                ),
                child: Text(
                  arabicDigits('$surah'),
                  style: AppText.label.copyWith(color: AppColors.goldLight),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'سورة $name',
                  style: AppText.title.copyWith(fontSize: 16),
                ),
              ),
              Text(
                arabicAyat(count),
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBookmarks(Quran quran, AppState state) {
    if (state.bookmarks.isEmpty) {
      return Center(
        child: Text(
          'اضغط على أيقونة الحفظ في شاشة النور أو أثناء قراءة السور لحفظ أي آية هنا.',
          textAlign: TextAlign.center,
          style: AppText.bodySoft.copyWith(fontSize: 13),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      itemCount: state.bookmarks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final idx = state.bookmarks[i];
        final item = quran.at(idx);
        return GlassPanel(
          radius: 18,
          blur: 0,
          opacity: 0.06,
          elevated: false,
          padding: const EdgeInsets.all(14),
          onTap: () {
            state.jumpToAyah(idx);
            Navigator.pop(context);
            showGlassToast(context, 'تم الانتقال إلى ${item.reference}.');
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                item.text,
                style: AppText.quran.copyWith(fontSize: 19, height: 1.9),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    item.reference,
                    style: AppText.label.copyWith(
                      fontSize: 11,
                      color: AppColors.gold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.bookmark_remove_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => state.toggleBookmark(idx),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SurahReaderPage extends StatefulWidget {
  final int surah;
  const _SurahReaderPage({required this.surah});

  @override
  State<_SurahReaderPage> createState() => _SurahReaderPageState();
}

class _SurahReaderPageState extends State<_SurahReaderPage> {
  bool _downloaded = false;
  bool _downloading = false;
  bool _checked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checked) return;
    _checked = true;
    final state = AppScope.of(context);
    final count = state.quran?.surahLength(widget.surah) ?? 0;
    NotificationService.isSurahDownloaded(
      widget.surah,
      count,
      reciter: state.reciter,
    ).then((v) {
      if (mounted) setState(() => _downloaded = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final quran = state.quran!;
    final name = quran.surahNames[widget.surah - 1];
    final items = quran.surahAyat(widget.surah);

    return GlassPage(
      title: 'سورة $name',
      actions: [
        GlassIconButton(
          icon: _downloading
              ? Icons.downloading_rounded
              : _downloaded
              ? Icons.offline_pin_rounded
              : Icons.download_for_offline_outlined,
          tooltip: _downloaded
              ? 'محمّلة أوفلاين'
              : 'تحميل تلاوة السورة أوفلاين',
          onTap: _downloading || _downloaded
              ? () => showGlassToast(
                  context,
                  _downloaded
                      ? 'سورة $name محمّلة بالفعل وتعمل أوفلاين.'
                      : 'جاري تحميل السورة...',
                )
              : () async {
                  setState(() => _downloading = true);
                  showGlassToast(
                    context,
                    'جاري تحميل سورة $name للاستماع أوفلاين...',
                  );
                  final ok = await NotificationService.downloadSurahAudio(
                    widget.surah,
                    items.length,
                    reciter: state.reciter,
                  );
                  if (!mounted) return;
                  setState(() {
                    _downloading = false;
                    _downloaded = ok;
                  });
                  if (context.mounted) {
                    showGlassToast(
                      context,
                      ok
                          ? 'تم تحميل سورة $name — تعمل الآن أوفلاين.'
                          : 'تعذّر التحميل — تأكد من الاتصال بالإنترنت.',
                    );
                  }
                },
        ),
        const SizedBox(width: 8),
        GlassIconButton(
          icon: Icons.play_circle_outline_rounded,
          tooltip: 'ابدأ الختمة من هنا',
          onTap: () {
            if (items.isNotEmpty) {
              state.jumpToAyah(items.first.index, updateDone: true);
              showGlassToast(
                context,
                'تم ضبط موضع الختمة على بداية سورة $name.',
              );
            }
          },
        ),
      ],
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        itemCount: items.length,
        separatorBuilder: (_, _) =>
            Divider(height: 18, color: Colors.white.withValues(alpha: 0.06)),
        itemBuilder: (context, i) {
          final entry = items[i];
          final marked = state.isBookmarked(entry.index);
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onLongPress: () {
              state.toggleBookmark(entry.index);
              showGlassToast(
                context,
                marked ? 'تمت إزالة العلامة.' : 'تم حفظ الآية في المحفوظات.',
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${entry.ayah.text} ﴿${arabicDigits('${entry.ayah.ayah}')}﴾',
                      style: AppText.quran.copyWith(fontSize: 22, height: 2.0),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      marked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 19,
                      color: marked ? AppColors.gold : AppColors.textMuted,
                    ),
                    onPressed: () => state.toggleBookmark(entry.index),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
