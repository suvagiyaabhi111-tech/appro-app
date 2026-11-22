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
```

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
