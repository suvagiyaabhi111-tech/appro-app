// The APPRO Firebase project, from the Android app's google-services.json
// (package com.approbath.app). These values are not secret: every copy of the
// app carries them. What each login may read or change is decided by
// firestore.rules.
import 'package:firebase_core/firebase_core.dart';

const FirebaseOptions approFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDf62ac5RwtEh0DjFHucyeI75lh-f4oq00',
  appId: '1:659681995468:android:79020b3ce4197e429db069',
  messagingSenderId: '659681995468',
  projectId: 'appro-c2352',
  storageBucket: 'appro-c2352.firebasestorage.app',
);

/// The same project for the web version (Safari on an iPhone, or a computer).
const FirebaseOptions approWebOptions = FirebaseOptions(
  apiKey: 'AIzaSyDf62ac5RwtEh0DjFHucyeI75lh-f4oq00',
  appId: '1:659681995468:android:79020b3ce4197e429db069',
  messagingSenderId: '659681995468',
  projectId: 'appro-c2352',
  authDomain: 'appro-c2352.firebaseapp.com',
  storageBucket: 'appro-c2352.firebasestorage.app',
);
