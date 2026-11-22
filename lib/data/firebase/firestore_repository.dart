import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../repository.dart';
import 'schema.dart';

/// Creates a sign-in account without changing who is signed in, and returns
/// its id. If the account already exists, returns the existing id.
typedef CreateLogin = Future<String> Function(String email, String password);

/// Turns a Firestore failure into an [AppException].
AppException firestoreError(Object error) {
  if (error is AppException) return error;
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
      case 'unauthenticated':
        return const AppException(AppError.noPermission);
      case 'unavailable':
      case 'deadline-exceeded':
        return const AppException(AppError.network);
      case 'not-found':
        return const AppException(AppError.notFound);
    }
  }
  return const AppException(AppError.unknown);
}

/// The app's data, live from Firestore.
///
/// The owner's phone listens to everything current: all people, materials,
/// products, rates and pay totals, open and recently closed jobs with their
/// hand-ins, and recent purchases. Older jobs and the pay history of one job
/// or one worker load only while that screen is open ([watch]). This keeps
/// each phone well inside the free plan's daily reads as the years add up.
///
/// A worker's phone listens only to their own profile, jobs and hand-ins;
/// firestore.rules refuses anything else.
///
/// Changes are written as batches, so they also work without internet:
/// Firestore shows them at once and sends them when the phone is back online.
class FirestoreRepository extends AppRepository {
  FirestoreRepository(
    this.db, {
    required this.createLogin,
    DateTime Function()? clock,
    this.commitWait = const Duration(seconds: 3),
    this.releaseDelay = const Duration(seconds: 20),
    this.archiveAfter = const Duration(days: 30),
    this.purchaseWindow = 60,
  }) : _clock = clock ?? DateTime.now;

  final FirebaseFirestore db;
  final CreateLogin createLogin;
  final DateTime Function() _clock;

  /// How long a change waits for the server before it counts as saved on
  /// the phone (no internet) and the screen moves on.
  final Duration commitWait;

  /// How long a closed screen's detail stays loaded, in case it opens again.
  final Duration releaseDelay;

  /// Closed jobs older than this leave the always-loaded set.
  final Duration archiveAfter;

  /// How many recent purchases stay loaded.
  final int purchaseWindow;

  /// Called when the signed-in login has lost access, e.g. it was turned off
  /// or its PIN was changed on the owner's phone.
  VoidCallback? onAccessLost;

  final _laterErrors = StreamController<AppException>.broadcast();

  @override
  Stream<AppException> get laterErrors => _laterErrors.stream;

  String? _userId;
  bool _owner = false;
  int _session = 0;
  int _waitingFirst = 0;
  bool _archiveChecked = false;
  final List<StreamSubscription<Object?>> _subs = [];
  final Map<RepoFocus, _Focus> _focus = {};

  final _users = _Merged<AppUser>();
  final _authUids = _Merged<String>();
  final _materials = _Merged<MaterialItem>();
  final _purchases = _Merged<Purchase>();
  final _products = _Merged<Product>();
  final _jobs = _Merged<Job>();
  final _handIns = _Merged<HandIn>();
  final _rates = _Merged<Map<String, int>>();
  final _jobRates = _Merged<int>();
  final _payEntries = _Merged<PayEntry>();
  final _payments = _Merged<Payment>();
  final _payTotals = _Merged<(int, int)>();
  int _lastJobNumber = 0;

  static const _all = 'all';
  static const _current = 'current';

  /// The signed-in user's id, or null.
  String? get userId => _userId;

  // ---------------------------------------------------------------- session

  /// Starts listening for the signed-in user. Called by the sign-in service.
  void attach({required String userId, required bool owner}) {
    if (_userId == userId && _owner == owner) return;
    _reset();
    _userId = userId;
    _owner = owner;
    if (owner) {
      _listenAsOwner();
    } else {
      _listenAsWorker(userId);
    }
    notifyListeners();
  }

  /// Stops listening and forgets everything, e.g. on sign-out.
  void detach() {
    if (_userId == null) return;
    _reset();
    notifyListeners();
  }

  void _reset() {
    _session++;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    for (final f in _focus.values) {
      f.cancel();
    }
    _focus.clear();
    for (final m in [
      _users,
      _authUids,
      _materials,
      _purchases,
      _products,
      _jobs,
      _handIns,
      _rates,
      _jobRates,
      _payEntries,
      _payments,
      _payTotals,
    ]) {
      m.clear();
    }
    _lastJobNumber = 0;
    _userId = null;
    _owner = false;
    _waitingFirst = 0;
    _archiveChecked = false;
  }

  @override
  void dispose() {
    _reset();
    _laterErrors.close();
    super.dispose();
  }

  void _listenAsOwner() {
    _doc(countersDocPath, (d) => _lastJobNumber = d == null ? 0 : ((d['lastJobNumber'] as num?)?.toInt() ?? 0));
    _query(db.collection(Col.users), (snap) {
      _users.put(_all, _parse(snap, userFrom));
      _authUids.put(_all, {
        for (final d in snap.docs)
          if (d.data()['authUid'] is String) d.id: d.data()['authUid'] as String,
      });
    });
    _query(db.collection(Col.materials), (snap) => _materials.put(_all, _parse(snap, materialFrom)));
    _query(db.collection(Col.products), (snap) => _products.put(_all, _parse(snap, productFrom)));
    _query(db.collection(Col.rates), (snap) => _rates.put(_all, _parse(snap, (id, d) => ratesFrom(d))));
    _query(db.collection(Col.payTotals), (snap) => _payTotals.put(_all, _parse(snap, (id, d) => payTotalsFrom(d))));
    _query(
      db.collection(Col.purchases).orderBy('date', descending: true).limit(purchaseWindow),
      (snap) => _purchases.put(_all, _parse(snap, purchaseFrom)),
    );
    _query(db.collection(Col.jobs).where('archived', isEqualTo: false), (snap) => _jobs.put(_current, _parse(snap, jobFrom)));
    _query(db.collection(Col.handIns).where('archived', isEqualTo: false), (snap) => _handIns.put(_current, _parse(snap, handInFrom)));
  }

  void _listenAsWorker(String userId) {
    _doc('${Col.users}/$userId', (d) => _users.put(_all, d == null ? {} : {userId: userFrom(userId, d)}));
    _query(
      db.collection(Col.jobs).where('workerId', isEqualTo: userId).where('archived', isEqualTo: false),
      (snap) => _jobs.put(_current, _parse(snap, jobFrom)),
    );
    _query(
      db.collection(Col.handIns).where('workerId', isEqualTo: userId).where('archived', isEqualTo: false),
      (snap) => _handIns.put(_current, _parse(snap, handInFrom)),
    );
  }

  Map<String, T> _parse<T>(QuerySnapshot<Data> snap, T Function(String id, Data data) parse) {
    final out = <String, T>{};
    for (final d in snap.docs) {
      try {
        out[d.id] = parse(d.id, d.data());
      } catch (e) {
        debugPrint('APPRO: skipped ${d.reference.path}: $e');
      }
    }
    return out;
  }

  /// Listens to a query. The first answer of an always-on listener counts
  /// towards [loading]; a screen's listener counts towards its [_Focus].
  void _query(Query<Data> query, void Function(QuerySnapshot<Data> snap) onData, {_Focus? focus}) {
    final session = _session;
    var first = true;
    void arrived() {
      if (!first) return;
      first = false;
      if (focus != null) {
        focus.waiting--;
      } else {
        _waitingFirst--;
      }
    }

    if (focus != null) {
      focus.waiting++;
    } else {
      _waitingFirst++;
    }
    final sub = query.snapshots().listen(
      (snap) {
        if (session != _session) return;
        onData(snap);
        arrived();
        _changed();
      },
      onError: (Object e) {
        if (session != _session) return;
        arrived();
        _listenFailed(e);
      },
    );
    (focus?.subs ?? _subs).add(sub);
  }

  void _doc(String path, void Function(Data? data) onData, {_Focus? focus}) {
    final session = _session;
    var first = true;
    void arrived() {
      if (!first) return;
      first = false;
      if (focus != null) {
        focus.waiting--;
      } else {
        _waitingFirst--;
      }
    }

    if (focus != null) {
      focus.waiting++;
    } else {
      _waitingFirst++;
    }
    final sub = db
        .doc(path)
        .snapshots()
        .listen(
          (snap) {
            if (session != _session) return;
            try {
              onData(snap.data());
            } catch (e) {
              debugPrint('APPRO: skipped $path: $e');
            }
            arrived();
            _changed();
          },
          onError: (Object e) {
            if (session != _session) return;
            arrived();
            _listenFailed(e);
          },
        );
    (focus?.subs ?? _subs).add(sub);
  }

  void _changed() {
    if (_owner && !_archiveChecked && _waitingFirst == 0) {
      _archiveChecked = true;
      unawaited(_archiveOld());
    }
    notifyListeners();
  }

  void _listenFailed(Object e) {
    debugPrint('APPRO: listener failed: $e');
    if (e is FirebaseException && e.code == 'permission-denied') {
      onAccessLost?.call();
    } else {
      notifyListeners();
    }
  }

  /// Moves jobs closed long ago (and their hand-ins) out of the always-loaded set.
  Future<void> _archiveOld() async {
    final cutoff = now().subtract(archiveAfter);
    final jobs = _jobs.source(_current).values.where((j) => !j.isOpen && j.closedAt != null && j.closedAt!.isBefore(cutoff)).toList();
    if (jobs.isEmpty) return;
    final ids = {for (final j in jobs) j.id};
    final refs = [
      for (final j in jobs) _ref(Col.jobs, j.id),
      for (final h in _handIns.source(_current).values)
        if (ids.contains(h.jobId) && !h.isWaiting) _ref(Col.handIns, h.id),
    ];
    try {
      // Small batches: the rules look up the owner for every change, and a
      // batch may make only 20 such lookups.
      for (var i = 0; i < refs.length; i += 10) {
        final batch = db.batch();
        for (final ref in refs.skip(i).take(10)) {
          batch.update(ref, {'archived': true});
        }
        await _commit(batch);
      }
    } catch (e) {
      debugPrint('APPRO: archiving old jobs failed: $e');
    }
  }

  // ------------------------------------------------------------------ focus

  @override
  void watch(RepoFocus focus) {
    if (!_owner) return;
    final existing = _focus[focus];
    if (existing != null) {
      existing.count++;
      existing.release?.cancel();
      existing.release = null;
      return;
    }
    final f = _Focus();
    _focus[focus] = f;
    final key = _focusKey(focus);
    switch (focus) {
      case JobFocus(:final jobId):
        _doc('${Col.jobs}/$jobId', (d) => _jobs.put(key, d == null ? {} : {jobId: jobFrom(jobId, d)}), focus: f);
        _doc('${Col.jobRates}/$jobId', (d) {
          final rate = (d?['ratePaise'] as num?)?.toInt();
          _jobRates.put(key, rate == null ? {} : {jobId: rate});
        }, focus: f);
        _query(
          db.collection(Col.handIns).where('jobId', isEqualTo: jobId),
          (snap) => _handIns.put(key, _parse(snap, handInFrom)),
          focus: f,
        );
        _query(
          db.collection(Col.payEntries).where('jobId', isEqualTo: jobId),
          (snap) => _payEntries.put(key, _parse(snap, payEntryFrom)),
          focus: f,
        );
      case WorkerFocus(:final workerId):
        _query(db.collection(Col.jobs).where('workerId', isEqualTo: workerId), (snap) => _jobs.put(key, _parse(snap, jobFrom)), focus: f);
        _query(
          db.collection(Col.payEntries).where('workerId', isEqualTo: workerId),
          (snap) => _payEntries.put(key, _parse(snap, payEntryFrom)),
          focus: f,
        );
        _query(
          db.collection(Col.payments).where('workerId', isEqualTo: workerId),
          (snap) => _payments.put(key, _parse(snap, paymentFrom)),
          focus: f,
        );
    }
  }

  @override
  void unwatch(RepoFocus focus) {
    final f = _focus[focus];
    if (f == null) return;
    f.count--;
    if (f.count > 0) return;
    f.release?.cancel();
    f.release = Timer(releaseDelay, () => _release(focus, f));
  }

  void _release(RepoFocus focus, _Focus f) {
    if (_focus[focus] != f) return;
    _focus.remove(focus);
    f.cancel();
    final key = _focusKey(focus);
    for (final m in [_jobs, _handIns, _jobRates, _payEntries, _payments]) {
      m.drop(key);
    }
    notifyListeners();
  }

  @override
  bool focusLoading(RepoFocus focus) => (_focus[focus]?.waiting ?? 0) > 0;

  static String _focusKey(RepoFocus focus) => switch (focus) {
    JobFocus(:final jobId) => 'job:$jobId',
    WorkerFocus(:final workerId) => 'worker:$workerId',
  };

  // ------------------------------------------------------------------ reads

  @override
  DateTime now() => _clock();

  @override
  bool get loading => _userId != null && _waitingFirst > 0;

  @override
  List<AppUser> get workers {
    final list = _users.all.values.where((u) => !u.isAdmin).toList();
    list.sort((a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()));
    return list;
  }

  @override
  AppUser? userById(String id) => _users[id];

  @override
  List<MaterialItem> get materials {
    final list = _materials.all.values.toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  MaterialItem? materialById(String id) => _materials[id];

  @override
  List<Purchase> get purchases {
    final list = _purchases.all.values.toList();
    list.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  @override
  List<Product> get products {
    final list = _products.all.values.toList();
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
    final list = _jobs.all.values.toList();
    list.sort((a, b) => b.number.compareTo(a.number));
    return list;
  }

  @override
  Job? jobById(String id) => _jobs[id];

  @override
  List<HandIn> get handIns {
    final list = _handIns.all.values.toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Map<String, int> ratesFor(String workerId) => Map.unmodifiable(_rates[workerId] ?? const <String, int>{});

  @override
  int? jobRate(String jobId) => _jobRates[jobId];

  @override
  List<PayEntry> get payEntries {
    final list = _payEntries.all.values.toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  List<Payment> get payments {
    final list = _payments.all.values.toList();
    list.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  @override
  PaySummary payOf(String workerId) {
    final totals = _payTotals[workerId];
    return PaySummary(earnedPaise: totals?.$1 ?? 0, paidPaise: totals?.$2 ?? 0);
  }

  // ---------------------------------------------------------------- writing

  DocumentReference<Data> _ref(String collection, String id) => db.collection(collection).doc(id);

  String _newId(String collection) => db.collection(collection).doc().id;

  /// Sends a batch. Without internet Firestore keeps it on the phone and
  /// sends it later; after [commitWait] the screen moves on, and a later
  /// refusal goes to [laterErrors].
  Future<void> _commit(WriteBatch batch) async {
    final done = batch.commit();
    try {
      await done.timeout(commitWait);
    } on TimeoutException {
      unawaited(
        done.catchError((Object e) {
          debugPrint('APPRO: change refused later: $e');
          if (!_laterErrors.isClosed) _laterErrors.add(firestoreError(e));
        }),
      );
    } catch (e) {
      throw firestoreError(e);
    }
  }

  Future<String> _newLogin(String mobile, String pin) async {
    try {
      return await createLogin(loginEmail(mobile, pin), loginPassword(mobile, pin));
    } on AppException {
      rethrow;
    } catch (e) {
      throw firestoreError(e);
    }
  }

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
    final material = MaterialItem(
      id: _newId(Col.materials),
      nameEn: name,
      nameGu: nameGu.trim(),
      kind: kind,
      unit: unit,
      stock: fromMilli(toMilli(openingStock)),
      createdAt: at,
    );
    final batch = db.batch()..set(_ref(Col.materials, material.id), materialData(material));
    if (openingStock > 0) {
      final opening = Purchase(
        id: _newId(Col.purchases),
        materialId: material.id,
        quantity: openingStock,
        date: dateOnly(at),
        opening: true,
        createdAt: at,
      );
      batch.set(_ref(Col.purchases, opening.id), purchaseData(opening));
    }
    await _commit(batch);
    return material;
  }

  @override
  Future<void> updateMaterial(String id, {required String nameEn, required String nameGu, MaterialKind? kind}) async {
    if (_materials[id] == null) throw const AppException(AppError.notFound);
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final batch = db.batch()..update(_ref(Col.materials, id), {'nameEn': name, 'nameGu': nameGu.trim(), 'kind': ?kind?.name});
    await _commit(batch);
  }

  @override
  Future<Purchase> addPurchase({
    required String materialId,
    required double quantity,
    int? pricePaise,
    String vendor = '',
    required DateTime date,
  }) async {
    if (_materials[materialId] == null) throw const AppException(AppError.notFound);
    if (quantity <= 0) throw const AppException(AppError.quantityRequired);
    final purchase = Purchase(
      id: _newId(Col.purchases),
      materialId: materialId,
      quantity: quantity,
      pricePaise: pricePaise != null && pricePaise > 0 ? pricePaise : null,
      vendor: vendor.trim(),
      date: dateOnly(date),
      createdAt: now(),
    );
    final batch = db.batch()
      ..set(_ref(Col.purchases, purchase.id), purchaseData(purchase))
      ..update(_ref(Col.materials, materialId), {'stockMilli': FieldValue.increment(toMilli(quantity))});
    await _commit(batch);
    return purchase;
  }

  @override
  Future<void> deletePurchase(String id) async {
    final purchase = _purchases[id];
    if (purchase == null) throw const AppException(AppError.notFound);
    final batch = db.batch()..delete(_ref(Col.purchases, id));
    if (_materials[purchase.materialId] != null) {
      batch.update(_ref(Col.materials, purchase.materialId), {'stockMilli': FieldValue.increment(-toMilli(purchase.quantity))});
    }
    await _commit(batch);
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
    final all = _products.all.values;
    final becomesActive = active && (existing == null || !existing.active);
    if (becomesActive && all.where((p) => p.active).length >= maxActiveProducts) {
      throw const AppException(AppError.productLimit, count: maxActiveProducts);
    }
    final lines = <RecipeLine>[];
    final seen = <String>{};
    for (final line in recipe) {
      if (line.amount <= 0 || _materials[line.materialId] == null || !seen.add(line.materialId)) continue;
      lines.add(line);
    }
    final Product product;
    if (existing == null) {
      final nextOrder = all.isEmpty ? 0 : all.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
      product = Product(
        id: _newId(Col.products),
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
    await _commit(db.batch()..set(_ref(Col.products, product.id), productData(product)));
    return product;
  }

  // ------------------------------------------------------- owner: workers

  String _checkMobile(String mobile, {String? exceptUserId}) {
    final normal = normaliseMobile(mobile);
    if (normal == null) throw const AppException(AppError.invalidMobile);
    for (final u in _users.all.values) {
      if (u.mobile == normal && u.id != exceptUserId) throw const AppException(AppError.mobileInUse);
    }
    return normal;
  }

  Map<String, int> _cleanRates(Map<String, int> rates) {
    final clean = <String, int>{};
    rates.forEach((productId, paise) {
      if (paise > 0 && _products[productId] != null) clean[productId] = paise;
    });
    return clean;
  }

  AppUser _worker(String id) {
    final worker = _users[id];
    if (worker == null || worker.isAdmin) throw const AppException(AppError.notFound);
    return worker;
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
    final uid = await _newLogin(normal, pin);
    final worker = AppUser(
      id: _newId(Col.users),
      role: UserRole.worker,
      nameEn: name,
      nameGu: nameGu.trim(),
      mobile: normal,
      language: language,
      createdAt: now(),
    );
    final batch = db.batch()
      ..set(_ref(Col.users, worker.id), userData(worker, authUid: uid))
      ..set(_ref(Col.logins, uid), {'userId': worker.id})
      ..set(_ref(Col.rates, worker.id), {'rates': _cleanRates(ratesPaise)})
      ..set(_ref(Col.payTotals, worker.id), {'earnedPaise': 0, 'paidPaise': 0});
    await _commit(batch);
    return worker;
  }

  /// Points the worker's profile at a new sign-in account and stops the old one.
  void _moveLogin(WriteBatch batch, String userId, String newUid, Map<String, Object?> userChanges) {
    final oldUid = _authUids[userId];
    batch.set(_ref(Col.logins, newUid), {'userId': userId});
    if (oldUid != null && oldUid != newUid) batch.delete(_ref(Col.logins, oldUid));
    batch.update(_ref(Col.users, userId), {...userChanges, 'authUid': newUid});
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
    final worker = _worker(id);
    final name = nameEn.trim();
    if (name.isEmpty) throw const AppException(AppError.nameRequired);
    final normal = _checkMobile(mobile, exceptUserId: id);
    final changes = <String, Object?>{
      'nameEn': name,
      'nameGu': nameGu.trim(),
      'mobile': normal,
      'language': language.code,
      'active': active,
    };
    final batch = db.batch();
    if (normal != worker.mobile) {
      if (newPin == null || !isValidPin(newPin)) throw const AppException(AppError.invalidPin);
      _moveLogin(batch, id, await _newLogin(normal, newPin), changes);
    } else {
      batch.update(_ref(Col.users, id), changes);
    }
    await _commit(batch);
  }

  @override
  Future<void> resetPin(String workerId, String pin) async {
    final worker = _worker(workerId);
    if (!isValidPin(pin)) throw const AppException(AppError.invalidPin);
    final batch = db.batch();
    _moveLogin(batch, workerId, await _newLogin(worker.mobile, pin), const {});
    await _commit(batch);
  }

  @override
  Future<void> setRates(String workerId, Map<String, int> ratesPaise) async {
    _worker(workerId);
    await _commit(db.batch()..set(_ref(Col.rates, workerId), {'rates': _cleanRates(ratesPaise)}));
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
    final sent = materialsSent.where((s) => s.quantity > 0 && _materials[s.materialId] != null).toList();
    final at = now();
    final issuedAt = sameDay(date, at) ? at : DateTime(date.year, date.month, date.day, 9);
    var number = _lastJobNumber;
    for (final j in _jobs.all.values) {
      if (j.number > number) number = j.number;
    }
    number++;
    final job = Job(
      id: _newId(Col.jobs),
      number: number,
      workerId: workerId,
      productId: productId,
      productName: ProductName(product.nameEn, product.nameGu),
      pieces: pieces,
      materialsSent: sent,
      issuedAt: issuedAt,
    );
    final batch = db.batch()..set(_ref(Col.jobs, job.id), jobData(job));
    if (ratePaise > 0) {
      batch.set(_ref(Col.jobRates, job.id), {'workerId': workerId, 'jobNumber': number, 'ratePaise': ratePaise});
    }
    for (final s in sent) {
      batch.update(_ref(Col.materials, s.materialId), {'stockMilli': FieldValue.increment(-toMilli(s.quantity))});
    }
    batch.set(db.doc(countersDocPath), {'lastJobNumber': number}, SetOptions(merge: true));
    await _commit(batch);
    return job;
  }

  int _waitingFor(String jobId, {String? exceptHandInId}) {
    var total = 0;
    for (final h in _handIns.all.values) {
      if (h.jobId == jobId && h.isWaiting && h.id != exceptHandInId) total += h.total;
    }
    return total;
  }

  void _checkCounts(int good, int damaged, int allowed) {
    if (good < 0 || damaged < 0 || good + damaged <= 0) throw const AppException(AppError.quantityRequired);
    if (good + damaged > allowed) throw AppException(AppError.tooManyPieces, count: allowed < 0 ? 0 : allowed);
  }

  Future<int> _rateFor(String jobId) async {
    final known = _jobRates[jobId];
    if (known != null) return known;
    try {
      final snap = await _ref(Col.jobRates, jobId).get();
      return (snap.data()?['ratePaise'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw firestoreError(e);
    }
  }

  /// Adds confirmed pieces to the job (closing it when nothing is pending)
  /// and the pay for them.
  Future<PayEntry?> _applyConfirmed(
    WriteBatch batch,
    Job job,
    HandIn handIn, {
    required int good,
    required int damaged,
    required bool payDamaged,
    required DateTime at,
  }) async {
    final changes = <String, Object?>{'goodConfirmed': FieldValue.increment(good), 'damagedConfirmed': FieldValue.increment(damaged)};
    if (job.pieces - (job.returned + good + damaged) <= 0) {
      changes.addAll({'status': JobStatus.closed.name, 'closedAt': stamp(at), 'closedByHand': false});
    }
    batch.update(_ref(Col.jobs, job.id), changes);

    final rate = await _rateFor(job.id);
    final entry = PayEntry(
      id: _newId(Col.payEntries),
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
    batch
      ..set(_ref(Col.payEntries, entry.id), payEntryData(entry))
      ..set(_ref(Col.payTotals, job.workerId), {'earnedPaise': FieldValue.increment(entry.amountPaise)}, SetOptions(merge: true));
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
    final at = now();
    final batch = db.batch()
      ..update(_ref(Col.handIns, handInId), {
        'status': HandInStatus.confirmed.name,
        'decidedAt': stamp(at),
        'goodConfirmed': good,
        'damagedConfirmed': damaged,
      });
    final entry = await _applyConfirmed(batch, job, handIn, good: good, damaged: damaged, payDamaged: payDamaged, at: at);
    await _commit(batch);
    return entry;
  }

  @override
  Future<void> rejectHandIn(String handInId) async {
    final handIn = _handIns[handInId];
    if (handIn == null) throw const AppException(AppError.notFound);
    if (!handIn.isWaiting) throw const AppException(AppError.handInDone);
    await _commit(db.batch()..update(_ref(Col.handIns, handInId), {'status': HandInStatus.rejected.name, 'decidedAt': stamp(now())}));
  }

  @override
  Future<PayEntry?> recordReceived(String jobId, {required int good, required int damaged, required bool payDamaged}) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    _checkCounts(good, damaged, job.pending - _waitingFor(jobId));
    final at = now();
    final handIn = HandIn(
      id: _newId(Col.handIns),
      jobId: jobId,
      workerId: job.workerId,
      good: good,
      damaged: damaged,
      status: HandInStatus.confirmed,
      enteredBy: _userId ?? 'owner',
      createdAt: at,
      decidedAt: at,
      goodConfirmed: good,
      damagedConfirmed: damaged,
    );
    final batch = db.batch()..set(_ref(Col.handIns, handIn.id), decidedHandInData(handIn));
    final entry = await _applyConfirmed(batch, job, handIn, good: good, damaged: damaged, payDamaged: payDamaged, at: at);
    await _commit(batch);
    return entry;
  }

  @override
  Future<void> closeJob(String jobId) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    if (_waitingFor(jobId) > 0) throw const AppException(AppError.waitingFirst);
    await _commit(
      db.batch()
        ..update(_ref(Col.jobs, jobId), {'status': JobStatus.closed.name, 'closedAt': stamp(now()), 'closedByHand': job.pending > 0}),
    );
  }

  // ----------------------------------------------------------- owner: pay

  @override
  Future<Payment> recordPayment(String workerId, {required int amountPaise, required DateTime date, String note = ''}) async {
    _worker(workerId);
    if (amountPaise <= 0) throw const AppException(AppError.amountRequired);
    final payment = Payment(
      id: _newId(Col.payments),
      workerId: workerId,
      amountPaise: amountPaise,
      date: dateOnly(date),
      note: note.trim(),
      createdAt: now(),
    );
    final batch = db.batch()
      ..set(_ref(Col.payments, payment.id), paymentData(payment))
      ..set(_ref(Col.payTotals, workerId), {'paidPaise': FieldValue.increment(amountPaise)}, SetOptions(merge: true));
    await _commit(batch);
    return payment;
  }

  // --------------------------------------------------------------- worker

  @override
  Future<HandIn> submitHandIn(String jobId, {required int good, required int damaged}) async {
    final job = _jobs[jobId];
    if (job == null) throw const AppException(AppError.notFound);
    if (!job.isOpen) throw const AppException(AppError.jobClosed);
    _checkCounts(good, damaged, availableToHandIn(job, _handIns.all.values));
    final handIn = HandIn(
      id: _newId(Col.handIns),
      jobId: jobId,
      workerId: job.workerId,
      good: good,
      damaged: damaged,
      enteredBy: job.workerId,
      createdAt: now(),
    );
    await _commit(db.batch()..set(_ref(Col.handIns, handIn.id), newHandInData(handIn)));
    return handIn;
  }

  // ---------------------------------------------------------------- anyone

  @override
  Future<void> setLanguage(String userId, AppLanguage language) async {
    if (_users[userId] == null) throw const AppException(AppError.notFound);
    await _commit(db.batch()..update(_ref(Col.users, userId), {'language': language.code}));
  }
}

/// A screen's extra listeners.
class _Focus {
  int count = 1;
  int waiting = 0;
  Timer? release;
  final List<StreamSubscription<Object?>> subs = [];

  void cancel() {
    release?.cancel();
    for (final s in subs) {
      s.cancel();
    }
    subs.clear();
  }
}

/// Records from several listeners, by id. A record found by more than one
/// listener (a job both current and in a worker's history) is kept once.
class _Merged<T> {
  final Map<String, Map<String, T>> _bySource = {};
  Map<String, T>? _all;

  void put(String source, Map<String, T> items) {
    _bySource[source] = items;
    _all = null;
  }

  void drop(String source) {
    if (_bySource.remove(source) != null) _all = null;
  }

  void clear() {
    _bySource.clear();
    _all = null;
  }

  Map<String, T> source(String source) => _bySource[source] ?? const {};

  Map<String, T> get all {
    final cached = _all;
    if (cached != null) return cached;
    final out = <String, T>{};
    for (final items in _bySource.values) {
      out.addAll(items);
    }
    return _all = out;
  }

  T? operator [](String id) => all[id];
}
