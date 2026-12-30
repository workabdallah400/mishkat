# البناء والإصدار — مِشكاة (أندرويد فقط)

> آخر تحديث: ٢٠٢٦-١٢-٣٠ · الإصدار الحالي `1.0.9+10`

## قاعدة الإصدارات

- اسم الإصدار الأساسي ثابت `1.0.0`؛ البادئة `1.0.x` تزيد مع دفعات التغيير.
- `versionCode` (`+N`) يزيد **واحدًا لكل دفعة** ولا يُعاد استخدامه أبدًا —
  Play يرفض أي AAB برقم سبق رفعه.
- الرقم في `pubspec.yaml` فقط؛ `android/app/build.gradle.kts` يقرأه من
  `flutter.versionCode` / `flutter.versionName` بلا تعديل يدوي.
- تاج GitHub Release لازم يكون `vX.Y.Z+N` بنفس `versionName` و`versionCode`
  الحقيقيين للـAPK. التاجات القديمة `vX.Y.Z` تُقارن بالاسم فقط (فمش بتسبب
  إعادة تنزيل لنفس النسخة).

## تحذير: المسار العربي يكسر البناء

المستودع في `E:\ديني`. المسار غير اللاتيني بيكسر:

- `gradlew.bat` (لا يجد `org.gradle.wrapper.GradleWrapperMain`)،
- مهام Gradle التي تمرّر مسارات لـDart (`NoSuchFileException` / NPE في
  `compileFlutterBuildDebug` و`bundleRelease` بسبب `\uXXXX` في
  `app.dill` و`dart2js`).

**الحل المعتمد:** البناء من نسخة عمل على مسار ASCII:

```powershell
robocopy "E:\ديني" "C:\mishkat_build" /MIR /XD build .git .dart_tool android\.gradle
cd C:\mishkat_build
```

لا تعدّل داخل `C:\mishkat_build` — هي مرآة تُعاد بالكامل من المستودع.

## البناء

`JAVA_HOME` لازم يشاور على JDK ١٧+ (نستخدم JBR المرفق بـAndroid Studio):

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
flutter test                     # لازم يبقى أخضر قبل أي بناء
flutter build appbundle --release
flutter build apk --release
```

المخرجات:

| الملف | الغرض |
|---|---|
| `build/app/outputs/bundle/release/app-release.aab` | الرفع لـPlay (Internal testing أولًا) |
| `build/app/outputs/flutter-apk/app-release.apk` | تثبيت يدوي للاختبار على جهاز |

تُنسخ النسخة النهائية إلى `dist/mishkat-<version>.{aab,apk}` للتوثيق.

## التحقق من التوقيع قبل الرفع

```powershell
& "E:\android-sdk\build-tools\36.0.0\apksigner.bat" verify --print-certs dist\mishkat-<version>.apk
```

لازم يطلع `CN=Mishkat` وبصمة SHA-256 تبدأ بـ`4361d9a0`. أي بصمة مختلفة
معناها إن مفتاح التوقيع اتغيّر — وقتها Play يرفض التحديث.

- `android/key.properties` و`*.jks` متجاهلان من git — لا يُرفعان أبدًا.
- الاحتفاظ بنسخة احتياطية من `key.properties` والـkeystore خارج الجهاز
  ضروري: فقدانهما يعني استحالة تحديث التطبيق.

## قبل كل رفع

1. `dart analyze lib test` ⇒ `No issues found!`
2. `flutter test` ⇒ الكل أخضر (الـgoldens تُحدَّث فقط للتغيير الواجهي المقصود).
2.5 `X:\android\gradlew.bat -p X:\android :app:testDebugUnitTest` ⇒ اختبارات Kotlin للمنطق الخفيف أخضر.
3. `versionCode` أكبر من آخر AAB مرفوع.
4. `dist/` فيه الملفان بالرقم الجديد.
5. مراجعة `git diff` للتغييرات — خصوصًا `AndroidManifest.xml`.
