import 'dart:async';

import 'package:flutter/material.dart';

import 'data/demo_data.dart';
import 'data/memory_repository.dart';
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
  const ApproApp({
    super.key,
    required this.repo,
    required this.auth,
    this.demo = false,
    this.initialLanguage = AppLanguage.gu,
    this.onOpenSample,
  });

  final AppRepository repo;
  final AuthService auth;

  /// Sample data: the try-out build (with the sample logins on the sign-in
  /// screen), or a review login of the real app.
  final bool demo;

  /// Language of the sign-in screen. Most people signing in are workers.
  final AppLanguage initialLanguage;

  /// See [AppScope.openSample].
  final void Function(DemoLogin login, AppLanguage language)? onOpenSample;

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
      openSample: widget.onOpenSample,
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

/// The real app, which can also open the sample data. Google Play's
/// reviewers get the sample logins (see README.md, "Google Play"): signing in
/// with one opens the sample data, kept on the phone only, so they never see
/// real records. Signing out of it comes back to the real sign-in screen.
class ApproRoot extends StatefulWidget {
  const ApproRoot({super.key, required this.repo, required this.auth, this.initialLanguage = AppLanguage.gu});

  final AppRepository repo;
  final AuthService auth;

  /// See [ApproApp.initialLanguage].
  final AppLanguage initialLanguage;

  @override
  State<ApproRoot> createState() => _ApproRootState();
}

class _ApproRootState extends State<ApproRoot> {
  MemoryRepository? _sampleRepo;
  MemoryAuth? _sampleAuth;

  /// The sign-in screen's language, kept when switching.
  late AppLanguage _language = widget.initialLanguage;

  Future<void> _openSample(DemoLogin login, AppLanguage language) async {
    final repo = demoRepository();
    final auth = MemoryAuth(repo);
    final user = await auth.signIn(mobile: login.mobile, pin: login.pin);
    await repo.setLanguage(user.id, language);
    if (!mounted || _sampleAuth != null) {
      auth.dispose();
      return;
    }
    auth.addListener(_sampleChanged);
    setState(() {
      _sampleRepo = repo;
      _sampleAuth = auth;
      _language = language;
    });
  }

  /// Signed out of the sample data: back to the real app.
  void _sampleChanged() {
    final auth = _sampleAuth;
    if (auth == null || auth.currentUser != null) return;
    auth.removeListener(_sampleChanged);
    setState(() {
      _sampleRepo = null;
      _sampleAuth = null;
    });
    // The sample screens let go of it while rebuilding; dispose after that.
    WidgetsBinding.instance.addPostFrameCallback((_) => auth.dispose());
  }

  @override
  void dispose() {
    _sampleAuth?.removeListener(_sampleChanged);
    _sampleAuth?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sampleRepo = _sampleRepo;
    final sampleAuth = _sampleAuth;
    if (sampleRepo != null && sampleAuth != null) {
      return ApproApp(key: const ValueKey('sample'), repo: sampleRepo, auth: sampleAuth, demo: true, initialLanguage: _language);
    }
    return ApproApp(
      key: const ValueKey('real'),
      repo: widget.repo,
      auth: widget.auth,
      initialLanguage: _language,
      onOpenSample: _openSample,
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
