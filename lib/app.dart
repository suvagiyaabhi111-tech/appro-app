import 'dart:async';

import 'package:flutter/material.dart';

import 'data/repository.dart';
import 'l10n/app_localizations.dart';
import 'models/models.dart';
import 'ui/admin/admin_shell.dart';
import 'ui/login_screen.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';
import 'ui/worker/worker_home.dart';

class ApproApp extends StatefulWidget {
  const ApproApp({super.key, required this.repo, required this.auth, this.demo = false, this.initialLanguage = AppLanguage.gu});

  final AppRepository repo;
  final AuthService auth;

  /// The try-out build: sample data and sample logins on the sign-in screen.
  final bool demo;

  /// Language of the sign-in screen. Most people signing in are workers.
  final AppLanguage initialLanguage;

  @override
  State<ApproApp> createState() => _ApproAppState();
}

class _ApproAppState extends State<ApproApp> {
  late final LanguageController _language = LanguageController(widget.initialLanguage);
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<AppException>? _laterErrors;
  String? _userId;
  AppLanguage? _userLanguage;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_followUser);
    _followUser();
    _laterErrors = widget.repo.laterErrors.listen(_showLaterError);
  }

  /// A change made without internet was refused once it reached the server.
  void _showLaterError(AppException error) {
    final context = _messenger.currentContext;
    if (context == null) return;
    _messenger.currentState?.showSnackBar(SnackBar(content: Text(L10n.of(context).saveFailedLater)));
  }

  /// Shows the app in the signed-in person's own language, and follows it
  /// when they change it.
  void _followUser() {
    final user = widget.auth.currentUser;
    if (user == null) {
      _userId = null;
      _userLanguage = null;
      return;
    }
    if (user.id != _userId || user.language != _userLanguage) {
      _userId = user.id;
      _userLanguage = user.language;
      _language.value = user.language;
    }
  }

  @override
  void dispose() {
    _laterErrors?.cancel();
    widget.auth.removeListener(_followUser);
    _language.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repo: widget.repo,
      auth: widget.auth,
      language: _language,
      demo: widget.demo,
      child: RepoListener(
        repo: widget.repo,
        child: AuthListener(
          auth: widget.auth,
          child: ValueListenableBuilder<AppLanguage>(
            valueListenable: _language,
            builder: (context, lang, _) => MaterialApp(
              title: 'APPRO',
              scaffoldMessengerKey: _messenger,
              debugShowCheckedModeBanner: false,
              theme: buildTheme(),
              locale: Locale(lang.code),
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: L10n.localizationsDelegates,
              home: const _Root(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sign-in screen, or the home of whoever is signed in.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final auth = context.watchAuth;
    final user = auth.currentUser;
    if (auth.starting) return const StartScreen();
    if (user == null) return const LoginScreen();
    if (context.repo.loading) return const StartScreen();
    if (user.isAdmin) return AdminShell(key: ValueKey('admin-${user.id}'));
    return WorkerHome(key: ValueKey('worker-${user.id}'));
  }
}
