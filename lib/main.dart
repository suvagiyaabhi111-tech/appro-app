import 'package:flutter/material.dart';

import 'app.dart';
import 'data/demo_data.dart';
import 'data/memory_repository.dart';

/// The try-out build: everything runs on the phone with sample data, so you
/// can tap through both the owner's and a worker's screens. The live build
/// (Firebase, shared between phones) replaces this repository.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = demoRepository();
  runApp(ApproApp(repo: repo, auth: MemoryAuth(repo), demo: true));
}
