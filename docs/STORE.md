# مواد المتجر — مِشكاة

> آخر تحديث: ٢٠٢٦-١٢-٢٧ · الإصدار: `1.0.4+5`

كل الملفات الجاهزة للرفع في مجلد `store/`:

| الملف | المقاس | الاستخدام في Play Console |
|---|---|---|
| `store/icon_512.png` | 512×512 PNG | App icon (إلزامي) |
| `store/feature_graphic_1024x500.png` | 1024×500 PNG | Feature graphic (إلزامي) |
| `store/screenshots/01_onboarding.png` … `08_settings.png` | 1080×1920 PNG (٩:١٦) | Phone screenshots — ٨ لقطات (المطلوب ٢–٨) |

اللقطات الثمانية: الترحيب · Today · مواقيت الصلاة · الصلاة على النبي · نور
(المصحف) · الختمة · الجامع · المزيد/الإعدادات.

## كيف تُولَّد

- **الأيقونة والـFeature Graphic** — سكربت Python (Pillow + arabic_reshaper + bidi)
  يعيد توليدهما من أيقونة التطبيق `mipmap-xxxhdpi/ic_launcher.png` وبخطوط
  التطبيق (`Amiri-Bold` و`IBMPlexSansArabic`) بنفس ألوان الثيم
  (`#0B1220` / `#E8B45A`). النص العربي يُشكَّل عبر `arabic_reshaper` + `bidi`.
- **اللقطات** — أداة Flutter حقيقية ترسم شاشات التطبيق نفسها (ليست صورًا
  مركّبة) بدقة 1080×1920 عبر:

  ```powershell
  flutter test tool/capture_store_screenshots_test.dart --update-goldens
  ```

  الأداة تحمّل نفس خطوط التطبيق، وتحمّل `assets/quran.json` داخل
  `tester.runAsync` عشان تظهر آية حقيقية في اللقطة بدل رسالة الخطأ.
  لا تُشغَّل ضمن `flutter test` العادي لأنها تحت `tool/` مش `test/`.

> بعد أي تغيير واجهي يؤثر على اللقطات: أعد تشغيل الأمر ثم راجع اللقطات يدويًا
> قبل الرفع.

## نصوص المتجر (جاهزة للنسخ)

- **الاسم:** مِشكاة
- **الوصف القصير (٨٠ حرفًا):** مواقيت الصلاة والمصحف والأذان والمساجد والأذكار — أوفلاين بلا إعلانات.
- **الوصف الكامل:** انظر `docs/PLAY-CONSOLE.md`.

## سياسة الخصوصية

- الصفحة: `site/privacy.html` (تُنشر تلقائيًا على GitHub Pages عبر
  `.github/workflows/pages.yml`).
- الرابط المتوقّع: `https://workabdallah400.github.io/mishkat/privacy.html`
- تُنشر من مجلد `site/` على فرع `main` — لا يُنشر أي ملف آخر من `docs/`
  (مستندات داخلية لا تصلح للنشر).
- **مطلوب مرة واحدة:** فعّل GitHub Pages من Settings ← Pages ← Source:
  **GitHub Actions**. توكن الـworkflow مش مسموح له ينشئ موقع Pages بنفسه
  (`Resource not accessible by integration`)، فبعد التفعيل بينشر الـworkflow
  تلقائيًا (أو شغّله يدويًا من Actions ← Deploy site ← Run workflow).

## قائمة رفع Play Console

1. App content → Privacy policy → الصق رابط صفحة الخصوصية أعلاه.
2. Store presence → Main store listing → ارفع الأيقونة والـFeature Graphic واللقطات.
3. Production / Testing → Upload `dist/mishkat-<version>.aab` (المُوقَّع `CN=Mishkat`).
4. راجع `docs/PLAY-CONSOLE.md` قبل كل نموذج (Data safety / Content rating / Target audience).

## ما تبقّى لأصوات «الصلاة على النبي»

ملفات `res/raw/salawat1-3.mp3` مصدرها غير موثَّق (انظر `assets/ATTRIBUTION.txt`
قسم ٤ج). قبل الرفع التجاري: وثّق المصدر والترخيص أو استبدلها بتسجيلات
مرخَّصة (CC0 / Public Domain) موثّقة بنفس تفصيل الأذان في القسم ٤ب.
