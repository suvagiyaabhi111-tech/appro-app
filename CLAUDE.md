# APPRO app

Flutter app (Android) for a bath-accessories workshop: stock, recipes, jobs sent
to outside workers, hand-ins, and per-piece pay. English and Gujarati. See
README.md for what the app does and how the numbers work.

## Commands

```sh
flutter pub get && flutter gen-l10n
flutter analyze
flutter test                      # unit + screen tests, about 15 s
dart format $(git ls-files '*.dart')
python3 tool/gen_l10n.py          # after editing tool/strings.tsv
python3 tool/make_icons.py        # after changing assets/images/appro_logo.png
flutter test tool/screenshots/screenshots_test.dart --update-goldens   # PNGs in tool/screenshots/shots/
flutter run --dart-define=APPRO_DEMO=true   # sample data in memory, no Firebase
cd tool/rules-test && npm ci && npm test    # firestore.rules on the emulator (needs Java 21)
flutter build web --release --no-web-resources-cdn --base-href /appro-test-web/   # web test version
```

The final app is Android. The owner tests on an iPhone with the web version,
published by pushing `build/web` (plus `.nojekyll`) to the public repo
`suvagiyaabhi111-tech/appro-test-web` (GitHub Pages). Build with
`--dart-define=APPRO_EMULATOR=true` to drive the app against local Firebase
emulators (Playwright works; semantics are on in that build).

Cloud sessions have no Android SDK, so APKs are built only by
`.github/workflows/build.yml`, which publishes the `test-build` pre-release.

## Rules

- Every user-facing text goes in `tool/strings.tsv` with both English and Gujarati.
  Never edit `lib/l10n/*.arb` by hand; CI fails if they differ from the TSV.
- Workers must never see money. Prices, rates and pay appear only on owner screens.
- Money is an `int` of paise. Format with `rupees()` (Indian grouping, ₹1,25,000).
- Screens read through `context.repo` (an `AppRepository`) and change data only
  through its async commands, which throw `AppException`.
- Every screen must fit a 360 dp wide phone in both languages at text scale 1.3;
  `test/screens_test.dart` sweeps them. Add new screens to that sweep.
- Line width is 140 (`analysis_options.yaml`); CI checks formatting.
- Data lives in Firestore (`lib/data/firebase/`). Field names are in `schema.dart`;
  `firestore.rules` and `tool/rules-test/` must match them. Anything new a worker
  can read or write needs a rule and a rules test, and money stays in owner-only
  collections. Rules are not deployed automatically: after changing
  `firestore.rules`, tell the owner to paste it again (Firestore Database > Rules > Publish).
- Both `MemoryRepository` and `FirestoreRepository` must pass `test/repository_contract_test.dart`.
- Free plan: 50k reads a day. No listener may grow with history; old records load
  only while a screen is open (`watch(RepoFocus)`). Keep write batches small
  (the rules look up `config/owner` for each write, and a batch may make 20 lookups).
