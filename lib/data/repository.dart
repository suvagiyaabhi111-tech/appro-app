import 'package:flutter/foundation.dart';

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

/// Everything the app reads and changes. Reads are synchronous from what is
/// already loaded; changes are async and notify listeners when done.
///
/// [MemoryRepository] keeps sample data in memory (the try-out build and the
/// tests). A Firebase version will keep the same shape, filled live from
/// Firestore, so screens don't change when the real backend is connected.
abstract class AppRepository extends ChangeNotifier {
  DateTime now();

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

  Future<void> updateWorker(
    String id, {
    required String nameEn,
    required String nameGu,
    required String mobile,
    required AppLanguage language,
    required bool active,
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

  Future<AppUser> signIn({required String mobile, required String pin});

  Future<void> signOut();
}
