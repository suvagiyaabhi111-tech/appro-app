import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../repository.dart';
import 'firestore_repository.dart';
import 'schema.dart';

/// The sign-in accounts. [FirebaseAuthBackend] is the real one; tests use a
/// fake.
abstract class AuthBackend {
  /// The account signed in on this phone, kept from earlier, or null.
  String? get currentUid;

  /// [currentUid] once the sign-in kept from last time has loaded. On the web
  /// it loads a moment after the app starts.
  Future<String?> savedUid();

  /// Signs in and returns the account id. Throws [AppException].
  Future<String> signIn(String email, String password);

  /// Creates an account and signs in with it (the owner's first use). If the
  /// account exists already, signs in with it.
  Future<String> createAndSignIn(String email, String password);

  /// Creates an account for someone else without changing who is signed in.
  /// If the account exists already, returns its id.
  Future<String> createLogin(String email, String password);

  Future<void> signOut();
}

/// Turns a sign-in failure into an [AppException].
AppException authError(FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-credential':
    case 'invalid-login-credentials':
    case 'INVALID_LOGIN_CREDENTIALS':
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-email':
      return const AppException(AppError.wrongLogin);
    case 'user-disabled':
      return const AppException(AppError.loginOff);
    case 'too-many-requests':
      return const AppException(AppError.tooManyTries);
    case 'network-request-failed':
      return const AppException(AppError.network);
  }
  return const AppException(AppError.unknown);
}

/// Where the Firebase emulators run in checks (see `emulatorBuild` in main.dart).
const emulatorHost = '127.0.0.1';

class FirebaseAuthBackend implements AuthBackend {
  FirebaseAuthBackend(this.auth, this.options, {this.useEmulator = false});

  final FirebaseAuth auth;

  /// Used to start a second Firebase connection for creating workers' accounts.
  final FirebaseOptions options;

  /// Sign-in accounts live in the Auth emulator ([emulatorHost]), for checks.
  final bool useEmulator;

  FirebaseApp? _accountsApp;

  @override
  String? get currentUid => auth.currentUser?.uid;

  @override
  Future<String?> savedUid() async {
    try {
      final user = await auth.authStateChanges().first.timeout(const Duration(seconds: 10));
      return user?.uid;
    } on TimeoutException {
      return auth.currentUser?.uid;
    }
  }

  @override
  Future<String> signIn(String email, String password) async {
    try {
      final result = await auth.signInWithEmailAndPassword(email: email, password: password);
      return result.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw authError(e);
    }
  }

  @override
  Future<String> createAndSignIn(String email, String password) async {
    try {
      final result = await auth.createUserWithEmailAndPassword(email: email, password: password);
      return result.user!.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') return signIn(email, password);
      throw authError(e);
    }
  }

  @override
  Future<String> createLogin(String email, String password) async {
    final other = FirebaseAuth.instanceFor(app: await _accounts());
    try {
      try {
        final result = await other.createUserWithEmailAndPassword(email: email, password: password);
        return result.user!.uid;
      } on FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') rethrow;
        final result = await other.signInWithEmailAndPassword(email: email, password: password);
        return result.user!.uid;
      }
    } on FirebaseAuthException catch (e) {
      throw authError(e);
    } finally {
      await other.signOut();
    }
  }

  /// A second connection, so creating an account doesn't sign the owner out.
  Future<FirebaseApp> _accounts() async {
    final existing = _accountsApp;
    if (existing != null) return existing;
    const name = 'appro-accounts';
    FirebaseApp app;
    try {
      app = Firebase.app(name);
    } on FirebaseException {
      app = await Firebase.initializeApp(name: name, options: options);
      if (useEmulator) await FirebaseAuth.instanceFor(app: app).useAuthEmulator(emulatorHost, 9099);
    }
    return _accountsApp = app;
  }

  @override
  Future<void> signOut() => auth.signOut();
}

/// Signs people in with mobile number + PIN, backed by Firebase.
///
/// Each mobile and PIN pair is one sign-in account ([loginEmail]).
/// `logins/{account}` says which person an account belongs to; when the owner
/// changes a PIN or mobile number, the person gets a new account and the old
/// one stops working.
class FirebaseLogin extends AuthService {
  FirebaseLogin({required this.db, required this.backend, required this.repo}) {
    repo.addListener(_repoChanged);
    repo.onAccessLost = _accessLost;
  }

  final FirebaseFirestore db;
  final AuthBackend backend;
  final FirestoreRepository repo;

  bool _starting = true;
  bool _needsSetup = false;
  bool _loginEnded = false;
  String? _userId;

  /// The profile read while signing in, until the live copy arrives.
  AppUser? _profile;

  @override
  bool get starting => _starting;

  @override
  bool get needsOwnerSetup => _needsSetup;

  /// True after this phone was signed out because the login was turned off
  /// or changed elsewhere.
  @override
  bool get loginEnded => _loginEnded;

  @override
  AppUser? get currentUser {
    final id = _userId;
    if (id == null) return null;
    return repo.userById(id) ?? _profile;
  }

  /// Checks the sign-in kept from last time. Call once when the app opens.
  Future<void> start() async {
    try {
      final uid = await backend.savedUid();
      if (uid != null) {
        try {
          await _enter(uid);
        } on AppException catch (e) {
          // Without internet the saved sign-in can't be checked; keep it for later.
          if (e.error != AppError.network) await backend.signOut();
        }
      }
      if (_userId == null) await refreshSetup();
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  @override
  Future<void> refreshSetup() async {
    try {
      final snap = await db.doc(ownerDocPath).get(const GetOptions(source: Source.server));
      _setNeedsSetup(!snap.exists);
    } on FirebaseException catch (e) {
      // Once the rules are published anyone may read config/owner, so a
      // refusal means they aren't yet. Offer setup; it then says what to do.
      if (e.code == 'permission-denied') _setNeedsSetup(true);
    } catch (_) {
      // No internet: keep what we knew.
    }
  }

  void _setNeedsSetup(bool needs) {
    if (needs == _needsSetup) return;
    _needsSetup = needs;
    notifyListeners();
  }

  @override
  Future<AppUser> signIn({required String mobile, required String pin}) async {
    final normal = normaliseMobile(mobile);
    if (normal == null) throw const AppException(AppError.invalidMobile);
    if (!isValidLoginPin(pin)) throw const AppException(AppError.invalidPin);
    _loginEnded = false;
    final uid = await backend.signIn(loginEmail(normal, pin), loginPassword(normal, pin));
    try {
      return await _enter(uid);
    } catch (_) {
      await backend.signOut();
      rethrow;
    }
  }

  @override
  Future<AppUser> setUpOwner({
    required String nameEn,
    String nameGu = '',
    required String mobile,
    required String pin,
    required AppLanguage language,
  }) async {
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final normal = normaliseMobile(mobile);
    if (normal == null) throw const AppException(AppError.invalidMobile);
    if (!isValidPin(pin, length: ownerPinLength)) throw const AppException(AppError.invalidPin);
    await refreshSetup();
    if (!_needsSetup) throw const AppException(AppError.setupDone);

    final uid = await backend.createAndSignIn(loginEmail(normal, pin), loginPassword(normal, pin));
    final owner = AppUser(
      id: db.collection(Col.users).doc().id,
      role: UserRole.admin,
      nameEn: name,
      nameGu: nameGu.trim(),
      mobile: normal,
      language: language,
      createdAt: DateTime.now(),
    );
    final batch = db.batch()
      ..set(db.doc(ownerDocPath), {'uid': uid, 'userId': owner.id})
      ..set(db.doc(countersDocPath), {'lastJobNumber': 0})
      ..set(db.doc('${Col.users}/${owner.id}'), userData(owner, authUid: uid))
      ..set(db.doc('${Col.logins}/$uid'), {'userId': owner.id});
    try {
      await batch.commit();
    } catch (e) {
      await backend.signOut();
      final error = firestoreError(e);
      if (error.error == AppError.noPermission) throw await _setupRefused();
      throw error;
    }
    _needsSetup = false;
    return _enter(uid);
  }

  /// Why the rules refused the owner's setup: someone set up the owner first,
  /// or the rules aren't published yet.
  Future<AppException> _setupRefused() async {
    try {
      final snap = await db.doc(ownerDocPath).get(const GetOptions(source: Source.server));
      if (!snap.exists) return const AppException(AppError.noPermission);
      _setNeedsSetup(false);
      return const AppException(AppError.setupDone);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return const AppException(AppError.databaseLocked);
      return firestoreError(e);
    } catch (e) {
      return firestoreError(e);
    }
  }

  @override
  Future<void> signOut() async {
    _userId = null;
    _profile = null;
    repo.detach();
    notifyListeners();
    await backend.signOut();
  }

  /// Finds whose account [uid] is, checks the login is on, and starts loading.
  Future<AppUser> _enter(String uid) async {
    final Data? login;
    try {
      login = await _read('${Col.logins}/$uid');
    } on AppException catch (e) {
      // Once the rules are published, an account may always read its own
      // login record, so a refusal means they aren't yet.
      if (e.error == AppError.noPermission) throw const AppException(AppError.databaseLocked);
      rethrow;
    }
    final userId = login?['userId'];
    if (userId is! String) throw const AppException(AppError.wrongLogin);
    final data = await _read('${Col.users}/$userId');
    if (data == null) throw const AppException(AppError.wrongLogin);
    final user = userFrom(userId, data);
    if (!user.active) throw const AppException(AppError.loginOff);
    _profile = user;
    _userId = userId;
    _loginEnded = false;
    repo.attach(userId: userId, owner: user.isAdmin);
    notifyListeners();
    return user;
  }

  Future<Data?> _read(String path) async {
    try {
      final snap = await db.doc(path).get();
      return snap.data();
    } catch (e) {
      throw firestoreError(e);
    }
  }

  void _repoChanged() {
    final user = currentUser;
    if (user != null && !user.active) {
      _accessLost();
      return;
    }
    notifyListeners();
  }

  void _accessLost() {
    if (_userId == null) return;
    _loginEnded = true;
    signOut();
  }

  @override
  void dispose() {
    repo.removeListener(_repoChanged);
    super.dispose();
  }
}
