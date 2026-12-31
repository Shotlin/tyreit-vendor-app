# Setting up Tyre It Partner for real dealers

These steps use your own accounts and keys, so only you can do them. Nothing here has been done for you.

## 1. The signing key (needed before the Play Store)

This key proves an update really comes from you. **If it is lost, you cannot update the app the same
way again**, so keep a copy somewhere safe (not in this project, not in git).

Run these in PowerShell. The second one asks you to choose a password and a few details.

```powershell
New-Item -ItemType Directory -Force "$HOME\tyreit-keys"
```

```powershell
& "C:\Tools\jdk-17.0.21.1+2\bin\keytool.exe" -genkeypair -v -keystore "$HOME\tyreit-keys\tyreit-partner-upload.jks" -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

Then make a text file `C:\Users\<you>\tyreit-keys\key.properties` with these four lines (there is an
example in `flutter_app/android/key.properties.example`):

```
storeFile=tyreit-partner-upload.jks
storePassword=the password you chose
keyAlias=upload
keyPassword=the password you chose
```

Tell the build where it is (once; then open a new terminal):

```powershell
[Environment]::SetEnvironmentVariable('TYREIT_KEY_PROPERTIES', "$HOME\tyreit-keys\key.properties", 'User')
```

Without the key you can still build an APK to try the app. A Play Store bundle is refused.

## 2. The server address

The real app needs your server on the internet, with `https`. Copy
`flutter_app/config/production.example.json` to `flutter_app/config/production.json` and put your
address in it. **Without this file the app runs on sample data**: no real orders.

Build the Play Store file (run inside `flutter_app`):

```powershell
flutter build appbundle --release --dart-define-from-file=config/production.json
```

Or an APK to hand to a dealer directly:

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --dart-define-from-file=config/production.json
```

## 3. Ringing when the app is closed, and crash reports (Firebase)

The app is ready for this. **Until you do these steps it rings only while it is open**, and no crash
is reported. Firebase's messaging and Crashlytics are free.

1. Make a project at <https://console.firebase.google.com>.
2. Add an Android app with the package name `com.tyreit.partner` and download `google-services.json`.
3. Put that file in `flutter_app/android/app/`. Git ignores it. Keep it that way.
4. In the console, open **Crashlytics** once and switch it on.
5. For the server: Project settings, **Service accounts**, generate a new private key. Keep that file
   outside every project folder, and give the server `PUSH_PROVIDER=fcm` and
   `FIREBASE_SERVICE_ACCOUNT_FILE=<its full path>`. Never put it in the app or in git.
6. Build the APK again (step 2) and install it.

Then check it on a real phone, with the app signed in to your server:

1. Profile, **Make orders ring**. Nothing should show a red cross.
2. Lock the phone and press **Test from Tyre It**, or place a test order. The screen should light up
   and ring within a few seconds.

The server's sending to Google has only been tried against a pretend sender, so treat this first
check as a test of the server as well.

What leaves the phone with a crash report: the kind of error and the lines of code it happened in,
with the phone's model and Android version. No order or customer details. Say so in the Play Store
data safety form (crash logs and device identifiers for messaging).

## 4. Play Store

1. Make a Google Play developer account (a one-time fee).
2. Ready for you in `design/store/`: the app icon, the banner, six screenshots and the text of the listing
   (`listing.md`, English and Hindi). You must still give: a privacy policy web page, the data safety form,
   a support email, and a demo dealer sign-in for Google's reviewers.
3. Upload the `.aab` file from step 2 to a testing track first. New personal accounts may have to run a
   closed test with several testers before going live; check the current rule in Play Console.

## 5. Before the app's bills are used for real sales: show them to your accountant

The app can make each dealer's GST bill. **No chartered accountant (CA) has checked the rates or the
layout.** Make one bill on a test order, give it to your CA, and ask about these:

1. Every GST rate and HSN code (the list is in the backend's `docs/GST.md`). The rate for tyres went
   from 28% to 18% in September 2025; tractor tyres and tubes are 5%. Some of the others were only
   found on websites that are not official.
2. As a marketplace you may have to collect GST TCS and deduct income-tax TDS from dealers. **Neither
   is built.**
3. When a discount code is used, the bill shows the full price and Tyre It pays the difference. Is
   that right?
4. No credit note is made after a return or cancellation. The dealer has to make it.
5. Is a photo of a signature or stamp enough as the signature?
6. Only the customer's copy of the bill is printed.
7. Dealers who must use e-invoicing have to make that bill in their own software and upload it.
8. The GSTIN is checked for its form only, not against the GST portal.
9. The bill for fitting work has no PDF yet.

If something is wrong, rates and codes can be changed on the server without a new app. A bill already
made never changes.

## 6. WhatsApp alerts (when you want real messages)

A dealer turns these on under **Help > WhatsApp alerts**. Until you connect a WhatsApp Business
account the server only pretends to send, and the app says so ("Test mode").

To make them real you need a Meta Business account, a phone number that is not already on WhatsApp, and
Meta's approval of the message texts. Meta charges for messages. The steps are in
`Tyre It Backend/docs/WHATSAPP.md`; the keys go on the server only, never into the app or git. Nothing has
been sent to a real phone yet.

## Still to be done before real dealers

- A real server with real SMS codes, payments and file storage.
- A test on a real Android phone: camera, choosing a PDF, how loud the ring is, whether an order
  fills a locked screen, scanning a tyre's barcode, and reading the size and week number from a tyre.
  None of this has been tried. The scanner and the text reader come from Google Play services, which
  downloads them once, so the phone needs internet the first time.
