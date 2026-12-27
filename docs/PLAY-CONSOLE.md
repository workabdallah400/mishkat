# Play Console — إجابات جاهزة للنسخ (مِشكاة)

> آخر تحديث: ٢٠٢٦-١٢-٢٧ · الإصدار: `1.0.4+5`
> المرجع التقني: `docs/SECURITY.md` · الصلاحيات: `android/app/src/main/AndroidManifest.xml`
> هذه الصفحة للنسخ المباشر في نماذج Play Console (النص الإنجليزي جاهز للنسخ كما هو).

---

## 0) ملخّص سريع (Alex)

| البند | الجواب |
|---|---|
| هل التطبيق يجمع أو يشارك بيانات مستخدم؟ | **لا** |
| هل التطبيق يطلب أذونات حساسة وقت التشغيل؟ | نعم، لكن كلها **اختيارية بإ المستخدم** ولا تُستخدم إلا لغرض وظيفي محلي |
| هل التطبيق يطلب إذن "التنبيهات الدقيقة" (Exact alarms)؟ | نعم — لأذان الصلاة في وقته بالضبط |
| هل التطبيق خدمة أمامية (Foreground service)؟ | نعم — نوعان: `mediaPlayback` و `specialUse` |
| هل التطبيق يعرض إعلانات؟ | لا |
| هل يوجد حساب مستخدم؟ | لا |
| هل التطبيق موجه للأطفال؟ | لا (١٣+) |

---

## 1) Data safety (نموذج «أمان البيانات»)

### 1.1 إجابات النموذج

| السؤال (إنجليزي) | الإجابة |
|---|---|
| Does your app collect or share any of the required user data types? | **No** |
| Is all of the user data collected by your app encrypted in transit? | **Not applicable** — no data is collected |
| Do you provide a way for users to request that their data is deleted? | **Not applicable** — no server-side data; users can erase local data from Settings → More → Delete data |
| Is your app a "data safety"-exempt type? | No — the app is a normal app and simply collects nothing |

### 1.2 نص الملاحظات (Copy‑paste)

```
The app does not collect, transmit, or share any personal or sensitive user data.

Location: The app requests location permission only to determine the nearest
mosque and the nearest Egyptian governorate for prayer-time calculation. The
coordinates are read on-device, are never written to disk, are never uploaded,
and are never shared with any third party. If the user denies the permission, the
app falls back to an in-app governorate picker and remains fully functional.

Map tiles (optional): The optional in-app map loads raster tiles directly from
the tile providers (Esri / HERE / Garmin / OpenStreetMap). This request exposes
the device's IP address and the currently viewed map area (viewport) to the tile
provider. The map can be switched off in Settings, after which the app performs
no network request at all.

Audio downloads (optional): The user may download recitation audio for offline
listening. Those files are fetched from everyayah.com and stored in the app's
private storage. The download request exposes the device IP address and the
requested file path to that server. No account, identifier, or personal data is
transmitted.

There are no accounts, no analytics, no advertising SDKs, no crash reporting,
no device identifiers, no cookies, and no servers of our own.
All app content (Quran text, tafsir, adhkar, mosque database, prayer-time
tables) is bundled in the app and works completely offline.
```

### 1.3 ملاحظات المراجع (Play Reviewer)

- التطبيق **لا يحتوي SDK إعلانات ولا SDK تحليلات**.

  ```

  This app contains no advertising SDK and no analytics SDK. The only
  third-party endpoints the app can contact are the optional map tile servers and
  the optional recitation audio host (everyayah.com), both of which are only
  reached after the user explicitly enables the corresponding feature.
  ```

- عند الإجابة على «Location — is this required?»: **Yes**, لكن الطلب يتم وقت التشغيل فقط وبعد موافقة المستخدم، ويمكن للتطبيق العمل كاملاً بدونه (اختيار المحافظة يدوياً).
- عند الإجابة على «Data shared with third parties?»: **No**. (التبليّات الفيتناش أوTiles ليست «user data sharing» لأنها لا تنقل بيانات مستخدم هوية.)

### 1.4 «Privacy policy» URL

Play Console يفرض رابط سياسة خصوصية. النص المقترح (يُنشر على صفحة عامة أو GitHub Pages):

```
مِشكاة (Mishkat) — سياسة الخصوصية

1. لا يجمع التطبيق أي بيانات شخصية ولا يشاركها مع أي جهة.
2. الإذن الموقع: يُطلب بإذنك فقط، ويُستخدم لحساب أقرب مسجد وأقرب محافظة
   للمواقيت على جهازك فقط، ولا يُخزَّن ولا يُرسل.
3. الخريطة (اختيارية): تُحمّل بلاطات الخريطة من مزوّدين خارجيين، ما يكشف
   عنوان IP للجهاز والمنطقة المعروضة للمزوّد. يمكن تعطيل الخريطة من الإعدادات.
4. تحميل تلاوات صوتية (اختياري): تُحمَّل ملفات الصوت من everyayah.com وتُخزَّن
   في ذاكرة التطبيق الخاصة.
5. كل المحتوى (المصحف، التفسير، الأذكار، المساجد، المواقيت) داخل التطبيق
   ويعمل بدون إنترنت.
6. حذف البيانات: من «المزيد ← حذف البيانات» داخل التطبيق، أو بإلغاء تثبيته.
```

---

## 2) Exact alarm / إشعارات دقيقة

### 2.1 لماذا نحتاج `SCHEDULE_EXACT_ALARM`

النموذج: **App category → Alarm or clock app** أو **Calendar app** أو **Use case مخصص**.

المبرر (إنجليزي، جاهز):

```
The core purpose of this app is to announce the times of the five daily prayers
with the adhan (call to prayer) at the exact scheduled minute, plus optional
reminders for salawat and for the morning/evening adhkar.

A prayer-time reminder that fires late is functionally wrong: the adhan is a
time-bound act of worship, and a delayed reminder loses its meaning. A
windowed or inexact alarm (up to ~15 minutes of drift on Android 12+, and
arbitrary deferral under Doze or battery-optimization restrictions on many OEM
skins) is therefore not an acceptable substitute for the core feature.

The app requests SCHEDULE_EXACT_ALARM only for this purpose, schedules a
bounded number of alarms (30 days ahead, re-scheduled automatically as time
passes), and degrades gracefully: if the user denies or the system revokes the
permission, the app falls back to inexact alarms and shows a clear, non-blocking
notice explaining that adhan times may be a few minutes late.
```

> تحديث ٢٠٢٦-١٢-٢٧: أضفنا `USE_EXACT_ALARM` إلى الـManifest — تُمنح تلقائيًا
> للتطبيقات التي وظيفتها الأساسية المنبّهات (مثل تطبيقات الأذان/الساعات) على
> أندرويد ١٣+، فلا يحتاج المستخدم خطوة منح يدوية. المبرر أعلاه يظل هو نفسه،
> و`SCHEDULE_EXACT_ALARM` تبقى كتراجع للإصدارات الأقدم.

إعداد مبدئي مقترح في Play Console:

| الحقل | القيمة |
|---|---|
| Permission type | **Exact alarm** |
| App category | **Alarm or clock app** (الأقرب لغرض التطبيق) |
| Justification (EN) | النص أعلاه |
| Justification (AR) | «الغرض الأساسي للتطبيق هو إعلان أوقات الصلوات الخمس مع الأذان في وقته بالضبط؛ فالتأخير يُفسد الغرض. عند رفض الإذن يرجع التطبيق لجدولة تقريبية مع تنبيه للمستخدم.» |
| Demo video (اختياري، مستحسن) | لا يُطلب صراحةً لكنه يقلّل الاستفسارات |

### 2.2 «اجعل التطبيق مؤهلًا» — خطوات داخل Play Console

1. `Setup → App content → Permissions → Special permissions → Alarms & reminders`.
2. اختر **Exact alarm** فقط (لا تفعّل `SCHEDULE_EXACT_ALARM` كـ special access إن لم يُطلب).
3. في قسم «Advertising» الخاص بصفحة الأذونات، أضف رابطًا أو نصًا يشرح للمستخدم أن التطبيق يعمل كساعة أذان.
4. فعّل «Alarms & reminders reminder» إن كان متاحًا ليصل للمستخدم إشعار النظام وموعد المراجعة.

### 2.3 إعدادات داخل التطبيق (جاهزة)

- التطبيق يطلب إذن «التنبيهات الدقيقة» بخطوات صريحة، ومعه زر «الأذان في وقته بالضبط».
- التطبيق يعرض حالة الإذن مباشرة: `NotificationService.canExact()`.
- عند رفض الإذن: الجدولة التلقائية تُسقط الأذان (يبقى إشعار التطبيق مجدولًا تقريبيًا مع رسالة «قد يتأخر الأذان»).

---

## 2.5) اهتزاز الأذان (`VIBRATE`) — إضافة ٢٠٢٦-١٢-٢٧

إعداد جديد: «اهتزاز مع الأذان» بمدة يحددها المستخدم (١–٣٠ دقيقة).

| البند | الشرح |
|---|---|
| الإذن | `android.permission.VIBRATE` — عادي (normal)، لا يحتاج مبررًا خاصًا في Play Console |
| السلوك | نمط اهتزاز منتظم على مسار المنبّه (`USAGE_ALARM`) يبدأ مع صوت الأذان ويتوقف تلقائيًا بعد المدة المختارة أو عند الضغط على «إيقاف الأذان» |
| الافتراضي | **مقفول** — لا اهتزاز إلا بعد تفعيل المستخدم له صراحةً من الإعدادات |
| Data safety | لا يُجمع أي بيانات؛ الإعداد محلي على الجهاز فقط |

---

## 3) Foreground service (خدمة أمامية) + `USE_FULL_SCREEN_INTENT`

### 3.1 الخدمات المعلنة في الـ Manifest

| الخدمة | النوع | الغرض |
|---|---|---|
| `.AdhanService` | `mediaPlayback` | تشغيل تسجيل الأذان كاملًا على مسار المنبّه مع تدرّج في الصوت |
| `.AyahUnlockService` | `specialUse` (النوع الفرعي: «عرض آية عند فتح الجهاز») | خدمة خفيفة تستقبل فتح الجهاز وتعرض آية الفتح |

### 3.2 مبرر `FOREGROUND_SERVICE_MEDIA_PLAYBACK`

```
When the adhan time arrives, the app plays a complete, pre-recorded adhan
audio file to the user. A background media playback service is required so
that the playback continues correctly when the screen is locked and the app is
not in the foreground, and so that the user can control it from the ongoing
notification (stop button).

The service is started only at the exact adhan time, plays one audio file, and
stops itself automatically when playback ends (or when the user taps "stop").
It does no work in the background beyond that.
```

### 3.3 مبرر `FOREGROUND_SERVICE_SPECIAL_USE` + خاصية `PROPERTY_SPECIAL_USE_FGS_SUBTYPE`

قيمة الخاصية في الـ Manifest: `عرض آية عند فتح الجهاز`.

```
The app offers an optional "verse of the day" reminder: when the user unlocks
the device, a short overlay showing a Quranic verse appears, driven by a
lightweight foreground service that listens for the screen-unlock broadcast.

This use does not fit any other predefined foreground-service type: it is not
media playback, not location, not data sync, and the user can disable it
entirely from the app's settings (the service is then never started).
```

### 3.4 مبرر `USE_FULL_SCREEN_INTENT`

```
The app displays the adhan screen and the "verse of the day" screen at the
moment triggered by the user (the beginning of the adhan, and unlocking the
device while the verse reminder is enabled). A full-screen intent is the only
way to surface these user-facing screens at that exact moment, including when
the device is locked.

When the adhan starts, the app opens its own in-app adhan screen, which shows
the words of the adhan highlighted in sync with the recording that is playing
(the Arabic text changes exactly when the corresponding word is spoken). This
is a user-facing worship screen, not a call or an alarm beyond the adhan
itself.

Implementation notes for the reviewer:

- The full-screen intent for the adhan is posted on a dedicated notification
  channel with importance HIGH (Android requires IMPORTANCE_HIGH or higher for
  the full-screen intent to launch), category ALARM, and no sound of its own
  (the adhan audio is played by the foreground service on the alarm stream, so
  there is exactly one sound). The ongoing foreground-service notification
  stays on a separate LOW-importance channel so it does not add a heads-up on
  top of the adhan audio, and it carries the "stop adhan" action.
- Exactly one adhan screen is shown. Full-screen intent is preferred because a
  system-overlay window cannot be shown while the device is locked, which is
  the usual adhan situation. If the user has not granted the full-screen-intent
  permission (Android 14+), the app falls back to an optional overlay window,
  and otherwise to the notification only.
- The app targets Android 15+ behavior explicitly: the PendingIntent creator
  opts in to background activity start (ActivityOptions
  MODE_BACKGROUND_ACTIVITY_START_ALLOWED) so the adhan screen can actually be
  brought to the front from the service.

The app does not use full-screen intents for calls or alarms beyond these two
user-visible, opt-in screens.
```

### 3.5 نقطتان لازم يتغطّوا في المراجعة

1. **أول تشغيل** يجب أن يظهر واضحًا للمستخدم لكل صلاحية:
   - إشعار الأذان → «تشغيل» .
   - الشاشة الكاملة فوق القفل → شرح صريح + زر.
   - الظهور فوق التطبيقات → زر اختياري من الإعدادات.
2. **زمن التشغيل (dwell time)**: الخدمات لا تعمل إلا لحظيًا (ثوانٍ إلى دقيقة) عند حدث محدَّد. لا توجد أي حلقة في الخلفية.

---

## 4) App content (باقي النماذج)

| النموذج | الإجابة |
|---|---|
| Ads | **No ads** |
| In-app purchases | **No** |
| App access | كل المحتوى متاح بدون حساب — لا حاجة لـ login |
| Content rating | مرجع ديني/تعليمي — Category: Education / Reference؛ لا عنف ولا محتوى للبالغين |
| Target audience | 13+ (غير موجّه للأطفال) |
| News app | **No** |
| COVID-19 app | **No** |
| Data deletion URL | غير مطلوب (لا حسابات ولا بيانات على خادم) — انظر §1.4 |
| Government app | **No** |
| Financial features | **No** |
| Health features | **No** |
| Ads ID permission (AD_ID) | غير مستخدم ولا معلن |
| Permissions declarations | `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `USE_FULL_SCREEN_INTENT`, `FOREGROUND_SERVICE*`, `POST_NOTIFICATIONS`, `ACCESS_COARSE/FINE_LOCATION`, `SYSTEM_ALERT_WINDOW`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `VIBRATE`, `INTERNET` |

### 4.1 الفئة العمرية والمحتوى (Target audience & content)

- الفئات: اختر **13 and over** فقط.
- أي إجابة «Does your app contain or direct users to inappropriate content?» → **No**، لأن المحتوى قرآني وأذكار فقط، وتسجيلات أذان/دعاء شرعية.

---

## 5) ما يجب حسمه قبل الرفع (ليس نموذجًا)

1. **ترخيص تسجيلات الصلاة على النبي** (`res/raw/salawat*.mp3`) — المصدر غير موثّق في `assets/ATTRIBUTION.txt`؛ إما توثيقه أو استبداله بتسجيلات CC0. (المستخدم اختار صراحةً بتجاهل هذا التحذير، لكن Play قد يراجعه.)
2. **بصمة SHA-256 للتسجيلات** — تُحفظ خارج الريبو مع الكيستور (`C:\Users\abdal\mishkat-keys-backup`).
3. **مراجعة بشرية لنسخة القرآن** قبل النشر.
4. **كلمة سر الكيستور** — تم تغييرها إلى قيمة جديدة مخزّنة خارج المشروع:
   - `android/key.properties` محدّث،
   - نسخة احتياطية مشفّرة 7z في `C:\Users\abdal\mishkat-keys-backup\`,
   - تفاصيل التحقق في `C:\Users\abdal\mishkat-keystore-info.txt`.
   - **لا ترفع `key.properties` ولا `upload-keystore.jks` إلى GitHub** (مستثنيان في `.gitignore`).
5. **حزمة AAB**: ارفع `.aab` (App Bundle) لا APK — Google Play تفرض App Bundle للإصدارات الجديدة.

---

## 6) Common rejection causes — self-check قبل الرفع

| ✅ | البند |
|---|---|
| ☐ | `key.properties` موجود و`build.gradle.kts` يبني بدون fallback صامت |
| ☐ | `USE_FULL_SCREEN_INTENT` مبرر في Play Console بوضوح |
| ☐ | إذن الموقع يُطلب وقت التشغيل فقط، والتطبيق يعمل بدونه |
| ☐ | لا SDK إعلانات/تحليلات داخل الاعتماديات (`android/app/build.gradle.kts`) |
| ☐ | `INTERNET` موجود لكن كل المحتوى الأساسي يعمل أوفلاين |
| ☐ | `SCHEDULE_EXACT_ALARM` مبرر كـ alarm app مع fallback واضح |
| ☐ | نوعا `foregroundServiceType` مطابق لاستخدامهما الفعلي |
| ☐ | سياسة الخصوصية منشورة على رابط عام |
| ☐ | `targetSdk` مطابق سياسة Play الحالية (API 35+ مطلوب) |
| ☐ | `minSdk` ≤ ٢٤ والمقاس النهائي للـ bundle مناسب |

---

## 7) ملاحظة أندرويد ١٤+ (HyperOS / MIUI)

فتح شاشة الآية تلقائيًا من الخلفية ممنوع على HyperOS حتى مع `SYSTEM_ALERT_WINDOW` و`USE_FULL_SCREEN_INTENT` (النظام يرفض بدء الـActivity وإطلاق الـFSI). الحل للمستخدم: «تشغيل تلقائي» + «عرض على شاشة القفل» + «النوافذ المنبثقة في الخلفية» من إعدادات التطبيق في MIUI. التطبيق يعرض إشعار الآية كبديل دائم.

للأذان نفسه: مسار `FullScreenIntent` من `AdhanService.startInForeground()` يفتح شاشة الأذان داخل التطبيق (`mishkat_open="adhan"` → `AdhanScreen`) حتى بدون إذن «الظهور فوق التطبيقات». الشاشة تعرض كلمات الأذان مظبوطة على الصوت المنطوق لحظيًا (تقرأ موضع التشغيل من الخدمة الأمامية عبر `adhanState`).
