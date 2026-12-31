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
flutter build apk --release --dart-define-from-file=config/production.json
```

## 3. Ringing when the app is closed (Firebase)

**Not built yet.** Today the app rings only while it is open. When it is built you will need to:

1. Make a free project at <https://console.firebase.google.com>.
2. Add an Android app with the package name `com.tyreit.partner` and download `google-services.json`.
3. Put that file in `flutter_app/android/app/`. Do not add it to git.
4. Make a service account key for the server. The backend's setup notes will say where it goes.

## 4. Play Store

1. Make a Google Play developer account (a one-time fee).
2. You need: a privacy policy web page, the data safety form, screenshots and a short description.
3. Upload the `.aab` file from step 2 to a testing track first. New personal accounts may have to run a
   closed test with several testers before going live; check the current rule in Play Console.

## Still to be done before real dealers

- A real server with real SMS codes, payments and file storage.
- A test on a real Android phone: camera, choosing a PDF, and how loud the ring is.
