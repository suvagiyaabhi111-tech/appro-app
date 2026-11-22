import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/demo_data.dart';
import 'data/firebase/firebase_login.dart';
import 'data/firebase/firestore_repository.dart';
import 'data/memory_repository.dart';
import 'firebase_options.dart';

/// Build with --dart-define=APPRO_DEMO=true for the try-out app with sample
/// data and no Firebase.
const bool demoBuild = bool.fromEnvironment('APPRO_DEMO');

/// Build with --dart-define=APPRO_EMULATOR=true to use the Firebase emulators
/// on this computer instead of the real project (for checks only).
const bool emulatorBuild = bool.fromEnvironment('APPRO_EMULATOR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (demoBuild) {
    final repo = demoRepository();
    runApp(ApproApp(repo: repo, auth: MemoryAuth(repo), demo: true));
    return;
  }
  const options = kIsWeb ? approWebOptions : approFirebaseOptions;
  await Firebase.initializeApp(options: options);
  final db = FirebaseFirestore.instance;
  if (emulatorBuild) {
    SemanticsBinding.instance.ensureSemantics();
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
    db.useFirestoreEmulator(emulatorHost, 8080);
  }
  final backend = FirebaseAuthBackend(FirebaseAuth.instance, options, useEmulator: emulatorBuild);
  final repo = FirestoreRepository(db, createLogin: backend.createLogin);
  final login = FirebaseLogin(db: db, backend: backend, repo: repo);
  runApp(ApproRoot(repo: repo, auth: login));
  await login.start();
}
