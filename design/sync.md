# Sync and devices

The one design of Settings › Sync and devices (flow 7) on iPad, Android and HarmonyOS. The behavior is in
the spec (SYN-06, SYN-09, SYN-17, SYN-29); this page says what the screen shows and in which order.

## Sync off

From the top:

1. **Status card**: an icon, "Sync is off" and one line: "Your notes are saved as files on this device. Turn on
   sync to have them on your other tablets and phones too, within a second of writing."
2. Group label **This is my first device**, then the title **Choose how to sync** and the ways to sync, each
   with an icon, a name and speed and price in a few words:
   - Inkstead Sync (shown, not available until the hosted service exists),
   - Your own cloud (Google Drive, OneDrive, Dropbox; iCloud only between Apple devices),
   - Your own server,
   - Same Wi-Fi only.

   Under them: "Every option is end-to-end encrypted. Nobody, including us, can read your notes." A way that
   this build cannot offer is dimmed with the reason, never hidden.
3. Group label **I use Inkstead on another device**:
   - Join a library from another device (scan the code that Add a device shows there, or type it),
   - Restore with a recovery code ("When you no longer have your other devices").

Choosing a way opens what it needs (the provider's sign-in, the server address, the device name) and one
"Turn on sync" button. Inkstead Sync stays dimmed ("Not available yet") until the hosted service exists; there
are no plan or purchase screens. The iPad opens it as a page of its own, as every row of an iPad settings list does;
Android and HarmonyOS open it under the list. The words, the order and the parts are the same.

## First run

The first run ends on **Choose how to sync** (Step 3 of 3, Choose A4), with **Not now** at the top: the same four
ways as cards with a radio (Own cloud shows the providers as chips and the folder note while it is chosen), the
promise line, and one button that names the choice: "Continue with Google Drive", "Connect a server", "Use same
Wi-Fi only". A dimmed way cannot be picked. The button opens what the way needs in Sync and devices (the
provider's sign-in, the server address, or the device name with "Use same Wi-Fi only"). Without any provider in
the build, the choice starts on Same Wi-Fi only. The first run's "From another device" opens this page.

## Sync on

1. **Change method** at the top: the ways in use (same Wi-Fi, your own cloud) with their own switches, and the
   clouds that can be added.
2. Status card: the state as a badge with the last sync, "Your 4 devices are in step" (or what is going on), the
   ways with "end-to-end encrypted", Sync now, and the devices diagram from the platforms the app knows.
3. **Devices**: this device first ("This iPad"), then the others with a dot and when they were last seen; a
   device opens Revoke; Add a device.
4. Shared libraries (where the build has them): Share library.
5. **Options**: "Tell me when sync stops" (after a day offline with unsent changes; on this device), the
   recovery code, Diagnostics ("Connection test, export a log without content"), Turn off sync on this device
   (asks first).

On a wide page Devices and Options stand side by side, under the status card.

Left out until the app can do them: "Attachments and audio: Wi-Fi only / Always" (the core moves blobs on every
transport and has no metered-network rule) and "Keep everything offline" (every notebook already is a file on
the device; nothing is downloaded on demand). The storage used ("41.6 GB of 500 GB") is not reported by the core,
so neither the card nor the popover shows it.

## Status popover

Tapping the sync card at the foot of the sidebar (Status A1): the state with its icon and line ("Everything
sent and received, just now"), the rows Sync ("Own cloud · Google Drive", "Own server", "Same Wi-Fi only"),
Connection and Waiting to send, Your devices with a dot (green when seen in the last five minutes) and last
seen, then Add device and Sync settings. Android and HarmonyOS use their anchored popup or a sheet.

## Add a device and joining

Add a device (Pair A1): the QR code with the mark in its middle, the countdown ring with "Works once, for the
next 5 minutes · waiting for a scan…", "Scan this code with your other tablet" and three numbered steps, then
"Can't scan? Use a typed code instead" and Done at the foot. When a device answers (Pair A2), the request takes
the steps' place beside the code: Code shown, "Galaxy Tab scanned it", Waiting for you to confirm; "Galaxy Tab
wants to join" with the six digits in boxes, "Add Galaxy Tab" and "Not mine", and "Nothing is shared until you
tap Add…".

Joining (Set up this tablet): the camera frame with "Point at the code on your other tablet" and "The camera is
only used to read the code" beside "Pair with your other tablet" and three steps that tick as they happen; once
the code is read, the six digits and "Waiting for you to tap Add on your other tablet". The prototype's "six
words" are a typed code here ("Can't scan? Enter the code"): the core's offer is a code of eight groups, and
words would need the same word list in the core on all three apps.

### Through your own cloud (provisional, waiting for Ali)

Without a server the code above works over the same Wi-Fi only. A library that syncs only through a cloud folder
(iCloud, Google Drive, OneDrive, Dropbox) adds a device through that folder (SYN-29), so Add a device shows these
steps in place of the code, with the code as a choice:

| | EN | NL | AR |
|---|---|---|---|
| Title | Add a device through iCloud | Apparaat toevoegen via iCloud | إضافة جهاز عبر iCloud |
| Line | Your notes reach your other devices through iCloud. A device joins from there, and you say yes here. | Je notities komen via iCloud op je andere apparaten. Een apparaat koppelt zich daar, en hier zeg je ja. | تصل ملاحظاتك إلى أجهزتك الأخرى عبر iCloud. ينضم الجهاز من هناك، وتوافق أنت هنا. |
| 1 (iCloud) | Sign in with the same Apple ID on the other iPad or iPhone · With iCloud Drive on, in the Settings app. | Log op de andere iPad of iPhone in met dezelfde Apple ID · Met iCloud Drive aan, in de app Instellingen. | سجّل الدخول بنفس Apple ID على جهاز iPad أو iPhone الآخر · مع تشغيل iCloud Drive، في تطبيق الإعدادات. |
| 1 (other cloud) | Sign in to Dropbox on the other device · With the same account as on this one. | Log op het andere apparaat in bij Dropbox · Met hetzelfde account als op dit apparaat. | سجّل الدخول إلى Dropbox على الجهاز الآخر · بالحساب نفسه الموجود على هذا الجهاز. |
| 2 | Open Inkstead there and tap “Join through your own cloud” · In Settings › Sync and devices, then choose iCloud. | Open daar Inkstead en tik op ‘Koppelen via je eigen cloud’ · In Instellingen › Synchronisatie en apparaten, kies dan iCloud. | افتح Inkstead هناك واضغط ”الانضمام عبر سحابتك الخاصة“ · في الإعدادات › المزامنة والأجهزة، ثم اختر iCloud. |
| 3 | Tap Add here when it asks · This device shows the other one's name with six digits. Check that both screens show the same digits. | Tik hier op Toevoegen als het vraagt · Dit apparaat toont de naam van het andere met zes cijfers. Controleer dat beide schermen dezelfde cijfers tonen. | اضغط إضافة هنا عندما يُطلب ذلك · يعرض هذا الجهاز اسم الجهاز الآخر مع ستة أرقام. تحقّق من أن الشاشتين تعرضان الأرقام نفسها. |
| Choice | Same Wi-Fi? Scan a code instead | Zelfde wifi? Scan dan een code | شبكة Wi-Fi نفسها؟ امسح رمزًا بدلًا من ذلك |

Under Devices (provisional, waiting for Ali): a device that asked to join and still waits shows first, "Waiting for
you" over "Lab iPhone wants to join" (NL "Wacht op jou", "Lab iPhone wil meedoen"; AR "بانتظارك"، "يريد Lab iPhone
الانضمام"); it opens the same question as the prompt. While this device is the only one, the footer says "Only this
iPad so far. Add a device to sync with your iPhone or Mac." (iPhone: "…this iPhone… with your iPad or Mac."; NL "Nog
alleen deze iPad. Voeg een apparaat toe om met je iPhone of Mac te synchroniseren."; AR "هذا الـ iPad فقط حتى الآن.
أضف جهازًا للمزامنة مع iPhone أو Mac.").

## Words

Add a device on the old device says what to tap on the new one: "Join a library from another device", in
Settings › Sync and devices. That row has the same name on all three apps.
