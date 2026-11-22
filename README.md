# APPRO

An Android app for APPRO Bath Accessories. It keeps track of raw material and
vendor parts, shows how many of each product the stock can make, sends jobs to
outside workers, and records the pieces they hand back. The owner also sees
what each worker is owed. The app is in English and Gujarati.

There are two kinds of login, both with a mobile number and a PIN:

- **Owner** (6-digit PIN): stock, purchases, products and their recipes, workers, jobs, and pay.
- **Worker** (4-digit PIN): only their own jobs and piece counts. Workers never see money.

## Status

The app keeps its records in Firebase (project `appro-c2352`), so the owner's
phone and the workers' phones share the same jobs and counts. Changes made
without internet are kept on the phone and sent when it is back online.
Next: Google Play (see [Google Play](#google-play)).

## Install the test build

Every push builds a test APK. The newest one is on the
[test-build release](../../releases/tag/test-build).

1. On your Android phone, sign in to GitHub in the browser and open that page.
2. Tap **APPRO-test.apk** and open the download.
3. If asked, allow the browser to install apps.

A newer test build installs over the older one. The very first test build
had a different app ID (`com.appro.appro`); uninstall it before installing a
newer one.

### First use

1. In the Firebase console, open **Firestore Database > Rules**, replace
   everything with the contents of [`firestore.rules`](firestore.rules), and
   press **Publish**. Do this again whenever that file changes.
2. Open the app. Until the owner exists, the sign-in screen shows **First
   time? Set up the owner's login**. Enter the owner's name, mobile number and
   a 6-digit PIN.
3. Add workers in the **Workers** tab. The app suggests a 4-digit PIN for each
   worker and shows the login details to pass on.

Only one owner can be set up. If the owner forgets the PIN: in the Firebase
console open **Firestore Database > Data > config**, delete the `owner`
document, then set up the owner again in the app (straight away, because until
then anyone with the app could). Workers and records stay as they are.

### Web version (for testing)

The final app is for Android. For testing on an iPhone or a computer, the same
app runs in a browser at <https://suvagiyaabhi111-tech.github.io/appro-test-web/>,
with the same records and logins. In Safari, tap **Share > Add to Home Screen**
to open it like an app.

To publish a new web version, build it and push the contents of `build/web`
(with an empty `.nojekyll` file) to the `main` branch of the public repository
`suvagiyaabhi111-tech/appro-test-web`, which GitHub Pages serves:

```sh
flutter build web --release --no-web-resources-cdn --base-href /appro-test-web/
```

The web version serves its own copy of the Firebase JS SDK from
`web/firebasejs/` (see the README there).

### Try-out build

`flutter run --dart-define=APPRO_DEMO=true` runs the app on made-up sample
data in the phone's memory, with these logins. In the real app the same
logins open the same sample data (for Google Play's reviewers, see below):

| Who | Mobile | PIN |
| --- | --- | --- |
| Owner (Abhishek) | 98000 00001 | 111111 |
| Ramesh | 98000 00002 | 2222 |
| Suresh | 98000 00003 | 3333 |
| Mahesh | 98000 00004 | 4444 |

## Google Play

The app goes on Google Play from a personal developer account, which needs a
closed test (at least 12 testers for 14 days in a row) before it can go public.

- **App bundle:** every build also makes `APPRO-play.aab`, the file Play
  takes. Builds from `main` publish it as the
  [play-bundle release](../../releases/tag/play-bundle). Its version code is
  the build's run number, so each upload is higher than the last; the version
  name comes from `pubspec.yaml`.
- **Signing:** Google signs the app that phones get with its own key (Play App
  Signing, the default for new apps). The bundle is signed with
  `android/app/test-signing.jks` as the upload key. That key is in this private
  repository, but uploading still needs the owner's Play Console login. To use
  a separate secret upload key later, make one, sign with it from a file kept
  out of git, and ask Google for an upload key reset in Play Console
  (**Test and release > App integrity**).
- **Phones with the test APK:** the Play app has the same app ID but Google's
  signature, so uninstall the test APK first (records are in Firebase, nothing
  is lost; sign in again).
- **Review login:** Google's reviewers sign in with the owner's sample login
  (98000 00001, PIN 111111) or a worker's (98000 00002, PIN 2222). In the real
  app these open the sample data, kept on the phone only, because no real
  account has them; a real account with the same number and PIN would win.
  Keep these numbers for the sample (`lib/data/demo_data.dart`).
- **Privacy policy and account deletion:** `web/privacy.html` and
  `web/delete-account.html`, in English (`#en`) and Gujarati (`#gu`). They are
  published with the web version, at
  <https://suvagiyaabhi111-tech.github.io/appro-test-web/privacy.html> and
  <https://suvagiyaabhi111-tech.github.io/appro-test-web/delete-account.html>
  (`lib/logic/links.dart`). The app links to both from the ⋮ menu, and to the
  privacy policy from the sign-in screen. If the app starts keeping new
  personal details, update both pages and Play's Data safety answers.
- **Store pictures:** `store/` has the 512 × 512 icon, the 1024 × 500 feature
  graphic, and phone screenshots in English and Gujarati
  (`store/screenshots/`, made by `tool/screenshots/play_store_test.dart` and
  `tool/store_screenshots.py`).

### Deleting someone's account

When someone asks (see `web/delete-account.html`), within 30 days:

1. In the app, open the worker in **Workers**, tap **⋮ > Edit details**, switch
   **Login on** off and save.
2. In the Firebase console, **Authentication > Users**: search for their mobile
   number and delete every account that starts with it (one per PIN they had).
3. **Firestore Database > Data > users >** their record: set `mobile` to an
   empty text. In **logins**, delete the records whose `userId` is theirs.
4. Reply to say it is done. Their name stays on past jobs and pay, which are
   business records.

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

cd tool/rules-test && npm ci && npm test   # checks firestore.rules; needs Java 21
```

`--dart-define=APPRO_EMULATOR=true` makes a build that uses the Firebase
emulators on the same computer (`npx firebase emulators:start --only auth,firestore
--project appro-c2352 --config ../../firebase.json` from `tool/rules-test`),
for checking sign-in and setup without touching the real records.

Where things are:

| Path | What |
| --- | --- |
| `lib/models/` | Data types: users, materials, purchases, products, jobs, hand-ins, pay |
| `lib/logic/` | Sums (can make, material needed, pay) and number, money and date formats |
| `lib/data/` | `AppRepository` (all reads and changes), the in-memory version, and demo data |
| `lib/data/firebase/` | The Firestore version, sign-in with mobile + PIN, and how records are stored (`schema.dart`) |
| `firestore.rules` | Who may read and change what in Firestore; `tool/rules-test/` checks it on the emulator |
| `lib/ui/admin/` | Owner screens |
| `lib/ui/worker/` | Worker screens |
| `lib/ui/widgets.dart`, `theme.dart` | Shared pieces and APPRO colours |
| `tool/strings.tsv` | Every text in English and Gujarati |
| `tool/make_icons.py` | App icon, start-up logo and Play Store pictures from the logo |
| `tool/screenshots/` | Renders the main screens with real fonts, for design review |
| `store/` | Play Store icon, feature graphic and screenshots |
| `web/privacy.html`, `web/delete-account.html` | Privacy policy and account deletion pages (published with the web version) |

### Firebase

- **Sign-in:** each mobile number + PIN is one Firebase account
  (`<mobile>.<PIN>@appro.invalid`). `logins/{account}` says whose account it is.
  A new PIN or mobile number makes a new account and deletes the old
  `logins` record, so the old PIN stops working. The owner's phone creates
  workers' accounts through a second Firebase connection, so the owner stays
  signed in.
- **First use:** `config/owner` says who the owner is. Anyone may read it; while
  it is missing, the sign-in screen offers setup, and the rules let the first
  person create it together with their own profile and login.
- **Free plan (Spark):** 50,000 reads a day. Phones listen only to what is
  current: closed jobs older than 30 days are marked `archived` by the owner's
  phone, only the latest 60 purchases load, and a job's or worker's history
  loads only while that screen is open. Stock is kept in whole thousandths and
  pay totals in `payTotals`, both changed with increments, so nothing needs to
  re-read old records to add up.
- **Rules:** money (rates, pay, prices) is only in owner-only collections. A
  worker can read their own profile, jobs and hand-ins, change their language,
  and hand in pieces for their own open job. Only single-field queries are
  used, so no indexes need deploying.

### Texts

All texts live in `tool/strings.tsv`: key, English, Gujarati, separated by tabs.
After changing it, run `python3 tool/gen_l10n.py` to rewrite `lib/l10n/*.arb`.
Do not edit the `.arb` files by hand; the build checks they match.

### Signing

Test builds are signed with `android/app/test-signing.jks`, which is in the
repository on purpose so updates install over each other. The same key is the
Google Play upload key for now (see [Google Play](#google-play)).
