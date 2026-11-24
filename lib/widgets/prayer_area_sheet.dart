import 'package:flutter/material.dart';

import '../data.dart';
import '../state.dart';
import '../theme.dart';
import 'glass.dart';

/// ورقة اختيار محافظة المواقيت — الاختيار اليدوي يُحفظ، و«تلقائي» يتبع
/// أقرب محافظة للموقع في الذاكرة فقط (بدون تخزين GPS).
Future<void> showPrayerAreaSheet(BuildContext context, AppState state) {
  final current = state.prayerArea.name;
  final manual = state.prayerAreaIsManual;

  return showGlassSheet<void>(
    context,
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.56,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مواقيت الصلاة حسب',
              style: AppText.title.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 4),
            Text(
              'اختر محافظة، أو سيبها تلقائي تتبع أقرب محافظة لموقعك.',
              style: AppText.bodySoft.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                GlassChip(
                  label: 'تلقائي (الأقرب لموقعي)',
                  selected: !manual,
                  onTap: () {
                    state.setPrayerArea(null);
                    Navigator.pop(context);
                  },
                ),
                for (final area in egyptAreas)
                  GlassChip(
                    label: area.name,
                    selected: manual && current == area.name,
                    onTap: () {
                      state.setPrayerArea(area.name);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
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
                    'الموقع يُستخدم لحظة الاختيار فقط، ولا يُخزَّن ولا يُرسَل.',
                    style: AppText.label.copyWith(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
