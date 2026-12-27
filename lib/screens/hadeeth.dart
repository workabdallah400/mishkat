import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../hadeeth.dart';
import '../state.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// رقم عربي بفواصل آلاف (مثل ٣٬٥٨٢).
String _number(int n) {
  final digits = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) buf.write('٬');
    buf.write(digits[i]);
  }
  return arabicDigits(buf.toString());
}

/// صياغة عدّ الأحاديث: «حديث واحد» · «حديثان» · «٣ أحاديث» · «٣٬٥٨٢ حديثًا».
String _hadeethCount(int n) => arabicCount(
  n,
  one: 'حديث واحد',
  two: 'حديثان',
  few: 'أحاديث',
  many: 'حديثًا',
);

/// أول سطر من الدرجة — للعرض المختصر في القوائم.
String _shortGrade(String grade) {
  for (final line in grade.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return '—';
}

/// شارة الدرجة المختصرة.
class _GradeBadge extends StatelessWidget {
  final String label;
  const _GradeBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 150),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        color: AppColors.emerald.withValues(alpha: 0.15),
        border: Border.all(
          color: AppColors.emerald.withValues(alpha: 0.30),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.label.copyWith(
          fontSize: 10.5,
          color: AppColors.emerald,
        ),
      ),
    );
  }
}

/// شاشة قسم «الأحاديث النبوية»: العدد، البحث، كل الأحاديث، المحفوظة،
/// والتصنيفات الرئيسية السبع. البيانات تُحمّل أول مرة عند فتح القسم فقط.
class HadeethScreen extends StatefulWidget {
  const HadeethScreen({super.key});

  @override
  State<HadeethScreen> createState() => _HadeethScreenState();
}

class _HadeethScreenState extends State<HadeethScreen> {
  HadeethData? _data;
  bool _loading = true;
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _load() {
    setState(() => _loading = true);
    Hadeeth.load().then((data) {
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    }).catchError((Object _) {
      if (!mounted) return;
      setState(() {
        _data = null;
        _loading = false;
      });
    });
  }

  void _openCategory(HadeethData data, int categoryId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HadeethCategoryScreen(data: data, categoryId: categoryId),
      ),
    );
  }

  void _openList(HadeethData data, HadeethListKind kind) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HadeethListScreen(data: data, kind: kind),
      ),
    );
  }

  void _openReader(HadeethData data, List<int> order, int position) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            HadeethReaderScreen(data: data, order: order, position: position),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return GlassPage(
      title: 'الأحاديث النبوية',
      child: _loading
          ? const _LoadingView()
          : data == null
          ? _ErrorView(onRetry: _load)
          : _buildBody(data),
    );
  }

  Widget _buildBody(HadeethData data) {
    final state = AppScope.of(context);
    final query = _query.trim();
    final results = query.isEmpty ? const <int>[] : data.search(query);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: GlassPanel(
            radius: 20,
            blur: 18,
            opacity: 0.055,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المصدر: ${data.source}',
                  style: AppText.label.copyWith(
                    fontSize: 11,
                    color: AppColors.goldLight,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_hadeethCount(data.count)} · '
                  '${_number(data.categoryCount)} تصنيفًا · '
                  'تُعرض النصوص كما وردت في الموسوعة.',
                  style: AppText.label.copyWith(
                    fontSize: 10,
                    height: 1.6,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: TextField(
            controller: _searchCtrl,
            // تأجيل قصير: البحث بيشتغل بعد ما الكتابة تقف لحظة، مش مع كل
            // حرف — ونفس النتائج.
            onChanged: (value) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 250), () {
                if (mounted) setState(() => _query = value);
              });
            },
            style: AppText.body.copyWith(fontSize: 14),
            cursorColor: AppColors.gold,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'ابحث في العنوان أو النص أو الشرح...',
              hintStyle: AppText.bodySoft.copyWith(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: AppColors.goldLight,
              ),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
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
        ),
        if (query.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    results.isEmpty
                        ? 'مفيش نتائج لـ «$query»'
                        : 'نتائج البحث عن «$query»: ${_number(results.length)}',
                    style: AppText.label.copyWith(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        'جرّب كلمة أقل أو صيغة مختلفة — البحث بيتجاهل التشكيل '
                        'واختلاف الهمزات والتاء المربوطة.',
                        textAlign: TextAlign.center,
                        style: AppText.bodySoft.copyWith(fontSize: 13),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final idx = results[i];
                      return _HadeethCard(
                        entry: data.hadeeths[idx],
                        saved: state.isHadeethSaved(data.hadeeths[idx].id),
                        onTap: () => _openReader(data, results, i),
                      );
                    },
                  ),
          ),
        ] else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              children: [
                _IndexTile(
                  icon: Icons.menu_book_rounded,
                  title: 'كل الأحاديث',
                  subtitle: _hadeethCount(data.count),
                  onTap: () => _openList(data, HadeethListKind.all),
                ),
                const SizedBox(height: 8),
                _IndexTile(
                  icon: Icons.bookmarks_outlined,
                  title: 'المحفوظة',
                  subtitle: state.savedHadeeths.isEmpty
                      ? 'لسه مفيش أحاديث محفوظة'
                      : _hadeethCount(state.savedHadeeths.length),
                  accent: AppColors.goldLight,
                  onTap: () => _openList(data, HadeethListKind.saved),
                ),
                const SizedBox(height: 18),
                SectionTitle(
                  title: 'التصنيفات',
                  action: '${_number(data.categoryCount)} تصنيفًا',
                ),
                for (final id in data.rootCategoryIds)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _IndexTile(
                      icon: Icons.folder_outlined,
                      title: data.categoryById[id]?.title ?? '',
                      subtitle: _hadeethCount(data.categoryById[id]?.count ?? 0),
                      accent: AppColors.emerald,
                      onTap: () => _openCategory(data, id),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  'المصدر: موسوعة الأحاديث النبوية HadeethEnc.com — '
                  'النصوص والشرح والفوائد كما وردت دون تعديل.',
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(
                    fontSize: 10,
                    height: 1.7,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.gold),
          const SizedBox(height: 16),
          Text(
            'جارٍ تحميل الأحاديث النبوية...',
            style: AppText.bodySoft.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorView({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'تعذّر تحميل بيانات الأحاديث.',
              textAlign: TextAlign.center,
              style: AppText.bodySoft.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 16),
            GlassButton(
              label: 'إعادة المحاولة',
              icon: Icons.refresh_rounded,
              primary: false,
              onTap: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class _IndexTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Color accent;

  const _IndexTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent = AppColors.gold,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 20,
      blur: 0,
      opacity: 0.06,
      elevated: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.15),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.body.copyWith(fontSize: 14.5)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (onTap != null)
            const Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: AppColors.goldLight,
            ),
        ],
      ),
    );
  }
}

/// بطاقة حديث في القوائم: العنوان + الدرجة + التخريج المختصر + شارة الحفظ.
class _HadeethCard extends StatelessWidget {
  final HadeethEntry entry;
  final bool saved;
  final VoidCallback onTap;

  const _HadeethCard({
    required this.entry,
    required this.saved,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 20,
      blur: 0,
      opacity: 0.06,
      elevated: false,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(fontSize: 14.5, height: 1.6),
                ),
              ),
              if (saved) ...[
                const SizedBox(width: 8),
                const Icon(
                  Icons.bookmark_rounded,
                  size: 17,
                  color: AppColors.goldLight,
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _GradeBadge(label: _shortGrade(entry.grade)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.attribution.replaceAll('\n', ' ').trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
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

/// أنواع قوائم الأحاديث: كل الأحاديث · المحفوظة · تصنيف.
enum HadeethListKind { all, saved, category }

/// شاشة قائمة أحاديث كسولة (كل الأحاديث أو المحفوظة أو تصنيف).
class HadeethListScreen extends StatelessWidget {
  final HadeethData data;
  final HadeethListKind kind;
  final int? categoryId;

  const HadeethListScreen({
    super.key,
    required this.data,
    required this.kind,
    this.categoryId,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    List<int> indices;
    String title;
    String emptyMessage;

    switch (kind) {
      case HadeethListKind.all:
        indices = List<int>.generate(data.count, (i) => i);
        title = 'كل الأحاديث';
        emptyMessage = 'مفيش أحاديث.';
      case HadeethListKind.saved:
        indices = <int>[
          for (final id in state.savedHadeeths)
            if (data.hadeethIndexById[id] != null) data.hadeethIndexById[id]!,
        ];
        title = 'المحفوظة';
        emptyMessage =
            'لسه مفيش أحاديث محفوظة — اضغط أيقونة الحفظ في صفحة أي حديث '
            'عشان تلاقيه هنا.';
      case HadeethListKind.category:
        final id = categoryId;
        indices = id == null
            ? const <int>[]
            : (data.hadeethIndicesInCategory(id) ?? const <int>[]);
        title = id == null ? 'التصنيف' : (data.categoryById[id]?.title ?? '');
        emptyMessage = 'مفيش أحاديث في التصنيف ده.';
    }

    return GlassPage(
      title: title,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _hadeethCount(indices.length),
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          Expanded(
            child: indices.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        style: AppText.bodySoft.copyWith(fontSize: 13),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    itemCount: indices.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final entry = data.hadeeths[indices[i]];
                      return _HadeethCard(
                        entry: entry,
                        saved: state.isHadeethSaved(entry.id),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => HadeethReaderScreen(
                              data: data,
                              order: indices,
                              position: i,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// شاشة تصنيف: المسار واضح، الفرعيات، وأحاديث التصنيف شاملة الفرعيات
/// بلا تكرار. الرجوع مستوى بمستوى (زر الرجوع أو رجوع النظام).
class HadeethCategoryScreen extends StatefulWidget {
  final HadeethData data;
  final int categoryId;

  const HadeethCategoryScreen({
    super.key,
    required this.data,
    required this.categoryId,
  });

  @override
  State<HadeethCategoryScreen> createState() => _HadeethCategoryScreenState();
}

class _HadeethCategoryScreenState extends State<HadeethCategoryScreen> {
  late List<int> _path;

  @override
  void initState() {
    super.initState();
    final path = widget.data.pathToCategory(widget.categoryId);
    _path = path.isEmpty ? <int>[widget.categoryId] : path.toList();
  }

  void _backOneLevel() {
    if (_path.length > 1) {
      setState(() => _path = _path.sublist(0, _path.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final currentId = _path.last;
    final current = data.categoryById[currentId];
    final state = AppScope.of(context);

    return PopScope(
      canPop: _path.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backOneLevel();
      },
      child: GlassPage(
        title: current?.title ?? 'التصنيف',
        child: _buildContent(data, state, currentId),
      ),
    );
  }

  Widget _buildContent(HadeethData data, AppState state, int currentId) {
    final children = data.childrenOf(currentId);
    final indices = data.hadeethIndicesInCategory(currentId) ?? const <int>[];

    // خطة العناصر: رأس (مسار + عدد) ثم عنوان الفرعيات وفرعياتها ثم عنوان
    // الأحاديث وأحاديثها — تُبنى بكسل (ListView.builder) عشان القوائم الطويلة.
    final hasChildren = children.isNotEmpty;
    final hasHadeeths = indices.isNotEmpty;
    final childHeaderCount = hasChildren ? 1 : 0;
    final hadithHeaderCount = hasHadeeths ? 1 : 0;
    final total =
        1 +
        childHeaderCount +
        children.length +
        hadithHeaderCount +
        indices.length;
    final childrenStart = 1 + childHeaderCount;
    final hadithHeaderAt = childrenStart + children.length;
    final hadithStart = hadithHeaderAt + hadithHeaderCount;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      itemCount: total,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var level = 0; level < _path.length; level++)
                      GlassChip(
                        label: data.categoryById[_path[level]]?.title ?? '',
                        selected: level == _path.length - 1,
                        onTap: level == _path.length - 1
                            ? () {}
                            : () => setState(
                                () => _path = _path.sublist(0, level + 1),
                              ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                GlassPanel(
                  radius: 18,
                  blur: 0,
                  opacity: 0.05,
                  elevated: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_hadeethCount(indices.length)} في هذا التصنيف '
                          'شاملة التصنيفات الفرعية',
                          style: AppText.label.copyWith(
                            fontSize: 11,
                            height: 1.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (_path.length > 1)
                        TextButton(
                          onPressed: _backOneLevel,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.goldLight,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: const Size(48, 36),
                          ),
                          child: Text(
                            'مستوى أعلى',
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
            ),
          );
        }
        if (i < childrenStart) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: SectionTitle(title: 'التصنيفات الفرعية'),
          );
        }
        if (i < hadithHeaderAt) {
          final childId = children[i - childrenStart];
          final child = data.categoryById[childId];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _IndexTile(
              icon: Icons.folder_outlined,
              title: child?.title ?? '',
              subtitle: _hadeethCount(child?.count ?? 0),
              accent: AppColors.emerald,
              onTap: () => setState(() => _path = [..._path, childId]),
            ),
          );
        }
        if (i < hadithStart) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 6),
            child: SectionTitle(
              title: 'الأحاديث',
              action: _number(indices.length),
            ),
          );
        }
        final position = i - hadithStart;
        final entry = data.hadeeths[indices[position]];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _HadeethCard(
            entry: entry,
            saved: state.isHadeethSaved(entry.id),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HadeethReaderScreen(
                  data: data,
                  order: indices,
                  position: position,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// صفحة الحديث الكاملة: النص بخط أميري كبير، الدرجة والتخريج، المعنى
/// الإجمالي، الفوائد، معاني الكلمات، المراجع، التصنيفات، والحفظ/النسخ/
/// المشاركة، مع التنقل للسابق/التالي داخل القائمة المفتوح منها.
class HadeethReaderScreen extends StatefulWidget {
  final HadeethData data;

  /// فهارس الأحاديث في القائمة المفتوح منها الحديث (للسابق/التالي).
  final List<int> order;
  final int position;

  const HadeethReaderScreen({
    super.key,
    required this.data,
    required this.order,
    required this.position,
  });

  @override
  State<HadeethReaderScreen> createState() => _HadeethReaderScreenState();
}

class _HadeethReaderScreenState extends State<HadeethReaderScreen> {
  late int _position;

  @override
  void initState() {
    super.initState();
    _position = widget.position.clamp(0, widget.order.length - 1);
  }

  void _go(int delta) {
    final next = _position + delta;
    if (next < 0 || next >= widget.order.length) return;
    setState(() => _position = next);
  }

  Future<void> _copy(HadeethEntry entry) async {
    unawaited(HapticFeedback.selectionClick());
    await Clipboard.setData(ClipboardData(text: hadithShareText(entry)));
    if (!mounted) return;
    showGlassToast(context, 'تم نسخ الحديث مع الدرجة والتخريج ونسبة المصدر.');
  }

  Future<void> _share(HadeethEntry entry) async {
    final text = hadithShareText(entry);
    final opened = await Store.shareText(text, subject: entry.title);
    if (!mounted) return;
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showGlassToast(
      context,
      'تعذّر فتح المشاركة، لكن الحديث منسوخ في الحافظة.',
      icon: Icons.copy_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final state = AppScope.of(context);
    final order = widget.order;
    final entry = data.hadeeths[order[_position]];
    final saved = state.isHadeethSaved(entry.id);
    final categories = <HadeethCategory>[
      for (final id in entry.categories)
        if (data.categoryById[id] != null) data.categoryById[id]!,
    ];

    return GlassPage(
      title: 'الحديث',
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: [
                GlassPanel(
                  radius: 26,
                  blur: 20,
                  opacity: 0.075,
                  padding: const EdgeInsets.all(18),
                  sheen: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        entry.title,
                        style: AppText.title.copyWith(
                          fontSize: 18,
                          height: 1.6,
                          color: AppColors.goldLight,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (entry.hasIntro) ...[
                        Text(
                          entry.intro,
                          style: AppText.quran.copyWith(
                            fontSize: 19,
                            height: 1.9,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        entry.hasIntro ? entry.body : entry.text,
                        style: AppText.quran.copyWith(
                          fontSize: 27,
                          height: 1.95,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GlassButton(
                      label: saved ? 'محفوظ' : 'حفظ',
                      icon: saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        state.toggleSavedHadeeth(entry.id);
                      },
                    ),
                    GlassButton(
                      label: 'نسخ',
                      icon: Icons.copy_rounded,
                      primary: false,
                      onTap: () => _copy(entry),
                    ),
                    GlassButton(
                      label: 'مشاركة',
                      icon: Icons.share_rounded,
                      primary: false,
                      onTap: () => _share(entry),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GlassPanel(
                  radius: 20,
                  blur: 0,
                  opacity: 0.055,
                  elevated: false,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الدرجة',
                            style: AppText.label.copyWith(
                              fontSize: 11,
                              color: AppColors.goldLight,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.grade.trim(),
                              style: AppText.body.copyWith(
                                fontSize: 13.5,
                                height: 1.7,
                                color: AppColors.emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'التخريج',
                            style: AppText.label.copyWith(
                              fontSize: 11,
                              color: AppColors.goldLight,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.attribution.trim(),
                              style: AppText.body.copyWith(
                                fontSize: 13.5,
                                height: 1.7,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (categories.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionTitle(title: 'التصنيفات'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final category in categories)
                        GlassChip(
                          label: category.title,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => HadeethCategoryScreen(
                                data: data,
                                categoryId: category.id,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (entry.explanation.trim().isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'المعنى الإجمالي'),
                  GlassPanel(
                    radius: 20,
                    blur: 0,
                    opacity: 0.055,
                    elevated: false,
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      entry.explanation.trim(),
                      style: AppText.body.copyWith(fontSize: 15, height: 1.85),
                    ),
                  ),
                ],
                if (entry.hints.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'الفوائد'),
                  GlassPanel(
                    radius: 20,
                    blur: 0,
                    opacity: 0.055,
                    elevated: false,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.hints.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 16,
                              color: Colors.white.withValues(alpha: 0.06),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.gold.withValues(alpha: 0.15),
                                ),
                                child: Text(
                                  arabicDigits('${i + 1}'),
                                  style: AppText.label.copyWith(
                                    fontSize: 10,
                                    color: AppColors.goldLight,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  entry.hints[i].trim(),
                                  style: AppText.body.copyWith(
                                    fontSize: 14,
                                    height: 1.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (entry.words.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'معاني الكلمات'),
                  GlassPanel(
                    radius: 20,
                    blur: 0,
                    opacity: 0.055,
                    elevated: false,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < entry.words.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 16,
                              color: Colors.white.withValues(alpha: 0.06),
                            ),
                          if (entry.words[i].word.trim().isNotEmpty) ...[
                            Text(
                              entry.words[i].word.trim(),
                              style: AppText.title.copyWith(
                                fontSize: 14.5,
                                color: AppColors.goldLight,
                              ),
                            ),
                            const SizedBox(height: 3),
                          ],
                          Text(
                            entry.words[i].meaning.trim().isEmpty
                                ? '—'
                                : entry.words[i].meaning.trim(),
                            style: AppText.body.copyWith(
                              fontSize: 13.5,
                              height: 1.75,
                              color: entry.words[i].meaning.trim().isEmpty
                                  ? AppColors.textMuted
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (entry.reference.trim().isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const SectionTitle(title: 'المراجع'),
                  GlassPanel(
                    radius: 20,
                    blur: 0,
                    opacity: 0.055,
                    elevated: false,
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      entry.reference.trim(),
                      style: AppText.bodySoft.copyWith(
                        fontSize: 12.5,
                        height: 1.75,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  'المصدر: موسوعة الأحاديث النبوية HadeethEnc.com — '
                  'النص كما ورد دون تعديل.',
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(
                    fontSize: 10,
                    height: 1.6,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _PrevNextBar(
            position: _position,
            total: order.length,
            onPrevious: _position > 0 ? () => _go(-1) : null,
            onNext: _position < order.length - 1 ? () => _go(1) : null,
          ),
        ],
      ),
    );
  }
}

class _PrevNextBar extends StatelessWidget {
  final int position;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const _PrevNextBar({
    required this.position,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: GlassButton(
              label: 'السابق',
              primary: false,
              onTap: onPrevious,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${_number(position + 1)} / ${_number(total)}',
              style: AppText.label.copyWith(
                fontSize: 11,
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: GlassButton(
              label: 'التالي',
              primary: false,
              onTap: onNext,
            ),
          ),
        ],
      ),
    );
  }
}
