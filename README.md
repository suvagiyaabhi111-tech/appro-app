# APPRO

An Android app for APPRO Bath Accessories. It keeps track of raw material and
vendor parts, shows how many of each product the stock can make, sends jobs to
outside workers, and records the pieces they hand back. The owner also sees
what each worker is owed. The app is in English and Gujarati.

There are two kinds of login, both with a mobile number and a 4-digit PIN:

- **Owner:** stock, purchases, products and their recipes, workers, jobs, and pay.
- **Worker:** only their own jobs and piece counts. Workers never see money.

## Status

This is the first version. It runs on made-up demo data that lives only in
the phone's memory, so nothing is saved when the app closes. Shared live data
(Firebase) comes next, so the owner's phone and the workers' phones see the
same jobs.

## Install the test build

Every push builds a test APK. The newest one is on the
[test-build release](../../releases/tag/test-build).

1. On your Android phone, sign in to GitHub in the browser and open that page.
2. Tap **APPRO-test.apk** and open the download.
3. If asked, allow the browser to install apps.

A newer test build installs over the older one.

Demo logins:

| Who | Mobile | PIN |
| --- | --- | --- |
| Owner (Abhishek) | 98000 00001 | 1111 |
| Ramesh | 98000 00002 | 2222 |
| Suresh | 98000 00003 | 3333 |
| Mahesh | 98000 00004 | 4444 |

## How the numbers work

- **Stock** = everything bought (including opening stock) minus the material sent out with jobs.
- **Recipe:** for material in kg or sheets, the owner enters pieces per kg or per sheet.
  For parts counted in pieces, the owner enters parts per finished piece.
- **Can make** = the smallest number any recipe material allows. The app names
  the material that runs out first.
- **Pending with a worker** = pieces issued minus good and damaged pieces the owner has confirmed.
- **Pay** = good pieces × the worker's rate for that size. Damaged pieces are paid only
  when the owner ticks the box while confirming.
- Money is stored as whole paise.

## For developers

Flutter 3.47.9 (Dart 3.13).

```sh
flutter pub get
flutter gen-l10n          # makes lib/l10n/app_localizations*.dart
flutter analyze
flutter test
flutter run               # needs an Android phone or emulator
```

Where things are:

| Path | What |
| --- | --- |
| `lib/models/` | Data types: users, materials, purchases, products, jobs, hand-ins, pay |
| `lib/logic/` | Sums (can make, material needed, pay) and number, money and date formats |
| `lib/data/` | `AppRepository` (all reads and changes), the in-memory version, and demo data |
| `lib/ui/admin/` | Owner screens |
| `lib/ui/worker/` | Worker screens |
| `lib/ui/widgets.dart`, `theme.dart` | Shared pieces and APPRO colours |
| `tool/strings.tsv` | Every text in English and Gujarati |
| `tool/make_icons.py` | App icon, start-up logo and Play Store pictures from the logo |
| `tool/screenshots/` | Renders the main screens with real fonts, for design review |
| `store/` | Play Store icon and feature graphic |

### Texts

All texts live in `tool/strings.tsv`: key, English, Gujarati, separated by tabs.
After changing it, run `python3 tool/gen_l10n.py` to rewrite `lib/l10n/*.arb`.
Do not edit the `.arb` files by hand; the build checks they match.

### Signing

Test builds are signed with `android/app/test-signing.jks`, which is in the
repository on purpose so updates install over each other. The Play Store upload
key will be separate and kept out of the repository.
