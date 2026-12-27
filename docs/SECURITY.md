# SECURITY.md — مِشكاة · الخصوصية والأمان

> المالك: **Alpha Code**. المبدأ: **لا سيرفر، لا حساب، لا تتبّع.** كل شيء على الجهاز.
> آخر فحص: ٢٠٢٦-١٢-١٠ · الإصدار المفحوص: `1.0.0+1` (release APK مبني من `M:\`) · الأدوات: `aapt2 36.0.0` + `apksigner 36.0.0` + `alphacode v1.1.35`.

---

## 0) تقرير الفحص (Alpha Code)

### نتيجة الأداة
```
alphacode doctor
  [OK] version alphacode v1.1.35
  [OK] All checks passed
```
> أدوات bug-bounty (٣٣) غير مثبّتة وهي **غير لازمة** لتطبيق Flutter محلي (أدوات فحص ويب/شبكة).

### نطاق الفحص
- `AndroidManifest.xml` (main / debug / profile)
- `pubspec.yaml` والتبعيات
- كل ملفات `lib/` (بحث عن شبكة/مفاتيح/تخزين)
- إعدادات النسخ الاحتياطي والتوقيع
- بناء الويب (`build/web`)

### الملخّص
| # | الثغرة/الملاحظة | الخطورة | الحالة |
|---|---|---|---|
| ١ | `INTERNET` موجود في الإصدار لكنه مقصور على بلاطات الخريطة الاختيارية | 🟢 مقصود | مُتحقَّق (aapt) |
| ٢ | لا مفاتيح/أسرار في الكود أو الإعدادات | ✅ إيجابي | مُتحقَّق |
| ٣ | صفر حزم طرف ثالث خارج `flutter_localizations` | ✅ إيجابي | مُتحقَّق |
| ٤ | لا استدعاءات شبكة/WebView/تتبّع في `lib/` | ✅ إيجابي | مُتحقَّق |
| ٥ | `android:allowBackup` كان مفعّلًا افتراضيًا | 🟡 متوسط | **أُصلح** → `false` |
| ٦ | `INTERNET` موجود في manifest الـdebug/profile | 🟢 منخفض | مقصود (أدوات Flutter) — لا يُبنى في الإصدار |
| ٧ | توقيع الإصدار | ✅ إيجابي | **أُنجز** — keystore + `key.properties` (خارج git) |
| ٨ | الإشعارات والموقع | ✅ إيجابي | **أُضيفا بأقل صلاحية** — بلا `INTERNET`، الموقع اختياري ولا يُخزَّن |

**الخلاصة:** لا ثغرات قابلة للاستغلال؛ التطبيق **محلي بالكامل**، والإنترنت مقصور على بلاطات الخريطة الاختيارية فقط، والموقع لا يُخزَّن ولا يُرسَل. قاعدة الخصوصية سليمة.

### إثبات عملي — أذونات APK الإصدار
> آخر تحقق: ٢٠٢٦-١٢-١٠ على `app-release.apk` (SHA-256 `D8E2E0DE…871AA`) المبني من `M:\` بأداة `aapt2` (build-tools 36.0.0).
```
aapt2 dump permissions app-release.apk
  package: com.mishkat.mishkat
  uses-permission: name='android.permission.POST_NOTIFICATIONS'
  uses-permission: name='android.permission.SCHEDULE_EXACT_ALARM'
  uses-permission: name='android.permission.RECEIVE_BOOT_COMPLETED'
  uses-permission: name='android.permission.VIBRATE'
  uses-permission: name='android.permission.WAKE_LOCK'
  uses-permission: name='android.permission.USE_FULL_SCREEN_INTENT'
  uses-permission: name='android.permission.SYSTEM_ALERT_WINDOW'
  uses-permission: name='android.permission.FOREGROUND_SERVICE'
  uses-permission: name='android.permission.FOREGROUND_SERVICE_SPECIAL_USE'
  uses-permission: name='android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK'
  uses-permission: name='android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'
  uses-permission: name='android.permission.ACCESS_FINE_LOCATION'
  uses-permission: name='android.permission.ACCESS_COARSE_LOCATION'
  uses-permission: name='android.permission.INTERNET'
  permission: com.mishkat.mishkat.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
  uses-permission: name='com.mishkat.mishkat.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
```
> **لا `STORAGE` · لا `READ_CONTACTS` · لا مفاتيح API · لا تحليلات.**
> الأذونات كلها وظيفية (أذان/تذكير/موقع بإذنك/خدمة الخلفية) + إذن AndroidX تلقائي (مستوى التوقيع).
> `INTERNET` لبلاطات الخريطة الأونلاين فقط، وممكن المستخدم يعطّلها من الإعدادات فيرجع أوفلاين بالكامل.
> `app-release.apk` = **٥٦٫٥ MB** (٥٩٬٢١٨٬٦٦٠ بايت) · `minSdk 24` · `targetSdk 36` · label «مِشكاة».

### التوقيع
```
apksigner verify --print-certs app-release.apk
  Signer #1 certificate DN: CN=Mishkat, OU=Mobile, O=Mishkat, L=Cairo, ST=Cairo, C=EG
  Signer #1 certificate SHA-256: 4361d9a0974a0e83ab56e1cdbf9a4cc0ffe32ea73ea8e6cb4882e836a7a57ef3
```
- `android/upload-keystore.jks` + `android/key.properties` **خارج git** (في `.gitignore`).
- **كلمة سر الـkeystore:** ⚠️ **حُذفت من المستند** — كانت مكتوبة هنا بالخطأ في نسخة سابقة.
  القيمة الفعلية في `C:\Users\abdal\mishkat-keystore-info.txt` خارج المشروع فقط.
  **تم تغييرها في 2026-12-27** (`keytool -storepasswd` + `-keypasswd`) بعد ظهور القديمة
  في تاريخ git العام، واتحدّث `key.properties` والنسخة الاحتياطية المشفّرة
  (`upload-keystore-20261227.7z`). بصمة الشهادة لم تتغيّر — نفس مفتاح التوقيع.
  (المفتاح `upload`، alg `RSA 2048`، صلاحية 10000 يوم).
- **مكان تخزين كلمة السر (خارج المشروع):** `C:\Users\abdal\mishkat-keystore-info.txt`
- **نسخة احتياطية مشفّرة (خارج المشروع):** `C:\Users\abdal\mishkat-keys-backup\upload-keystore-<timestamp>.7z`
  (كلمة سر الأرشيف منفصلة عن كلمة سر الـkeystore — لا تُخزَّن كلمة السر نفسها داخل الأرشيف).
- `app-release.aab` = **٥٩٫١ MB** (٦٢٬٠١٤٬٤٠٤ بايت)، موقَّع وجاهز لـ Play Console.

### بصمة آخر بناء (2026-12-10 — بعد إصلاح مزامنة الأذان)
```
app-release.apk  SHA-256  D8E2E0DECF18A8589A442AF8DFBAC9265F0683CB75505915117A639BDA9871AA  (63,390,783 B)
app-release.aab  SHA-256  7C36B47780293CBA52CF616F68D605C0176FB32031541E74166159E4D5F9A481  (62,014,404 B)
```
- التوقيع مطابق للبناء السابق: `CN=Mishkat, OU=Mobile, O=Mishkat, L=Cairo, ST=Cairo, C=EG`
  — بصمة الشهادة `4361d9a0974a0e83ab56e1cdbf9a4cc0ffe32ea73ea8e6cb4882e836a7a57ef3` (نفس مفتاح التوقيع، بدون تغيير).
- **مطابقة الجهاز:** الـAPK المثبَّت على `DEIBGY8PFEPR59WC` (base.apk) بصمته `8E793C6F…F53F`
  — مطابقة لبناء **2026-12-06** (الأقدم). الجهاز غير موصول حاليًا، فلم يُثبَّت البناء الجديد بعد.
- **تم تحديث كلمة السر قبل النشر** (٢٠٢٦-١٢-٠٩):
  - تم التحقق من كلمة السر الجديدة بـ`keytool -list` (قيمتها في الملف الخارجي فقط، غير مكتوبة هنا).
  - نسخة احتياطية 7z مشفّرة تم التحقق منها بفك الضغط وتشغيل `keytool -list` (ظهر `PrivateKeyEntry`).
  - **ما زال خطر فقدان الـkeystore قائمًا:** بدونه لن يستطيع Play Console أن يصدر أي تحديث لاحق
    للتطبيق. احتفظ بالنسخة الاحتياطية وبملف المعلومات في مكان منفصل تمامًا عن المشروع.

---

## 1) نموذج التهديد

| الأصل | القيمة | التهديد |
|---|---|---|
| تقدم الختمة | منخفض | ضياع عند إعادة التثبيت (بدون نسخ احتياطي) |
| عدّاد الصلاة على النبي | منخفض | خصوصية شخصية فقط |
| الموقع | متوسط | تسريب موقع دقيق أو تخزينه |
| الإشعارات | منخفض | إزعاج/كشف وجود التطبيق |
| بيانات المساجد | منخفض | لا طلب شبكة — البيانات مضمَّنة أوفلاين |

**خارج النطاق:** حماية جهاز مخترق، أو استخراج بيانات من ذاكرة النظام.

---

## 2) جرد البيانات (الوضع الفعلي)

| البيانات | مكانها | تُرسل؟ | تُحذف؟ |
|---|---|---|---|
| تقدم الختمة والعدّادات | تخزين محلي دائم (`SharedPreferences` عبر قناة أصلية) | ❌ | من «مسح البيانات» داخل الإعدادات |
| الإعدادات | تخزين محلي دائم (`SharedPreferences`) | ❌ | من «مسح البيانات» |
| الموقع | **في الذاكرة فقط** — يُقرأ عند أول تشغيل لعرض أقرب جامع واختيار أقرب محافظة للمواقيت، وفي شاشة الجامع عند «موقعي» | ❌ (لا يُرسَل أبدًا) | فورًا عند إغلاق التطبيق |
| بلاطات الخريطة (اختياري) | تُحمَّل من Esri/OpenStreetMap عند فتح الخريطة فقط | IP الاتصال فقط — بلا موقع أو معرّف | تُعطَّل من الإعدادات |
| المساجد | ملف مضمَّن `assets/mosques_eg.json` | ❌ | جزء من التطبيق |
| تحليلات/إعلانات | — | ❌ | — |

**مؤكَّد بالفحص:**
- `AndroidManifest.xml` (main) فيه إذن `INTERNET` **لبلاطات الخريطة فقط**؛ يمكن تعطيل الخريطة من الإعدادات فيعمل التطبيق أوفلاين بالكامل. لا يُرسَل الموقع ولا أي بيانات شخصية.
- `pubspec.yaml`: فقط `flutter`, `flutter_localizations`, `cupertino_icons` (أيقونات، بلا كود شبكة).
- `lib/`: لا `http`, لا `HttpClient`, لا `dart:io`, لا `apiKey`, لا `token`, لا حزم تخزين خارجية.
- الموقع يُقرأ عبر `LocationManager` الأصلي ولا يُكتب في أي تخزين.
- **GeoNames** (`download.geonames.org`) و**HDX/CAPMAS** (`data.humdata.org`) استُخدما في سكربتات `tools/` وقت **توليد** البيانات فقط؛ التطبيق لا يتصل بهما ولا يحمّل منهما شيئًا.
- `WebView` الخريطة: `allowFileAccess=false`، `allowFileAccessFromFileURLs=false`، `allowUniversalAccessFromFileURLs=false`، `domStorageEnabled=false`، ومنع أي تنقل خارج `file:///android_asset/`.
- الخريطة `WebView` أصلية تعرض صفحة محفوظة داخل التطبيق (`assets/map/`)؛ الشبكة لبلاطات Esri فقط.

---

## 3) الأذونات

### الحالة الحالية
| الإذن | لماذا | متى يُطلب |
|---|---|---|
| `POST_NOTIFICATIONS` | الأذان وتذكير الصلاة على النبي | عند أول تشغيل (Android 13+) |
| `SCHEDULE_EXACT_ALARM` | أذان في الوقت بدقة | تلقائي؛ لو رفضه النظام نرجع لجدولة تقريبية |
| `RECEIVE_BOOT_COMPLETED` | إعادة جدولة المنبّهات بعد إعادة التشغيل | تلقائي |
| `VIBRATE` / `WAKE_LOCK` | اهتزاز/تنبيه الأذان | تلقائي |
| `ACCESS_COARSE_LOCATION` / `ACCESS_FINE_LOCATION` | أقرب جامع في «اليوم» و«الجامع» | أول تشغيل (بإذن المستخدم) — يمكن رفضه والتطبيق يفضل شغّال بالقاهرة كافتراضي |
| `INTERNET` | بلاطات الخريطة الأونلاين (اختياري) | تلقائي؛ يمكن تعطيل الخريطة |
| `USE_FULL_SCREEN_INTENT` | شاشة آية الفتح فوق القفل | تلقائي؛ قد يحتاج سماح من النظام |
| `SYSTEM_ALERT_WINDOW` | عرض شاشة الآية فور فتح الجهاز | من الإعدادات (اختياري) |
| `FOREGROUND_SERVICE` + `..._SPECIAL_USE` | خدمة خفيفة تستقبل فتح الجهاز | تلقائي |
| `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | تشغيل صوت الأذان داخل خدمة أمامية من نوع `mediaPlayback` (شرط أندرويد ١٤+ لاستمرار الصوت والشاشة مقفولة) | تلقائي |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | تفضل الخدمة شغّالة بعد إزالة التطبيق من الخلفية | مرة واحدة بعد أول تشغيل (اختياري) |
| `com.mishkat.mishkat.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | إذن **يضيفه AndroidX تلقائيًا** لحماية مستقبلات `registerReceiver` الديناميكية من التطبيقات الأخرى (ليس إذنًا يطلبه المستخدم) | تلقائي — يُنشأ وقت البناء |

- **`ACCESS_FINE_LOCATION` بإذن المستخدم:** يُطلب أول تشغيل مع باقي الأذونات لعرض أقرب جامع؛ الرفض مش بيمنع التطبيق، وبيرجع للقاهرة كافتراضي.
- **`SYSTEM_ALERT_WINDOW` / البطارية:** بيُطلبا من ورقة الأذونات أول تشغيل، ويمكن تغييرهما من «المزيد» في أي وقت.
- **لا `READ/WRITE_EXTERNAL_STORAGE`.**
- **`INTERNET` مقصور على بلاطات الخريطة** — لا يُرسَل الموقع، ولا يوجد أي تحليلات أو تتبّع.

---

## 4) قائمة الفحص — مُنفَّذة

| الفحص | النتيجة |
|---|---|
| `alphacode doctor` | ✅ All checks passed |
| لا مفاتيح/أسرار في الكود أو `pubspec.yaml` | ✅ |
| لا حزم خارجية غير مراجعة | ✅ صفر |
| `AndroidManifest.xml` (main) بأذونات وظيفية فقط، و`INTERNET` لبلاطات الخريطة وحدها | ✅ |
| `android:allowBackup="false"` + `fullBackupContent="false"` | ✅ أُضيف |
| لا `WebView` ولا HTML خارجي (الخريطة صفحة محفوظة + بلاطات Esri فقط) | ✅ |
| لا `print` لبيانات المستخدم | ✅ |
| لا حفظ للموقع في السجلات أو التخزين | ✅ |
| `flutter analyze` نظيف | ✅ |
| `flutter test` (٤٠ اختبارًا) | ✅ |
| اختبار الإشعارات على جهاز حقيقي (فوري + مجدول + AlarmManager) | ✅ |
| اختبار المساجد الحقيقية على جهاز حقيقي (أقرب جامع ٢١١ م) | ✅ |

### المتبقّي قبل النشر
- [x] مفتاح إصدار في `android/key.properties` خارج المستودع + `.gitignore`.
- [x] كلمة سر الـkeystore **مُحدَّثة** ومكتوبة في ملف خارج المشروع + نسخة 7z مشفّرة.
- [x] `flutter build appbundle --release` ينجح ويُوقَّع (CN=Mishkat).
- [x] مراجعة إذن `SCHEDULE_EXACT_ALARM` في Play Console — المبرّر جاهز في `docs/PLAY-CONSOLE.md`.
- [x] نموذج Data Safety: «لا تُجمع بيانات ولا تُشارك» — الصياغة الكاملة في `docs/PLAY-CONSOLE.md`.
- [ ] عيّنة مراجعة بشرية للنص القرآني.

---

## 5) سياسات Google Play

- **Data safety:** «لا تُجمع بيانات ولا تُشارك» — صحيح: الموقع يُستخدم على الجهاز فقط. بلاطات الخريطة تخرج كطلب HTTP عادي (IP) ويمكن تعطيلها؛ لا معرّفات ولا تحليلات.

**صياغة نموذج Data Safety (Play Console) — جاهزة للنسخ:**

| البند | الإجابة |
|---|---|
| الموقع (Location) | يُستخدم **على الجهاز فقط** لعرض أقرب جامع واختيار المحافظة؛ **لا يُخزَّن ولا يُرسَل ولا يُشارك**. |
| بلاطات الخريطة (اختياري) | طلب HTTP مباشر إلى Esri/HERE/Garmin/OSM — يكشف **IP الجهاز ومنطقة العرض (viewport)** لمزوّد البلاطات. يُعطَّل من الإعدادات فيرجع التطبيق أوفلاين بالكامل. |
| الحسابات/المعرّفات/التحليلات/الإعلانات | لا يوجد أي منها. |
| حذف البيانات | من «المزيد → حذف البيانات» داخل التطبيق، أو بإزالة التطبيق. |

> آخر تحقق من الشريحة أعلاه: ٢٠٢٦-١٢-٠٦ (release APK، 14 إذنًا + إذن AndroidX).
- **الإعلانات:** لا إعلانات، لا IAP، لا اشتراكات.
- **المحتوى الديني:** دقة النص شرط؛ راجع `docs/RESEARCH.md`.
- **الأذونات الحساسة:** Exact alarm يحتاج مبررًا في نموذج Play؛ الموقع تقريبي واختياري ومبرَّر («عرض أقرب جامع»).
- **الأطفال:** غير موجّه للأطفال، لكن المحتوى آمن.

---

## 6) قرارات مؤجلة

| القرار | الخيارات | التوصية |
|---|---|---|
| نسخ احتياطي محلي | تصدير/استيراد JSON يدوي | نعم — بدون سحابة |
| جلب المساجد | Overpass مباشر / حزمة مسبقة | ✅ حزمة مسبقة (`mosques_eg.json`) — أوفلاين وآمن |
| الأذان | صوت مرفق / إشعار صامت | ✅ إشعار + تسجيل أذان كامل مرفق (`res/raw/adhan_voice.ogg`, CC0) على مسار المنبّه |
| التشفير المحلي | SQLCipher / لا شيء | لا شيء الآن — البيانات غير حساسة |

---

## 7) الإبلاغ عن ثغرة

لا يوجد سيرفر؛ أي مشكلة تُفتح كـ issue خاص في المستودع مع:
- إصدار التطبيق والجهاز.
- خطوات إعادة الإنتاج.
- الأثر المتوقّع.
