import 'package:flutter/foundation.dart';

import '../logic/calculations.dart';
import '../models/models.dart';

/// Why a command was refused. Screens turn these into words in the user's language.
enum AppError {
  wrongLogin,
  loginOff,
  invalidMobile,
  invalidPin,
  mobileInUse,
  nameRequired,
  quantityRequired,
  amountRequired,
  tooManyPieces,
  jobClosed,
  handInDone,
  waitingFirst,
  productLimit,
  notFound,
  noPermission,
  network,
  tooManyTries,
  setupDone,
  pinMismatch,

  /// The security rules aren't published in Firebase yet, so the database
  /// refuses everything.
  databaseLocked,
  unknown,
}

class AppException implements Exception {
  const AppException(this.error, {this.count});

  final AppError error;

  /// Extra number for the message, e.g. pieces still allowed for [AppError.tooManyPieces].
  final int? count;

  @override
  String toString() => 'AppException(${error.name}${count == null ? '' : ', $count'})';
}

/// Detail that only one screen needs. The Firebase version loads recent
/// records all the time (to stay inside the free plan) and loads older
/// records for one job or one worker only while that screen is open.
@immutable
sealed class RepoFocus {
  const RepoFocus();
}

/// A job's hand-ins, pay and rate, for the job screen.
final class JobFocus extends RepoFocus {
  const JobFocus(this.jobId);

  final String jobId;

  @override
  bool operator ==(Object other) => other is JobFocus && other.jobId == jobId;

  @override
  int get hashCode => Object.hash(JobFocus, jobId);
}

/// All of a worker's jobs, pay and payments, for the worker screen.
final class WorkerFocus extends RepoFocus {
  const WorkerFocus(this.workerId);

  final String workerId;

  @override
  bool operator ==(Object other) => other is WorkerFocus && other.workerId == workerId;

  @override
  int get hashCode => Object.hash(WorkerFocus, workerId);
}

/// Everything the app reads and changes. Reads are synchronous from what is
/// already loaded; changes are async and notify listeners when done.
///
/// [MemoryRepository] keeps sample data in memory (the try-out build and the
/// tests). [FirestoreRepository] keeps the same shape, filled live from
/// Firestore, so screens don't change between the two.
abstract class AppRepository extends ChangeNotifier {
  DateTime now();

  /// True while the first data is still arriving after signing in.
  bool get loading => false;

  /// Changes that were kept on the phone without internet and then refused
  /// when they reached the server.
  Stream<AppException> get laterErrors => const Stream.empty();

  /// Loads what [focus] needs while a screen shows it. Every [watch] needs a
  /// matching [unwatch].
  void watch(RepoFocus focus) {}

  void unwatch(RepoFocus focus) {}

  /// True while the detail for [focus] is still arriving.
  bool focusLoading(RepoFocus focus) => false;

  // People
  List<AppUser> get workers;
  AppUser? userById(String id);

  // Stock
  List<MaterialItem> get materials;
  MaterialItem? materialById(String id);
  List<Purchase> get purchases;

  // Products
  List<Product> get products;
  Product? productById(String id);

  // Jobs
  List<Job> get jobs;
  Job? jobById(String id);
  List<HandIn> get handIns;

  // Pay (owner only)
  Map<String, int> ratesFor(String workerId);
  int? jobRate(String jobId);
  List<PayEntry> get payEntries;
  List<Payment> get payments;

  /// What a worker has earned, been paid, and is owed, over all time.
  PaySummary payOf(String workerId);

  // Owner commands
  Future<MaterialItem> addMaterial({
    required String nameEn,
    String nameGu = '',
    required MaterialKind kind,
    required MaterialUnit unit,
    double openingStock = 0,
  });

  Future<void> updateMaterial(String id, {required String nameEn, required String nameGu, MaterialKind? kind});

  Future<Purchase> addPurchase({
    required String materialId,
    required double quantity,
    int? pricePaise,
    String vendor = '',
    required DateTime date,
  });

  Future<void> deletePurchase(String id);

  Future<Product> saveProduct({
    String? id,
    required String nameEn,
    String nameGu = '',
    required List<RecipeLine> recipe,
    bool active = true,
  });

  Future<AppUser> addWorker({
    required String nameEn,
    String nameGu = '',
    required String mobile,
    required String pin,
    required AppLanguage language,
    Map<String, int> ratesPaise = const {},
  });

  /// Changes a worker's details. A new mobile number means a new login, so it
  /// needs [newPin] too.
  Future<void> updateWorker(
    String id, {
    required String nameEn,
    required String nameGu,
    required String mobile,
    required AppLanguage language,
    required bool active,
    String? newPin,
  });

  Future<void> resetPin(String workerId, String pin);

  Future<void> setRates(String workerId, Map<String, int> ratesPaise);

  Future<Job> issueJob({
    required String workerId,
    required String productId,
    required int pieces,
    required List<MaterialSent> materialsSent,
    required int ratePaise,
    required DateTime date,
  });

  /// Confirms a waiting hand-in with the counts the owner checked. Returns the
  /// pay added, or null when nothing is paid (no rate, or 0 paid pieces).
  Future<PayEntry?> confirmHandIn(String handInId, {required int good, required int damaged, required bool payDamaged});

  /// The owner did not receive these pieces; they don't count.
  Future<void> rejectHandIn(String handInId);

  /// Pieces brought straight to the owner: saved as a confirmed hand-in.
  Future<PayEntry?> recordReceived(String jobId, {required int good, required int damaged, required bool payDamaged});

  /// Closes a job even though pieces are still pending (e.g. accept 98 of 100).
  Future<void> closeJob(String jobId);

  Future<Payment> recordPayment(String workerId, {required int amountPaise, required DateTime date, String note = ''});

  // Worker commands
  Future<HandIn> submitHandIn(String jobId, {required int good, required int damaged});

  // Anyone
  Future<void> setLanguage(String userId, AppLanguage language);
}

/// Who is signed in.
abstract class AuthService extends ChangeNotifier {
  AppUser? get currentUser;

  /// True while a saved sign-in is being checked when the app opens.
  bool get starting => false;

  /// True when nobody has set up the owner's login yet (first use).
  bool get needsOwnerSetup => false;

  /// True after this phone was signed out because the login was turned off
  /// or its PIN or mobile number was changed.
  bool get loginEnded => false;

  /// Checks again whether the owner's login exists, e.g. when the sign-in
  /// screen opens.
  Future<void> refreshSetup() async {}

  Future<AppUser> signIn({required String mobile, required String pin});

  /// Creates the owner's login on first use and signs them in.
  Future<AppUser> setUpOwner({
    required String nameEn,
    String nameGu = '',
    required String mobile,
    required String pin,
    required AppLanguage language,
  }) {
    throw const AppException(AppError.setupDone);
  }

  Future<void> signOut();
}
