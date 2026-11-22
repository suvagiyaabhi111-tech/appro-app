import 'package:appro/data/firebase/firebase_login.dart';
import 'package:appro/data/repository.dart';

typedef FakeAccounts = Map<String, ({String password, String uid})>;

/// Sign-in accounts kept in memory, checked like Firebase checks them. Each
/// instance is one phone; [phone] gives another phone with the same accounts.
class FakeAuthBackend implements AuthBackend {
  FakeAuthBackend() : accounts = {}, _counter = [0];

  FakeAuthBackend._shared(this.accounts, this._counter);

  final FakeAccounts accounts;
  final List<int> _counter;

  /// Another phone, signed out, using the same accounts.
  FakeAuthBackend phone() => FakeAuthBackend._shared(accounts, _counter);

  @override
  String? currentUid;

  @override
  Future<String?> savedUid() async => currentUid;

  /// Adds an account with a known id, e.g. for a seeded user.
  void addAccount(String email, String password, String uid) => accounts[email] = (password: password, uid: uid);

  String _create(String email, String password) {
    final existing = accounts[email];
    if (existing != null) {
      if (existing.password != password) throw const AppException(AppError.wrongLogin);
      return existing.uid;
    }
    final uid = 'acct${++_counter[0]}';
    accounts[email] = (password: password, uid: uid);
    return uid;
  }

  @override
  Future<String> signIn(String email, String password) async {
    final account = accounts[email];
    if (account == null || account.password != password) throw const AppException(AppError.wrongLogin);
    return currentUid = account.uid;
  }

  /// Runs before [createAndSignIn] makes the account, e.g. to let another
  /// phone get there first.
  Future<void> Function()? beforeCreate;

  @override
  Future<String> createAndSignIn(String email, String password) async {
    await beforeCreate?.call();
    return currentUid = _create(email, password);
  }

  @override
  Future<String> createLogin(String email, String password) async => _create(email, password);

  @override
  Future<void> signOut() async => currentUid = null;
}
