# Firebase JS SDK 13.3.0 (web version only)

These are the Firebase JS SDK's own browser files (npm package `firebase@13.3.0`,
Apache-2.0 licence), served with the web version instead of being fetched from
www.gstatic.com. `firebase-auth.js` and `firebase-firestore-pipelines.js` import
`./firebase-app.js` instead of the gstatic address; nothing else is changed.

`web/index.html` loads them before the app starts. The version must match
`supportedFirebaseJsSdkVersion` in the `firebase_core_web` package; after
upgrading the Firebase packages, refresh the files with
`python3 tool/vendor_firebase_js.py <version>`.
