import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (demoBuild) {
    final repo = demoRepository();
    runApp(ApproApp(repo: repo, auth: MemoryAuth(repo), demo: true));
    return;
  }
  await Firebase.initializeApp(options: approFirebaseOptions);
  final db = FirebaseFirestore.instance;
  final backend = FirebaseAuthBackend(FirebaseAuth.instance, approFirebaseOptions);
  final repo = FirestoreRepository(db, createLogin: backend.createLogin);
  final login = FirebaseLogin(db: db, backend: backend, repo: repo);
  runApp(ApproApp(repo: repo, auth: login));
  await login.start();
}
