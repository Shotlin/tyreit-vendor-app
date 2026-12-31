# What the research changes (31 December 2026)

Short on purpose. Web search only; no dealer was interviewed.

## What we found, and where it goes

| Finding | What we do | Stage |
|---|---|---|
| Swiggy rings new orders with their own tone ([partner FAQ](https://partner.swiggy.com/PartnerFAQ)). | Keep our own order sound, ring until answered, then tell the office. | 1 |
| Swiggy partners can switch off for as little as 30 minutes and set when they reopen ([app release notes](https://www.apkmirror.com/apk/swiggy/swiggy-partner-app/swiggy-partner-app-5-25-1-release/)). | "Closed" offers 30 minutes, 1 hour, rest of today, or a date. It always reopens by itself. | 1 |
| From Android 14, the full-screen (call-style) alert is given by default only to calling and alarm apps; others must ask the user ([Play help](https://support.google.com/googleplay/android-developer/answer/13392821?hl=en), [Android](https://source.android.com/docs/core/permissions/fsi-limits)). | The setup check asks for it. If refused, a loud notification on its own channel still rings. Play needs a declaration for this permission. | 1 |
| Android 15 allows a "data sync" background service only 6 hours in 24 ([Android](https://developer.android.com/develop/background-work/services/fgs/timeout)). | **A background service is not a sound fallback**: a shop is open longer than 6 hours. Push (Firebase) is the real answer. Until then, offer "keep the screen on at the counter". | 1 |
| Xiaomi, Oppo, Realme and Vivo phones stop apps to save battery ([Don't kill my app](https://dontkillmyapp.com/xiaomi), [Braze](https://braze.com/docs/user_guide/channels/push/best_practices/chinese_push_deliverability)). | A guided check with the steps for the dealer's own phone brand, and a "ring me now" test. | 1 |
| Meesho shows sellers the next payment and reason codes ([Meesho](https://supplier.meesho.com/learning-hub/lessons/how-to-understand-first-payments)). | Every coming payment shows its date; a held one says why in plain words. | 2 |

## Not found

- Nothing reliable on what Indian tyre dealers use or complain about. Ask the first five dealers: how they
  bill today, how they count stock, and what annoys them about payments.
- Nothing on how seller apps handle shop helpers. Stage 3 follows the plan: a helper never sees money.
- Whether Play would accept another kind of background service for order alerts. Not needed if we use push.
