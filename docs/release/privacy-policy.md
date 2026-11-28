# Inkstead privacy policy (draft)

**Status: draft for the owner's review. Not published. Every claim is based on the code and the spec on main
53315cc0; the sources are in [Notes](#notes) at the end, and the open points are in [Questions for Ali](#questions-for-ali).**

The policy is written once in English, then in Dutch and Arabic. The English text is the one the other two follow.
Text in [square brackets] is a placeholder to fill in before publishing.

---

## English

**Last updated: [date]**

Inkstead is a notes app for handwriting, Markdown, PDF and ePub. This policy says what happens to your notes and to
information about you when you use Inkstead on iPad, iPhone, Android and HarmonyOS.

### The short version

- Your notes stay on your device, in an ordinary folder you choose. We don't have a copy.
- Inkstead has no account, no ads, no analytics and no tracking.
- Something leaves your device only when you set it up or ask for it: syncing, a crash report you agree to send, an
  AI engine you choose outside your device, a web page you save, or a model or font you download.
- Sync is end-to-end encrypted. Encrypted notes stay encrypted wherever they are stored.

### Your notes

Your library is a folder of plain files (notebooks, Markdown notes, PDFs, ePubs, recordings and pictures) in the place
you choose: on the device, or in a cloud folder you connect. Inkstead reads and writes those files on your device.
Handwriting recognition, text in pictures, transcription of recordings, maths and search all run on your device.

You can encrypt notes, notebooks and folders with a password. They are encrypted on your device before they are
written, and only someone with your password or recovery code can open them.

### What leaves your device, and when

Nothing below happens unless you set it up or ask for it.

**Sync.** When you turn on sync, your library is copied between your devices in one of these ways:

- **Same Wi-Fi:** directly between your devices on the local network. Nothing goes through a server.
- **Your own cloud** (iCloud Drive, Google Drive, Dropbox or OneDrive): Inkstead signs in to that service with the
  account you choose and stores the library there. The service's own privacy policy applies to what it stores. With
  Google Drive, Inkstead asks only for its own app folder, not your other files.
- **Your own server** (WebDAV, Nextcloud or the Inkstead sync server you run): the library goes to the server you
  name.
- **Inkstead Sync** (our hosted service, when it is available): see [Inkstead Sync](#inkstead-sync) below.

What sync sends between devices and to a sync server is end-to-end encrypted: the server stores it but cannot read
it.

**Crash reports.** If Inkstead crashes, it keeps a short report on your device (at most five, 5 MB in all) and asks
you the next time whether to send it. Nothing is sent unless you tap Send, or choose to always send in Settings ›
Privacy. You can view a report before sending it, send it by email instead, or delete it. A report holds technical
information only: the kind of error, where in the code it happened, the app version, the operating system and device
model, the device's memory, and the last 50 technical log lines (event names and error codes). Before anything is
sent, Inkstead removes quoted text, file names and paths, web addresses, email addresses and long identifiers, so no
note content and no file names are included. Reports go to our own crash server in [Germany], which keeps them for 90
days and does not store IP addresses.

**AI features.** AI features are off until you turn them on. With the local model or your device's own model (Apple
Intelligence, or Gemini Nano on Android), everything stays on your device. If you choose an engine outside your
device (an OpenAI-compatible service with your own API key, or your own server), Inkstead shows you what will be sent,
and to whom, before it sends anything, and sends only after you agree. The text goes straight from your device to the
engine you chose; it does not pass through us. Notes tagged #private, folders you exclude, and encrypted or locked
notes are never sent to an external engine. Your API key is stored only in your device's keychain and is not synced.

**Web pages.** When you save a web page as a note or a PDF, or add one to a note's sources, Inkstead fetches that
page once, as an anonymous visitor: without your browser's cookies or sign-ins. Inkstead never fetches a page on its
own.

**Downloads.** Speech and AI models, and fonts from Inkstead's font catalog, download only when you ask for them.
They come from Inkstead's release page on GitHub, and Inkstead checks each file's signature before using it. Your
notes are not sent.

**Importing from OneNote.** If you import from OneNote online, Inkstead signs in to your Microsoft account to read
those notebooks. Nothing is sent to us.

**Look up and search the web.** "Search the web" on a selection opens your web browser with the words you chose.

**Android (Google Play version) only.** Handwriting recognition, text in pictures, the document scanner and
translation use Google ML Kit on your device. The first time you use a language, its model is downloaded from Google.
[Question 6: Google's own diagnostics.] The F-Droid version contains no Google code.

### Permissions

Inkstead asks for a permission only when you use the feature that needs it:

- **Microphone:** recording audio with your notes and voice notes.
- **Speech recognition (Apple):** transcribing recordings, on your device only.
- **Camera:** scanning documents and taking pictures for a page.
- **Photos (add only, Apple):** saving a picture or a scan to your photo library.
- **Local network:** finding your other devices for sync on the same Wi-Fi.
- **Calendar (read only):** showing your events in a planner notebook.
- **Notifications:** reminders for tasks and the study timer.
- **Face ID or fingerprint:** unlocking locked notebooks and encrypted notes.

### Inkstead Sync

Inkstead Sync is our paid hosted sync service. [It is not available yet. When it is:] it needs an account with your
email address, and payment goes through the App Store, Google Play or AppGallery; we receive no card details. Your
notes are end-to-end encrypted before they leave your device, so we cannot read them. We keep your email address and
your subscription status for as long as you have an account. [Question 3: deletion and export of the account.]

### Children

Inkstead is for everyone, including students. It collects nothing from anyone, so it collects nothing from children.
[Question 8.]

### Your rights

Because your notes and settings stay on your devices or in services you chose, you control them: you can export,
move or delete them at any time, and uninstalling Inkstead removes what it keeps on the device (your library folder
stays where you put it). For crash reports you sent or for Inkstead Sync, write to us at [privacy@inkstead.app] to
ask what we hold, or to have it corrected or deleted. You can also complain to your data protection authority.

### Changes

If this policy changes, the new version is published here with a new date, and a change in what leaves your device is
shown in the app before it applies.

### Contact

[Name of the data controller, address] — [privacy@inkstead.app]

---

## Nederlands

**Laatst bijgewerkt: [datum]**

Inkstead is een notitie-app voor handschrift, Markdown, pdf en ePub. Dit beleid beschrijft wat er gebeurt met je
notities en met gegevens over jou als je Inkstead gebruikt op iPad, iPhone, Android en HarmonyOS.

### In het kort

- Je notities blijven op je apparaat, in een gewone map die je zelf kiest. Wij hebben er geen kopie van.
- Inkstead heeft geen account, geen advertenties, geen analytics en geen tracking.
- Er gaat alleen iets van je apparaat af als je het zelf instelt of erom vraagt: synchroniseren, een crashrapport
  dat je wilt versturen, een AI-engine buiten je apparaat die je kiest, een webpagina die je bewaart, of een model of
  lettertype dat je downloadt.
- Synchronisatie is end-to-end versleuteld. Versleutelde notities blijven versleuteld, waar ze ook staan.

### Je notities

Je bibliotheek is een map met gewone bestanden (notitieboeken, Markdown-notities, pdf's, ePubs, opnamen en
afbeeldingen) op de plek die je kiest: op het apparaat, of in een cloudmap die je koppelt. Inkstead leest en schrijft
die bestanden op je apparaat. Handschriftherkenning, tekst in afbeeldingen, transcriptie van opnamen, wiskunde en
zoeken gebeuren allemaal op je apparaat.

Je kunt notities, notitieboeken en mappen versleutelen met een wachtwoord. Ze worden op je apparaat versleuteld
voordat ze worden opgeslagen, en alleen wie je wachtwoord of herstelcode heeft, kan ze openen.

### Wat er van je apparaat af gaat, en wanneer

Niets hieronder gebeurt als je het niet zelf instelt of erom vraagt.

**Synchronisatie.** Als je synchronisatie aanzet, wordt je bibliotheek op een van deze manieren tussen je apparaten
gekopieerd:

- **Zelfde wifi:** rechtstreeks tussen je apparaten op het lokale netwerk. Er komt geen server aan te pas.
- **Je eigen cloud** (iCloud Drive, Google Drive, Dropbox of OneDrive): Inkstead meldt zich aan bij die dienst met het
  account dat je kiest en bewaart de bibliotheek daar. Voor wat die dienst bewaart, geldt zijn eigen privacybeleid.
  Bij Google Drive vraagt Inkstead alleen toegang tot zijn eigen app-map, niet tot je andere bestanden.
- **Je eigen server** (WebDAV, Nextcloud of de Inkstead-syncserver die je zelf draait): de bibliotheek gaat naar de
  server die je opgeeft.
- **Inkstead Sync** (onze gehoste dienst, zodra die beschikbaar is): zie [Inkstead Sync](#inkstead-sync-1) hieronder.

Wat synchronisatie tussen apparaten en naar een syncserver stuurt, is end-to-end versleuteld: de server bewaart het,
maar kan het niet lezen.

**Crashrapporten.** Als Inkstead crasht, bewaart het een kort rapport op je apparaat (hooguit vijf, samen 5 MB) en
vraagt het de volgende keer of je het wilt versturen. Er wordt niets verstuurd tenzij je op Versturen tikt, of in
Instellingen › Privacy kiest voor altijd versturen. Je kunt een rapport bekijken voordat je het verstuurt, het in
plaats daarvan per e-mail sturen, of het verwijderen. Een rapport bevat alleen technische gegevens: het soort fout,
waar in de code het gebeurde, de appversie, het besturingssysteem en het apparaatmodel, het geheugen van het apparaat
en de laatste 50 technische logregels (namen van gebeurtenissen en foutcodes). Voordat er iets wordt verstuurd,
haalt Inkstead geciteerde tekst, bestandsnamen en paden, webadressen, e-mailadressen en lange id's eruit, zodat er
geen notitie-inhoud en geen bestandsnamen in staan. Rapporten gaan naar onze eigen crashserver in [Duitsland], die ze
90 dagen bewaart en geen IP-adressen opslaat.

**AI-functies.** AI-functies staan uit tot je ze aanzet. Met het lokale model of het eigen model van je apparaat
(Apple Intelligence, of Gemini Nano op Android) blijft alles op je apparaat. Kies je een engine buiten je apparaat
(een OpenAI-compatibele dienst met je eigen API-sleutel, of je eigen server), dan laat Inkstead eerst zien wat er naar
wie wordt verstuurd, en verstuurt het pas als je akkoord gaat. De tekst gaat rechtstreeks van je apparaat naar de
engine die je koos; hij gaat niet via ons. Notities met #private, mappen die je uitsluit en versleutelde of
vergrendelde notities worden nooit naar een externe engine gestuurd. Je API-sleutel staat alleen in de sleutelhanger
van je apparaat en wordt niet gesynchroniseerd.

**Webpagina's.** Als je een webpagina als notitie of pdf bewaart, of toevoegt aan de bronnen van een notitie, haalt
Inkstead die pagina één keer op als anonieme bezoeker: zonder de cookies of aanmeldingen van je browser. Inkstead
haalt nooit uit zichzelf een pagina op.

**Downloads.** Spraak- en AI-modellen en lettertypen uit de lettertypecatalogus van Inkstead worden alleen
gedownload als je erom vraagt. Ze komen van de releasepagina van Inkstead op GitHub, en Inkstead controleert de
handtekening van elk bestand voordat het wordt gebruikt. Je notities worden niet verstuurd.

**Importeren uit OneNote.** Als je importeert uit OneNote online, meldt Inkstead zich aan bij je Microsoft-account om
die notitieboeken te lezen. Er wordt niets naar ons gestuurd.

**Opzoeken en op het web zoeken.** "Zoeken op het web" bij een selectie opent je webbrowser met de woorden die je
koos.

**Alleen Android (versie uit Google Play).** Handschriftherkenning, tekst in afbeeldingen, de documentscanner en
vertalen gebruiken Google ML Kit op je apparaat. De eerste keer dat je een taal gebruikt, wordt het model daarvan bij
Google gedownload. [Vraag 6: Googles eigen diagnosegegevens.] De F-Droid-versie bevat geen code van Google.

### Toestemmingen

Inkstead vraagt een toestemming pas als je de functie gebruikt die haar nodig heeft:

- **Microfoon:** audio opnemen bij je notities en spraaknotities.
- **Spraakherkenning (Apple):** opnamen transcriberen, alleen op je apparaat.
- **Camera:** documenten scannen en foto's maken voor een pagina.
- **Foto's (alleen toevoegen, Apple):** een afbeelding of scan in je fotobibliotheek bewaren.
- **Lokaal netwerk:** je andere apparaten vinden om via hetzelfde wifi te synchroniseren.
- **Agenda (alleen lezen):** je afspraken tonen in een planner-notitieboek.
- **Meldingen:** herinneringen voor taken en de studietimer.
- **Face ID of vingerafdruk:** vergrendelde notitieboeken en versleutelde notities ontgrendelen.

### Inkstead Sync

Inkstead Sync is onze betaalde, gehoste syncdienst. [Hij is nog niet beschikbaar. Zodra hij dat is:] hij heeft een
account met je e-mailadres nodig, en betalen gaat via de App Store, Google Play of AppGallery; wij krijgen geen
kaartgegevens. Je notities worden end-to-end versleuteld voordat ze je apparaat verlaten, dus wij kunnen ze niet
lezen. We bewaren je e-mailadres en de status van je abonnement zolang je een account hebt. [Vraag 3: verwijderen en
exporteren van het account.]

### Kinderen

Inkstead is voor iedereen, ook voor scholieren en studenten. Het verzamelt van niemand gegevens, dus ook niet van
kinderen. [Vraag 8.]

### Je rechten

Omdat je notities en instellingen op je apparaten staan of bij diensten die je zelf koos, heb je er zelf de
zeggenschap over: je kunt ze altijd exporteren, verplaatsen of verwijderen, en als je Inkstead verwijdert, verdwijnt
wat het op het apparaat bewaart (je bibliotheekmap blijft waar je hem neerzette). Voor crashrapporten die je stuurde
of voor Inkstead Sync kun je ons schrijven op [privacy@inkstead.app] om te vragen wat we hebben, of om het te laten
verbeteren of verwijderen. Je kunt ook een klacht indienen bij de Autoriteit Persoonsgegevens of de
toezichthouder in je eigen land.

### Wijzigingen

Als dit beleid verandert, staat de nieuwe versie hier met een nieuwe datum, en een wijziging in wat er van je
apparaat af gaat, zie je in de app voordat die ingaat.

### Contact

[Naam van de verwerkingsverantwoordelijke, adres] — [privacy@inkstead.app]

---

## العربية

**آخر تحديث: [التاريخ]**

‏Inkstead تطبيق ملاحظات للكتابة اليدوية وMarkdown وPDF وePub. تشرح هذه السياسة ما يحدث لملاحظاتك وللمعلومات المتعلقة
بك حين تستخدم Inkstead على iPad وiPhone وAndroid وHarmonyOS.

### باختصار

- تبقى ملاحظاتك على جهازك، في مجلد عادي تختاره بنفسك. لا نملك نسخة منها.
- ليس في Inkstead حساب ولا إعلانات ولا تحليلات ولا تتبّع.
- لا يغادر جهازَك شيءٌ إلا حين تُعِدّه بنفسك أو تطلبه: المزامنة، أو تقرير عطل توافق على إرساله، أو محرك ذكاء اصطناعي
  خارج جهازك تختاره، أو صفحة ويب تحفظها، أو نموذج أو خط تنزّله.
- المزامنة مشفّرة من طرف إلى طرف. وتبقى الملاحظات المشفّرة مشفّرةً أينما حُفظت.

### ملاحظاتك

مكتبتك مجلد من ملفات عادية (دفاتر وملاحظات Markdown وملفات PDF وePub وتسجيلات وصور) في المكان الذي تختاره: على
الجهاز، أو في مجلد سحابي تربطه. يقرأ Inkstead هذه الملفات ويكتبها على جهازك. ويجري التعرّف على الكتابة اليدوية،
والنص في الصور، وتفريغ التسجيلات، والرياضيات، والبحث، كلها على جهازك.

يمكنك تشفير الملاحظات والدفاتر والمجلدات بكلمة مرور. تُشفَّر على جهازك قبل حفظها، ولا يفتحها إلا من يملك كلمة مرورك أو
رمز الاسترداد.

### ما يغادر جهازك، ومتى

لا يحدث شيء مما يلي ما لم تُعِدّه بنفسك أو تطلبه.

**المزامنة.** حين تشغّل المزامنة، تُنسخ مكتبتك بين أجهزتك بإحدى هذه الطرق:

- **شبكة Wi-Fi نفسها:** مباشرةً بين أجهزتك على الشبكة المحلية، دون المرور بأي خادم.
- **سحابتك الخاصة** (iCloud Drive أو Google Drive أو Dropbox أو OneDrive): يسجّل Inkstead الدخول إلى تلك الخدمة
  بالحساب الذي تختاره ويحفظ المكتبة هناك. وتسري سياسة الخصوصية الخاصة بتلك الخدمة على ما تحفظه. ومع Google Drive لا
  يطلب Inkstead إلا مجلد التطبيق الخاص به، لا ملفاتك الأخرى.
- **خادمك الخاص** (WebDAV أو Nextcloud أو خادم مزامنة Inkstead الذي تشغّله): تذهب المكتبة إلى الخادم الذي تحدده.
- **Inkstead Sync** (خدمتنا المستضافة، حين تتوفر): انظر [Inkstead Sync](#inkstead-sync-2) أدناه.

ما ترسله المزامنة بين الأجهزة وإلى خادم المزامنة مشفّر من طرف إلى طرف: يحفظه الخادم لكنه لا يستطيع قراءته.

**تقارير الأعطال.** إذا تعطّل Inkstead، يحتفظ بتقرير قصير على جهازك (خمسة على الأكثر، 5 ميغابايت إجمالًا) ويسألك في
المرة التالية هل ترسله. لا يُرسَل شيء ما لم تنقر «إرسال»، أو تختر الإرسال دائمًا في الإعدادات › الخصوصية. يمكنك عرض
التقرير قبل إرساله، أو إرساله بالبريد الإلكتروني بدلًا من ذلك، أو حذفه. لا يحوي التقرير إلا معلومات تقنية: نوع الخطأ،
وموضعه في الشيفرة، وإصدار التطبيق، ونظام التشغيل وطراز الجهاز، وذاكرة الجهاز، وآخر 50 سطرًا تقنيًا من السجل (أسماء
أحداث ورموز أخطاء). وقبل إرسال أي شيء، يحذف Inkstead النصوص المقتبسة وأسماء الملفات ومساراتها وعناوين الويب وعناوين
البريد الإلكتروني والمعرّفات الطويلة، فلا يتضمن التقرير أي محتوى من ملاحظاتك ولا أسماء ملفات. تذهب التقارير إلى خادم
الأعطال الخاص بنا في [ألمانيا]، الذي يحتفظ بها 90 يومًا ولا يخزّن عناوين IP.

**ميزات الذكاء الاصطناعي.** ميزات الذكاء الاصطناعي متوقفة حتى تشغّلها. مع النموذج المحلي أو نموذج جهازك نفسه (Apple
Intelligence، أو Gemini Nano على Android) يبقى كل شيء على جهازك. وإذا اخترت محركًا خارج جهازك (خدمة متوافقة مع
OpenAI بمفتاح API خاص بك، أو خادمك الخاص)، يعرض Inkstead ما سيُرسَل وإلى من قبل أن يرسل أي شيء، ولا يرسل إلا بعد
موافقتك. ويذهب النص مباشرةً من جهازك إلى المحرك الذي اخترته، لا عبرنا. ولا تُرسَل أبدًا إلى محرك خارجي الملاحظاتُ
الموسومة ‎#private، ولا المجلدات التي تستثنيها، ولا الملاحظات المشفّرة أو المقفلة. ويُحفظ مفتاح API في سلسلة مفاتيح
جهازك فقط ولا تتم مزامنته.

**صفحات الويب.** حين تحفظ صفحة ويب ملاحظةً أو ملف PDF، أو تضيفها إلى مصادر ملاحظة، يجلب Inkstead تلك الصفحة مرة
واحدة بصفته زائرًا مجهولًا: دون ملفات تعريف الارتباط أو تسجيلات الدخول في متصفحك. ولا يجلب Inkstead أي صفحة من تلقاء
نفسه.

**التنزيلات.** لا تُنزَّل نماذج الكلام والذكاء الاصطناعي، ولا الخطوط من فهرس خطوط Inkstead، إلا حين تطلبها. تأتي من
صفحة إصدارات Inkstead على GitHub، ويتحقق Inkstead من توقيع كل ملف قبل استخدامه. ولا تُرسَل ملاحظاتك.

**الاستيراد من OneNote.** إذا استوردت من OneNote على الويب، يسجّل Inkstead الدخول إلى حساب Microsoft الخاص بك ليقرأ
تلك الدفاتر. ولا يُرسَل إلينا شيء.

**البحث في المعجم وعلى الويب.** يفتح «البحث على الويب» لتحديدٍ ما متصفحك بالكلمات التي اخترتها.

**على Android فقط (إصدار Google Play).** يستخدم التعرّف على الكتابة اليدوية والنص في الصور وماسح المستندات والترجمة
‏Google ML Kit على جهازك. وفي أول مرة تستخدم فيها لغة، يُنزَّل نموذجها من Google. [السؤال 6: بيانات التشخيص الخاصة
بـGoogle.] ولا يحوي إصدار F-Droid أي شيفرة من Google.

### الأذونات

لا يطلب Inkstead إذنًا إلا حين تستخدم الميزة التي تحتاجه:

- **الميكروفون:** تسجيل الصوت مع ملاحظاتك والملاحظات الصوتية.
- **التعرّف على الكلام (Apple):** تفريغ التسجيلات، على جهازك فقط.
- **الكاميرا:** مسح المستندات والتقاط صور لصفحة.
- **الصور (الإضافة فقط، Apple):** حفظ صورة أو مستند ممسوح في مكتبة صورك.
- **الشبكة المحلية:** العثور على أجهزتك الأخرى للمزامنة عبر شبكة Wi-Fi نفسها.
- **التقويم (قراءة فقط):** عرض مواعيدك في دفتر المخطِّط.
- **الإشعارات:** تذكيرات المهام ومؤقّت الدراسة.
- **Face ID أو البصمة:** فتح الدفاتر المقفلة والملاحظات المشفّرة.

### Inkstead Sync

‏Inkstead Sync خدمة المزامنة المستضافة المدفوعة الخاصة بنا. [ليست متاحة بعد. وحين تتاح:] تحتاج حسابًا ببريدك
الإلكتروني، ويتم الدفع عبر App Store أو Google Play أو AppGallery؛ ولا نتلقى أي بيانات بطاقة. تُشفَّر ملاحظاتك من طرف
إلى طرف قبل أن تغادر جهازك، فلا نستطيع قراءتها. ونحتفظ ببريدك الإلكتروني وحالة اشتراكك ما دام لديك حساب. [السؤال 3:
حذف الحساب وتصديره.]

### الأطفال

‏Inkstead للجميع، ومنهم الطلاب. ولا يجمع بيانات من أحد، فلا يجمع بيانات من الأطفال. [السؤال 8.]

### حقوقك

لأن ملاحظاتك وإعداداتك تبقى على أجهزتك أو لدى خدمات اخترتها، فأنت تتحكم فيها: يمكنك تصديرها أو نقلها أو حذفها في أي
وقت، وحذف Inkstead يزيل ما يحتفظ به على الجهاز (ويبقى مجلد مكتبتك حيث وضعته). أما تقارير الأعطال التي أرسلتها، أو
‏Inkstead Sync، فيمكنك مراسلتنا على [privacy@inkstead.app] لتسأل عما نحتفظ به، أو لتصحيحه أو حذفه. ويمكنك أيضًا تقديم
شكوى إلى هيئة حماية البيانات في بلدك.

### التغييرات

إذا تغيّرت هذه السياسة، تُنشر النسخة الجديدة هنا بتاريخ جديد، ويظهر في التطبيق أي تغيير فيما يغادر جهازك قبل أن يسري.

### التواصل

[اسم المسؤول عن البيانات، العنوان] — [privacy@inkstead.app]

---

## Notes

The sources, on main 53315cc0, for each claim. The Rust core is `core/crates/inkstead-core/src/`.

| Claim | Where |
|---|---|
| Library of plain files in a folder the user chooses | README.md:3, 12 |
| No URLSession in the Apple app; all HTTP through the core's reqwest | `core/crates/inkstead-core/Cargo.toml`:24-30 |
| No analytics, no tracking | `apple/Inkstead/Settings/SettingsGroups.swift`:921; `docs/spec/08-sync.md`:1582; `apple/Inkstead/Resources/PrivacyInfo.xcprivacy`:16-19 |
| On-device speech on Apple (`requiresOnDeviceRecognition`) | `apple/Inkstead/Speech/SystemSpeechEngine.swift`:9, 68, 80 |
| OCR with Apple Vision on device | `apple/Inkstead/Core/CoreAdapter+Math.swift`:163, 232 |
| Search index on device (SQLite FTS5) | `index/mod.rs` |
| Encryption of notes (age X25519, scrypt-wrapped identity) | `vault/mod.rs`:3-10, 576-615 |
| Sync end-to-end encrypted (dryoc) | `sync/crypto.rs`:3-10 |
| Same Wi-Fi via Bonjour `_inkstead._tcp` | `apple/Inkstead/Info.plist`:23-25 |
| Cloud folders: Google (`drive.appdata` only), Dropbox, Microsoft | `sync/cloud/oauth.rs`:34-52, 176 |
| WebDAV, Nextcloud | `backup/webdav.rs`, `backup/nextcloud.rs` |
| Crash reports: default Ask, sent only on Send or "always" | `crash/mod.rs`:8-10, 49, 83, 89-95 |
| Crash report contents, 50 log lines of event names and codes | `crash/send.rs`:116-160; `crash/mod.rs`:54 |
| Scrubbing of text, paths, URLs, emails, ids | `crash/scrub.rs`:3-19 |
| At most 5 reports, 5 MB | `crash/mod.rs`:56-58 |
| Email instead (`crashes@inkstead.app`) | `crash/mod.rs`:72-75 |
| Crash server in Germany, 90 days, no IP addresses | ROADMAP.md:483-487 (planned, not yet in a release build) |
| AI off by default; external only for OpenAI-compatible and own server | `ai/config.rs`:21-36, 60-62 |
| Consent before each external request, kept in memory only | `ai/config.rs`:172-182; `ai/consent.rs`:3-4; `apple/Inkstead/AI/AIViews.swift`:227 |
| #private, excluded folders, encrypted and locked notes never sent | `ai/exclude.rs`:3-10 |
| API key in the Keychain, not synchronizable | `apple/Inkstead/AI/AIBasics.swift`:36-46; `ai/http.rs`:7-8 |
| System model on device (FoundationModels; Gemini Nano on Android) | `apple/Inkstead/AI/Engines/SystemModel.swift`:6, 58; `android/app/build.gradle.kts`:657-658 |
| Web notes fetched once, anonymously, no cookies; private addresses refused | `document/webnote.rs`:15-17, 50, 78-132, 162-174 |
| Web PDF in a non-persistent web view | `apple/Inkstead/Documents/DocumentImport.swift`:70-74 |
| Models and fonts from GitHub releases, signature checked | `speech/models.rs`:12-16, 47-48; `fonts.rs`:12-13, 44-45 |
| OneNote import through Microsoft Graph | `exchange/graph.rs`:68-70 |
| ML Kit models from Google on the Play build; F-Droid has no Google code | `android/app/build.gradle.kts`:34-38, 650-661; `MlKitInkReader.kt`:18-20, 60 |
| Permissions and their reasons | `apple/project.yml`:122-134; `android/app/src/main/AndroidManifest.xml`:7-32; `harmony/entry/src/main/module.json5`:21-58 |
| Inkstead Sync account and payment (spec only, not built) | `docs/spec/08-sync.md`:951; ROADMAP.md:274, 488 |

## Questions for Ali

1. **Who is the data controller,** and which address goes in the policy? The code has only `crashes@inkstead.app`;
   is `privacy@inkstead.app` the address to publish?
2. **The crash server:** ROADMAP.md:483-487 plans self-hosted GlitchTip in Germany, 90 days, no IP addresses. Is that
   final? Until it runs, release builds have no crash DSN, so only email sending works.
3. **Inkstead Sync account:** what can people do themselves (export, delete the account, "Download my data" and
   "Delete everything" from spec 08-sync.md:1585)? How long is data kept after a subscription ends?
4. **Crash setting default:** the spec says "off (asked at the first crash)" (08-sync.md:1589), the code says "Ask".
   The policy follows the code ("asks you the next time"). Which is right?
5. **Android backups:** `android:allowBackup="true"` with no data extraction rules (AndroidManifest.xml:47), while the
   spec says caches stay out of system backups (08-sync.md:1586). Should the policy mention Android's own backup, or
   should the manifest change first?
6. **ML Kit on the Google Play build:** Google's ML Kit can send its own diagnostics to Google (this is from Google's
   documentation, not from the repo). Do we turn that off, or say it in the policy?
7. **Web search engine:** "Search the web" opens Bing on HarmonyOS and DuckDuckGo in the core's tests. Is there a
   setting, and should the policy name the engine?
8. **Age rating and students:** is Inkstead offered to schools or to children under 13 (16 in some EU countries)?
   That changes the Children section and the store's age rating.
9. **Where it is published:** the spec expects `docs/privacy.md` (08-sync.md:1596) and the Google consent screen needs
   a public URL (ROADMAP.md:472-474). Is `inkstead.app/privacy` the address?
