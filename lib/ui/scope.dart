import 'package:flutter/material.dart';

import '../data/demo_data.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import '../logic/calculations.dart';
import '../models/models.dart';

/// The language the app shows right now.
class LanguageController extends ValueNotifier<AppLanguage> {
  LanguageController(super.value);
}

/// Gives every screen the data, the signed-in user and the language.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.repo,
    required this.auth,
    required this.language,
    required this.demo,
    this.openSample,
    required super.child,
  });

  final AppRepository repo;
  final AuthService auth;
  final LanguageController language;

  /// True with sample data: the try-out build, or a review login.
  final bool demo;

  /// Opens the sample data signed in as [DemoLogin.userId], in [AppLanguage].
  /// Only the real app has it: there, Google Play's reviewers sign in with a
  /// sample login and never see real records.
  final void Function(DemoLogin login, AppLanguage language)? openSample;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      repo != oldWidget.repo ||
      auth != oldWidget.auth ||
      language != oldWidget.language ||
      demo != oldWidget.demo ||
      openSample != oldWidget.openSample;
}

/// Rebuilds its dependents whenever the data changes.
class RepoListener extends InheritedNotifier<AppRepository> {
  const RepoListener({super.key, required AppRepository repo, required super.child}) : super(notifier: repo);
}

/// Rebuilds its dependents whenever who is signed in changes.
class AuthListener extends InheritedNotifier<AuthService> {
  const AuthListener({super.key, required AuthService auth, required super.child}) : super(notifier: auth);
}

extension AppContext on BuildContext {
  /// The data, and rebuild this widget when it changes. Use in build methods.
  AppRepository get repo {
    dependOnInheritedWidgetOfExactType<RepoListener>();
    return AppScope.of(this).repo;
  }

  /// The signed-in user, and rebuild this widget when it changes.
  AppUser? get currentUser {
    dependOnInheritedWidgetOfExactType<AuthListener>();
    return AppScope.of(this).auth.currentUser;
  }

  AuthService get auth => AppScope.of(this).auth;

  /// The sign-in service, and rebuild this widget when it changes.
  AuthService get watchAuth {
    dependOnInheritedWidgetOfExactType<AuthListener>();
    return AppScope.of(this).auth;
  }

  LanguageController get language => AppScope.of(this).language;
  bool get demo => AppScope.of(this).demo;
  L10n get t => L10n.of(this);
  AppLanguage get lang => AppLanguage.fromCode(Localizations.localeOf(this).languageCode);
}

/// Words for an error, in the user's language.
String errorText(L10n t, Object error) {
  if (error is! AppException) return t.errUnknown;
  switch (error.error) {
    case AppError.wrongLogin:
      return t.errWrongLogin;
    case AppError.loginOff:
      return t.errLoginOff;
    case AppError.invalidMobile:
      return t.errMobile;
    case AppError.invalidPin:
      return t.errPin;
    case AppError.mobileInUse:
      return t.errMobileInUse;
    case AppError.nameRequired:
      return t.errName;
    case AppError.quantityRequired:
      return t.errQuantity;
    case AppError.amountRequired:
      return t.errAmount;
    case AppError.tooManyPieces:
      return t.errTooMany('${error.count ?? 0}');
    case AppError.jobClosed:
      return t.errJobClosed;
    case AppError.handInDone:
      return t.errHandInDone;
    case AppError.waitingFirst:
      return t.errWaitingFirst;
    case AppError.productLimit:
      return t.errProductLimit('${error.count ?? maxActiveProducts}');
    case AppError.notFound:
      return t.errNotFound;
    case AppError.noPermission:
      return t.errNoPermission;
    case AppError.network:
      return t.errNetwork;
    case AppError.tooManyTries:
      return t.errTooManyTries;
    case AppError.setupDone:
      return t.errSetupDone;
    case AppError.pinMismatch:
      return t.errPinMismatch;
    case AppError.databaseLocked:
      return t.errDatabaseLocked;
    case AppError.unknown:
      return t.errUnknown;
  }
}

/// Keeps a screen's extra detail loaded while the screen is open (see [RepoFocus]).
class RepoFocusScope extends StatefulWidget {
  const RepoFocusScope({super.key, required this.focus, required this.child});

  final RepoFocus focus;
  final Widget child;

  @override
  State<RepoFocusScope> createState() => _RepoFocusScopeState();
}

class _RepoFocusScopeState extends State<RepoFocusScope> {
  late AppRepository _repo;

  @override
  void initState() {
    super.initState();
    _repo = AppScope.of(context).repo;
    _repo.watch(widget.focus);
  }

  @override
  void didUpdateWidget(RepoFocusScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focus != widget.focus) {
      _repo.unwatch(oldWidget.focus);
      _repo.watch(widget.focus);
    }
  }

  @override
  void dispose() {
    _repo.unwatch(widget.focus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs a change, showing any error as a message. Returns true when it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action) async {
  final t = context.t;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    return true;
  } catch (e) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(errorText(t, e))));
    return false;
  }
}
