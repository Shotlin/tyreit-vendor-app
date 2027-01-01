# Tyre It Partner

**To install the whole system on a server, follow [DEPLOY.md in tyreit-backend](https://github.com/Shotlin/tyreit-backend/blob/main/docs/DEPLOY.md).** It is a test system today; [LAUNCH.md](https://github.com/Shotlin/tyreit-backend/blob/main/docs/LAUNCH.md) lists what real orders still need.

The app for Tyre It's service partners (tyre dealers): a website and an Android app from one
Flutter codebase, in English and Hindi.

## What a dealer does with it

| Screen | Tasks |
|---|---|
| Ringing page | New order, stock question, change, cancellation, return. Deadline on top, one green button. |
| Today | Open or closed, the next thing to do for each order, and the vehicles booked for fitting. |
| Orders | Accept → add bill → pack and photograph → give tyres with the 4-digit code. |
| Stock | − and + per tyre, check old counts one by one, many at once from a sheet, add a tyre. |
| Sold at the counter | Tap the tyre, press Sold; undo from the list. (Android) scan its barcode or read the size with the camera. |
| Part of an order | "I have only some": accept the tyres in the shop, the rest goes back to Tyre It. |
| My helpers | The owner lets a worker sign in. A helper takes orders and counts stock and sees no money. |
| My shop’s numbers | What is running out, what sells, how fast orders are answered, in plain sentences. No money in it. |
| WhatsApp alerts | A message for each new order. Test mode (nothing is sent) until a WhatsApp Business account is connected. |
| Warranty claim | Photos, the tyre, what is wrong, the week number; then where the claim stands. |
| Shop hours | Close for a while, weekly hours and holidays. |
| Make orders ring | (Android) The phone settings that decide whether an order rings, and a test. |
| Money | What is coming and on which date (or why it waits), what was paid, statement, bills. |
| GST bill | Set up once; then two taps make an order's bill as a PDF, ready to share. A shop's own bill can still be sent. |
| Returns | Once Tyre It approves a replacement or return: take the old tyre back and say how it is. |
| Help | Call or write to Tyre It, shop details, language, ring. |

## Run it

All commands are run in `flutter_app/`. Flutter is at `C:\Tools\flutter`.

```powershell
flutter run -d chrome --web-port 5300
```

Without an address the app runs in **sample mode**: a pretend server inside the app, with sample
orders and a "Practice" box under Help that makes new orders, changes and cancellations happen.
Sign in with `9000000102`, code `246810`.

To use the backend (`../Tyre It Backend`, port 4400):

```powershell
flutter run -d chrome --web-port 5300 --dart-define=API_URL=http://localhost:4400
```

## Test

```powershell
flutter test
```

```powershell
flutter test test/live_test.dart --dart-define=LIVE_API=http://localhost:4400
```

The second one needs the backend running; it only signs in and reads.

To work real orders (accept, bill, hand over, deliver, reject, replacement), make some in the backend
with `node scripts/demo-orders.ts`, then run this. It changes that server’s data:

```powershell
flutter test test/live_orders_test.dart --dart-define=LIVE_ORDERS=http://localhost:4400
```

```powershell
flutter test test/live_stage1_test.dart --dart-define=LIVE_STAGE1=http://localhost:4400
```

That one tries stock changes, the changes feed, open and closed, bookings and phone registration,
and puts the test shop back as it was.

```powershell
flutter test test/live_stage2_test.dart --dart-define=LIVE_STAGE2=http://localhost:4400
```

That one sets up the test shop's bill and makes a real one for a waiting order, which cannot be undone.

```powershell
flutter test test/live_stage3_test.dart --dart-define=LIVE_STAGE3=http://localhost:4400
```

That one does a counter sale and takes it back, saves a barcode, adds and removes a helper, and accepts
part of a waiting order. The server gives a number three sign-in codes in ten minutes; to use another
demo dealer add `--dart-define=LIVE_DEALER=+919000000103`.

`test/live_stage4_test.dart` (with `LIVE_STAGE4`) reads the shop's numbers, turns WhatsApp alerts on and
off, and sends one warranty claim.

`python test/fixtures/make.py` rebuilds the samples in `test/fixtures/contract.json` after the
contract changes.

The walkthrough does each main task in the built website on a 360×740 screen and saves a picture
of every step (it uses the Playwright installed in the customer app's `app/` folder):

```powershell
node webtest/walk.mjs en 360 740
```

```powershell
node webtest/walk.mjs hi 360 740
```

## Build

```powershell
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run
```

```powershell
flutter build apk --release --target-platform android-arm64,android-arm
```

Set `--dart-define=API_URL=https://…` for a build that talks to a real server. A release APK
does not allow plain `http://` addresses.

`deliver/` (not in git) holds `TyreItPartner.apk` and `TyreItPartner-website.zip`, both built in sample
mode.

## Not ready for real use yet

- The GST rates and the bill layout have not been checked by an accountant ([SETUP.md](SETUP.md) step 5).
- The phone rings only while the app is open, until the owner's Firebase file is added
  ([SETUP.md](SETUP.md)). The ring itself has not been tried on a real phone.
- The APK in `deliver/` is signed for trying out only. For the Play Store make your own key: [SETUP.md](SETUP.md).
- The logo and icon are the customer app’s new 3D tyre ones; the user has not reviewed them yet.
- Not run on a real Android phone: camera, file picker, ring volume, the locked-screen alert, the barcode
  scanner, and reading a size or week number from a tyre (black lettering on black rubber may often fail).

Version 2 is being built in stages (`../coordination/vendor-v2.md`); what the research changed is in
[RESEARCH.md](RESEARCH.md).

## Images

`design/tyres-sheet.png` was generated with the Codex image bridge and cut into
`flutter_app/assets/img/` by `design/cut.py`. `design/icon.py` draws the app icon from the customer app’s logo tyre,
and the splash screen and store icon with it.

The app's own icons and the pictures on empty and error pages are `design/icons-sheet.png` and
`design/states-sheet.png`, generated the same way and cut by `design/cut_art.py`. The store banner is
`design/feature.py`. Store screenshots: `SCALE=3 STORE=1 node walk.mjs en 360 720` in `flutter_app/webtest`
after a web build.

`test/large_text_test.dart` opens every main screen at 360 px with the largest text the app allows (130%).
