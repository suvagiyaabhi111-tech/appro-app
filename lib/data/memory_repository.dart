import '../logic/calculations.dart';
import '../logic/format.dart';
import '../models/models.dart';
import 'repository.dart';

/// Keeps all data in memory. Used for the try-out build (with sample data)
/// and for tests. Nothing is saved when the app closes.
class MemoryRepository extends AppRepository {
  MemoryRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  final Map<String, AppUser> _users = {};
  final Map<String, String> _pins = {};
  final Map<String, MaterialItem> _materials = {};
  final List<Purchase> _purchases = [];
  final Map<String, Product> _products = {};
  final Map<String, Job> _jobs = {};
  final Map<String, HandIn> _handIns = {};
  final Map<String, Map<String, int>> _rates = {};
  final Map<String, int> _jobRates = {};
  final List<PayEntry> _payEntries = [];
  final List<Payment> _payments = [];
  int _nextId = 1;
  int _nextJobNumber = 1;

  String _newId(String prefix) => '$prefix${_nextId++}';

  @override
  DateTime now() => _clock();

  // ---------------------------------------------------------------- loading

  /// Puts ready-made records in place (sample data, tests). Stock is worked
  /// out from purchases and jobs, never taken from the records.
  void load({
    List<AppUser> users = const [],
    Map<String, String> pins = const {},
    List<MaterialItem> materials = const [],
    List<Purchase> purchases = const [],
    List<Product> products = const [],
    List<Job> jobs = const [],
    List<HandIn> handIns = const [],
    Map<String, Map<String, int>> rates = const {},
    Map<String, int> jobRates = const {},
    List<PayEntry> payEntries = const [],
    List<Payment> payments = const [],
  }) {
    for (final u in users) {
      _users[u.id] = u;
    }
    _pins.addAll(pins);
    for (final m in materials) {
      _materials[m.id] = m;
    }
    _purchases.addAll(purchases);
    for (final p in products) {
      _products[p.id] = p;
    }
    for (final j in jobs) {
      _jobs[j.id] = j;
      if (j.number >= _nextJobNumber) _nextJobNumber = j.number + 1;
    }
    for (final h in handIns) {
      _handIns[h.id] = h;
    }
    rates.forEach((worker, map) => _rates[worker] = Map.of(map));
    _jobRates.addAll(jobRates);
    _payEntries.addAll(payEntries);
    _payments.addAll(payments);
    _nextId +=
        users.length +
        materials.length +
        purchases.length +
        products.length +
        jobs.length +
        handIns.length +
        payEntries.length +
        payments.length;
    _recomputeStock();
    notifyListeners();
  }

  /// The PIN of a user, for signing in.
  String? pinFor(String userId) => _pins[userId];

  AppUser? userByMobile(String mobile) {
    for (final u in _users.values) {
      if (u.mobile == mobile) return u;
    }
    return null;
  }

  AppUser? get admin {
    for (final u in _users.values) {
      if (u.isAdmin) return u;
    }
    return null;
  }

  // ------------------------------------------------------------------ reads

  @override
  List<AppUser> get workers {
    final list = _users.values.where((u) => !u.isAdmin).toList();
    list.sort((a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()));
    return list;
  }

  @override
  AppUser? userById(String id) => _users[id];

  @override
  List<MaterialItem> get materials {
    final list = _materials.values.toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  MaterialItem? materialById(String id) => _materials[id];

  @override
  List<Purchase> get purchases {
    final list = List.of(_purchases);
    list.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  @override
  List<Product> get products {
    final list = _products.values.toList();
    list.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  @override
  Product? productById(String id) => _products[id];

  @override
  List<Job> get jobs {
    final list = _jobs.values.toList();
    list.sort((a, b) => b.number.compareTo(a.number));
    return list;
  }

  @override
  Job? jobById(String id) => _jobs[id];

  @override
  List<HandIn> get handIns {
    final list = _handIns.values.toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Map<String, int> ratesFor(String workerId) => Map.unmodifiable(_rates[workerId] ?? const {});

  @override
  int? jobRate(String jobId) => _jobRates[jobId];

  @override
  List<PayEntry> get payEntries {
    final list = List.of(_payEntries);
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  PaySummary payOf(String workerId) => paySummary(workerId, _payEntries, _payments);

  @override
  List<Payment> get payments {
    final list = List.of(_payments);
    list.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  // ----------------------------------------------------------------- stock

  void _recomputeStock() {
    final totals = <String, double>{for (final id in _materials.keys) id: 0};
    for (final p in _purchases) {
      totals[p.materialId] = (totals[p.materialId] ?? 0) + p.quantity;
    }
    for (final j in _jobs.values) {
      for (final s in j.materialsSent) {
        totals[s.materialId] = (totals[s.materialId] ?? 0) - s.quantity;
      }
    }
    totals.forEach((id, stock) {
      final m = _materials[id];
      if (m != null) _materials[id] = m.copyWith(stock: _round(stock));
    });
  }

  /// Keeps sums of decimals tidy (0.1 + 0.2 stays 0.3).
  static double _round(double v) => (v * 1000).roundToDouble() / 1000;

  // --------------------------------------------------------- owner: stock

  @override
  Future<MaterialItem> addMaterial({
    required String nameEn,
    String nameGu = '',
    required MaterialKind kind,
    required MaterialUnit unit,
    double openingStock = 0,
  }) async {
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    if (openingStock < 0) throw const AppException(AppError.quantityRequired);
    final at = now();
    final material = MaterialItem(id: _newId('m'), nameEn: name, nameGu: nameGu.trim(), kind: kind, unit: unit, createdAt: at);
    _materials[material.id] = material;
    if (openingStock > 0) {
      _purchases.add(
        Purchase(id: _newId('p'), materialId: material.id, quantity: openingStock, date: dateOnly(at), opening: true, createdAt: at),
      );
    }
    _recomputeStock();
    notifyListeners();
    return _materials[material.id]!;
  }

  @override
  Future<void> updateMaterial(String id, {required String nameEn, required String nameGu, MaterialKind? kind}) async {
    final material = _materials[id];
    if (material == null) throw const AppException(AppError.notFound);
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    _materials[id] = material.copyWith(nameEn: name, nameGu: nameGu.trim(), kind: kind);
    notifyListeners();
  }

  @override
  Future<Purchase> addPurchase({
    required String materialId,
    required double quantity,
    int? pricePaise,
    String vendor = '',
    required DateTime date,
  }) async {
    if (!_materials.containsKey(materialId)) throw const AppException(AppError.notFound);
    if (quantity <= 0) throw const AppException(AppError.quantityRequired);
    final purchase = Purchase(
      id: _newId('p'),
      materialId: materialId,
      quantity: quantity,
      pricePaise: pricePaise != null && pricePaise > 0 ? pricePaise : null,
      vendor: vendor.trim(),
      date: dateOnly(date),
      createdAt: now(),
    );
    _purchases.add(purchase);
    _recomputeStock();
    notifyListeners();
    return purchase;
  }

  @override
  Future<void> deletePurchase(String id) async {
    final before = _purchases.length;
    _purchases.removeWhere((p) => p.id == id);
    if (_purchases.length == before) throw const AppException(AppError.notFound);
    _recomputeStock();
    notifyListeners();
  }

  // ------------------------------------------------------ owner: products

  @override
  Future<Product> saveProduct({
    String? id,
    required String nameEn,
    String nameGu = '',
    required List<RecipeLine> recipe,
    bool active = true,
  }) async {
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final existing = id == null ? null : _products[id];
    if (id != null && existing == null) throw const AppException(AppError.notFound);
    final becomesActive = active && (existing == null || !existing.active);
    if (becomesActive) {
      final activeCount = _products.values.where((p) => p.active).length;
      if (activeCount >= maxActiveProducts) {
        throw const AppException(AppError.productLimit, count: maxActiveProducts);
      }
    }
    final lines = <RecipeLine>[];
    final seen = <String>{};
    for (final line in recipe) {
      if (line.amount <= 0 || !_materials.containsKey(line.materialId) || !seen.add(line.materialId)) continue;
      lines.add(line);
    }
    final Product product;
    if (existing == null) {
      final nextOrder = _products.isEmpty ? 0 : _products.values.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
      product = Product(
        id: _newId('pr'),
        nameEn: name,
        nameGu: nameGu.trim(),
        recipe: lines,
        active: active,
        sortOrder: nextOrder,
        createdAt: now(),
      );
    } else {
      product = existing.copyWith(nameEn: name, nameGu: nameGu.trim(), recipe: lines, active: active);
    }
    _products[product.id] = product;
    notifyListeners();
    return product;
  }

  // ------------------------------------------------------- owner: workers

  String _checkMobile(String mobile, {String? exceptUserId}) {
    final normal = normaliseMobile(mobile);
    if (normal == null) throw const AppException(AppError.invalidMobile);
    final other = userByMobile(normal);
    if (other != null && other.id != exceptUserId) throw const AppException(AppError.mobileInUse);
    return normal;
  }

  @override
  Future<AppUser> addWorker({
    required String nameEn,
    String nameGu = '',
    required String mobile,
    required String pin,
    required AppLanguage language,
    Map<String, int> ratesPaise = const {},
  }) async {
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final normal = _checkMobile(mobile);
    if (!isValidPin(pin)) throw const AppException(AppError.invalidPin);
    final worker = AppUser(
      id: _newId('u'),
      role: UserRole.worker,
      nameEn: name,
      nameGu: nameGu.trim(),
      mobile: normal,
      language: language,
      createdAt: now(),
    );
    _users[worker.id] = worker;
    _pins[worker.id] = pin;
    _rates[worker.id] = _cleanRates(ratesPaise);
    notifyListeners();
    return worker;
  }

  Map<String, int> _cleanRates(Map<String, int> rates) {
    final clean = <String, int>{};
    rates.forEach((productId, paise) {
      if (paise > 0 && _products.containsKey(productId)) clean[productId] = paise;
    });
    return clean;
  }

  @override
  Future<void> updateWorker(
    String id, {
    required String nameEn,
    required String nameGu,
    required String mobile,
    required AppLanguage language,
    required bool active,
    String? newPin,
  }) async {
    final worker = _users[id];
    if (worker == null || worker.isAdmin) throw const AppException(AppError.notFound);
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final normal = _checkMobile(mobile, exceptUserId: id);
    if (normal != worker.mobile) {
      if (newPin == null || !isValidPin(newPin)) throw const AppException(AppError.invalidPin);
      _pins[id] = newPin;
    }
    _users[id] = worker.copyWith(nameEn: name, nameGu: nameGu.trim(), mobile: normal, language: language, active: active);
    notifyListeners();
  }

  @override
  Future<void> resetPin(String workerId, String pin) async {
    final worker = _users[workerId];
    if (worker == null || worker.isAdmin) throw const AppException(AppError.notFound);
    if (!isValidPin(pin)) throw const AppException(AppError.invalidPin);
    _pins[workerId] = pin;
    notifyListeners();
  }

  @override
  Future<void> setRates(String workerId, Map<String, int> ratesPaise) async {
    final worker = _users[workerId];
    if (worker == null || worker.isAdmin) throw const AppException(AppError.notFound);
    _rates[workerId] = _cleanRates(ratesPaise);
    notifyListeners();
  }

  // ---------------------------------------------------------- owner: jobs

  @override
  Future<Job> issueJob({
    required String workerId,
    required String productId,
    required int pieces,
    required List<MaterialSent> materialsSent,
    required int ratePaise,
    required DateTime date,
  }) async {
    final worker = _users[workerId];
    final product = _products[productId];
    if (worker == null || worker.isAdmin || product == null) throw const AppException(AppError.notFound);
    if (pieces <= 0) throw const AppException(AppError.quantityRequired);
    final sent = materialsSent.where((s) => s.quantity > 0 && _materials.containsKey(s.materialId)).toList();
    final at = now();
    final issuedAt = sameDay(date, at) ? at : DateTime(date.year, date.month, date.day, 9);
    final job = Job(
      id: _newId('j'),
      number: _nextJobNumber++,
      workerId: workerId,
      productId: productId,
      productName: ProductName(product.nameEn, product.nameGu),
      pieces: pieces,
      materialsSent: sent,
      issuedAt: issuedAt,
    );
    _jobs[job.id] = job;
    if (ratePaise > 0) _jobRates[job.id] = ratePaise;
    _recomputeStock();
    notifyListeners();
    return job;
  }

  int _waitingFor(String jobId, {String? exceptHandInId}) {
    var total = 0;
    for (final h in _handIns.values) {
      if (h.jobId == jobId && h.isWaiting && h.id != exceptHandInId) total += h.total;
    }
    return total;
  }

  void _checkCounts(int good, int damaged, int allowed) {
    if (good < 0 || damaged < 0 || good + damaged <= 0) throw const AppException(AppError.quantityRequired);
    if (good + damaged > allowed) throw AppException(AppError.tooManyPieces, count: allowed < 0 ? 0 : allowed);
  }

  /// Applies confirmed pieces to the job and adds the pay. Closes the job
  /// when nothing is pending any more.
  PayEntry? _applyConfirmed(Job job, HandIn handIn, {required int good, required int damaged, required bool payDamaged}) {
    final at = handIn.decidedAt ?? now();
    var updated = job.copyWith(goodConfirmed: job.goodConfirmed + good, damagedConfirmed: job.damagedConfirmed + damaged);
    if (updated.pieces - updated.returned <= 0) {
      updated = updated.copyWith(status: JobStatus.closed, closedAt: at, closedByHand: false);
    }
    _jobs[job.id] = updated;

    final rate = _jobRates[job.id] ?? 0;
    final entry = PayEntry(
      id: _newId('pe'),
      workerId: job.workerId,
      jobId: job.id,
      handInId: handIn.id,
      jobNumber: job.number,
      productName: job.productName,
      good: good,
      damaged: damaged,
      damagedPaid: payDamaged && damaged > 0,
      ratePaise: rate,
      date: at,
    );
    if (rate <= 0 || entry.piecesPaid <= 0) return null;
    _payEntries.add(entry);
    return entry;
  }

  @override
  Future<PayEntry?> confirmHandIn(String handInId, {required int good, required int damaged, required bool payDamaged}) async {
    final handIn = _handIns[handInId];
    if (handIn == null) throw const AppException(AppError.notFound);
    if (!handIn.isWaiting) throw const AppException(AppError.handInDone);
    final job = _jobs[handIn.jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    _checkCounts(good, damaged, job.pending - _waitingFor(job.id, exceptHandInId: handInId));
    final decided = handIn.decide(status: HandInStatus.confirmed, at: now(), good: good, damaged: damaged);
    _handIns[handInId] = decided;
    final entry = _applyConfirmed(job, decided, good: good, damaged: damaged, payDamaged: payDamaged);
    notifyListeners();
    return entry;
  }

  @override
  Future<void> rejectHandIn(String handInId) async {
    final handIn = _handIns[handInId];
    if (handIn == null) throw const AppException(AppError.notFound);
    if (!handIn.isWaiting) throw const AppException(AppError.handInDone);
    _handIns[handInId] = handIn.decide(status: HandInStatus.rejected, at: now());
    notifyListeners();
  }

  @override
  Future<PayEntry?> recordReceived(String jobId, {required int good, required int damaged, required bool payDamaged}) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    _checkCounts(good, damaged, job.pending - _waitingFor(jobId));
    final at = now();
    final handIn = HandIn(
      id: _newId('h'),
      jobId: jobId,
      workerId: job.workerId,
      good: good,
      damaged: damaged,
      status: HandInStatus.confirmed,
      enteredBy: admin?.id ?? 'admin',
      createdAt: at,
      decidedAt: at,
      goodConfirmed: good,
      damagedConfirmed: damaged,
    );
    _handIns[handIn.id] = handIn;
    final entry = _applyConfirmed(job, handIn, good: good, damaged: damaged, payDamaged: payDamaged);
    notifyListeners();
    return entry;
  }

  @override
  Future<void> closeJob(String jobId) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    if (_waitingFor(jobId) > 0) throw const AppException(AppError.waitingFirst);
    _jobs[jobId] = job.copyWith(status: JobStatus.closed, closedAt: now(), closedByHand: job.pending > 0);
    notifyListeners();
  }

  // ----------------------------------------------------------- owner: pay

  @override
  Future<Payment> recordPayment(String workerId, {required int amountPaise, required DateTime date, String note = ''}) async {
    final worker = _users[workerId];
    if (worker == null || worker.isAdmin) throw const AppException(AppError.notFound);
    if (amountPaise <= 0) throw const AppException(AppError.amountRequired);
    final payment = Payment(
      id: _newId('pay'),
      workerId: workerId,
      amountPaise: amountPaise,
      date: dateOnly(date),
      note: note.trim(),
      createdAt: now(),
    );
    _payments.add(payment);
    notifyListeners();
    return payment;
  }

  // --------------------------------------------------------------- worker

  @override
  Future<HandIn> submitHandIn(String jobId, {required int good, required int damaged}) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    _checkCounts(good, damaged, availableToHandIn(job, _handIns.values));
    final handIn = HandIn(
      id: _newId('h'),
      jobId: jobId,
      workerId: job.workerId,
      good: good,
      damaged: damaged,
      enteredBy: job.workerId,
      createdAt: now(),
    );
    _handIns[handIn.id] = handIn;
    notifyListeners();
    return handIn;
  }

  // ---------------------------------------------------------------- anyone

  @override
  Future<void> setLanguage(String userId, AppLanguage language) async {
    final user = _users[userId];
    if (user == null) throw const AppException(AppError.notFound);
    _users[userId] = user.copyWith(language: language);
    notifyListeners();
  }
}

/// Signs in against the users of a [MemoryRepository].
class MemoryAuth extends AuthService {
  MemoryAuth(this.repo) {
    repo.addListener(notifyListeners);
  }

  final MemoryRepository repo;
  String? _userId;

  @override
  AppUser? get currentUser => _userId == null ? null : repo.userById(_userId!);

  @override
  Future<AppUser> signIn({required String mobile, required String pin}) async {
    final normal = normaliseMobile(mobile);
    if (normal == null) throw const AppException(AppError.invalidMobile);
    if (!isValidLoginPin(pin)) throw const AppException(AppError.invalidPin);
    final user = repo.userByMobile(normal);
    if (user == null || repo.pinFor(user.id) != pin) throw const AppException(AppError.wrongLogin);
    if (!user.active) throw const AppException(AppError.loginOff);
    _userId = user.id;
    notifyListeners();
    return user;
  }

  @override
  Future<void> signOut() async {
    _userId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    repo.removeListener(notifyListeners);
    super.dispose();
  }
}
