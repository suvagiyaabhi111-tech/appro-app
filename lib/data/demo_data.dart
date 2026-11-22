import '../logic/calculations.dart';
import '../logic/format.dart';
import '../models/models.dart';
import 'memory_repository.dart';

/// Sample logins shown on the sign-in screen of the try-out build.
class DemoLogin {
  const DemoLogin(this.userId, this.mobile, this.pin);

  final String userId;
  final String mobile;
  final String pin;
}

const demoLogins = [
  DemoLogin('owner', '9800000001', '111111'),
  DemoLogin('ramesh', '9800000002', '2222'),
  DemoLogin('suresh', '9800000003', '3333'),
  DemoLogin('mahesh', '9800000004', '4444'),
];

/// The sample login with this mobile number and PIN, if there is one. In the
/// real app these logins open the sample data (for Google Play's reviewers),
/// but only when no real account has them.
DemoLogin? sampleLoginFor(String mobile, String pin) {
  final normal = normaliseMobile(mobile);
  for (final login in demoLogins) {
    if (login.mobile == normal && login.pin == pin) return login;
  }
  return null;
}

/// A repository filled with the same sample numbers as the mockups:
/// 15 kg raw material, 400 Part A, no Part B; sizes S, M, L, XL; three
/// workers with 190 pieces pending; Ramesh's 88 good + 2 damaged waiting for
/// the owner's OK. Dates are relative to today so the sample always looks
/// current.
MemoryRepository demoRepository({DateTime Function()? clock}) {
  final repo = MemoryRepository(clock: clock);
  final now = repo.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int days, [int hour = 10, int minute = 0]) =>
      today.subtract(Duration(days: days)).add(Duration(hours: hour, minutes: minute));

  final start = daysAgo(30);

  final users = [
    AppUser(
      id: 'owner',
      role: UserRole.admin,
      nameEn: 'Abhishek',
      nameGu: 'અભિષેક',
      mobile: '9800000001',
      language: AppLanguage.en,
      createdAt: start,
    ),
    AppUser(id: 'ramesh', role: UserRole.worker, nameEn: 'Ramesh', nameGu: 'રમેશ', mobile: '9800000002', createdAt: start),
    AppUser(id: 'suresh', role: UserRole.worker, nameEn: 'Suresh', nameGu: 'સુરેશ', mobile: '9800000003', createdAt: start),
    AppUser(id: 'mahesh', role: UserRole.worker, nameEn: 'Mahesh', nameGu: 'મહેશ', mobile: '9800000004', createdAt: start),
  ];

  final materials = [
    MaterialItem(id: 'raw', nameEn: 'Raw material', nameGu: 'કાચો માલ', kind: MaterialKind.raw, unit: MaterialUnit.kg, createdAt: start),
    MaterialItem(
      id: 'partA',
      nameEn: 'Part A',
      nameGu: 'પાર્ટ A',
      kind: MaterialKind.vendor,
      unit: MaterialUnit.piece,
      createdAt: start.add(const Duration(minutes: 1)),
    ),
    MaterialItem(
      id: 'partB',
      nameEn: 'Part B',
      nameGu: 'પાર્ટ B',
      kind: MaterialKind.vendor,
      unit: MaterialUnit.piece,
      createdAt: start.add(const Duration(minutes: 2)),
    ),
  ];
  final byId = {for (final m in materials) m.id: m};

  Purchase purchase(String id, String material, double qty, int days, {int? rupees, String vendor = ''}) => Purchase(
    id: id,
    materialId: material,
    quantity: qty,
    pricePaise: rupees == null ? null : rupees * 100,
    vendor: vendor,
    date: today.subtract(Duration(days: days)),
    createdAt: daysAgo(days, 11),
  );

  final purchases = [
    purchase('p-raw-1', 'raw', 45, 22, rupees: 8100, vendor: 'Shree Metals'),
    purchase('p-a-1', 'partA', 820, 22, rupees: 4100),
    purchase('p-b-1', 'partB', 150, 21, rupees: 2250),
    purchase('p-a-2', 'partA', 600, 11, rupees: 3000),
    purchase('p-raw-2', 'raw', 30, 9, rupees: 5400, vendor: 'Shree Metals'),
  ];

  List<RecipeLine> recipe(double perKg, {bool partB = false}) => [
    RecipeLine(materialId: 'raw', amount: perKg),
    const RecipeLine(materialId: 'partA', amount: 2),
    if (partB) const RecipeLine(materialId: 'partB', amount: 1),
  ];

  final products = [
    Product(id: 'S', nameEn: 'Size S', nameGu: 'સાઇઝ S', recipe: recipe(12), sortOrder: 0, createdAt: start),
    Product(id: 'M', nameEn: 'Size M', nameGu: 'સાઇઝ M', recipe: recipe(10), sortOrder: 1, createdAt: start),
    Product(id: 'L', nameEn: 'Size L', nameGu: 'સાઇઝ L', recipe: recipe(8), sortOrder: 2, createdAt: start),
    Product(id: 'XL', nameEn: 'Size XL', nameGu: 'સાઇઝ XL', recipe: recipe(6, partB: true), sortOrder: 3, createdAt: start),
  ];
  final productById = {for (final p in products) p.id: p};

  Job job(
    String id,
    int number,
    String worker,
    String product,
    int pieces,
    int issuedDaysAgo, {
    int good = 0,
    int damaged = 0,
    int? closedDaysAgo,
  }) {
    final p = productById[product]!;
    return Job(
      id: id,
      number: number,
      workerId: worker,
      productId: product,
      productName: ProductName(p.nameEn, p.nameGu),
      pieces: pieces,
      materialsSent: materialsForJob(pieces: pieces, recipe: p.recipe, materials: byId),
      issuedAt: daysAgo(issuedDaysAgo, 9, 30),
      status: closedDaysAgo == null ? JobStatus.open : JobStatus.closed,
      goodConfirmed: good,
      damagedConfirmed: damaged,
      closedAt: closedDaysAgo == null ? null : daysAgo(closedDaysAgo, 17),
    );
  }

  final jobs = [
    job('j8', 8, 'mahesh', 'XL', 150, 20, good: 150, closedDaysAgo: 14),
    job('j9', 9, 'ramesh', 'S', 120, 17, good: 120, closedDaysAgo: 11),
    job('j10', 10, 'mahesh', 'L', 80, 8, good: 50),
    job('j11', 11, 'suresh', 'S', 60, 5),
    job('j12', 12, 'ramesh', 'M', 100, 3),
  ];

  HandIn confirmed(String id, String jobId, String worker, int good, int days) => HandIn(
    id: id,
    jobId: jobId,
    workerId: worker,
    good: good,
    damaged: 0,
    status: HandInStatus.confirmed,
    enteredBy: worker,
    createdAt: daysAgo(days, 16),
    decidedAt: daysAgo(days, 17),
    goodConfirmed: good,
    damagedConfirmed: 0,
  );

  final handIns = [
    confirmed('h8', 'j8', 'mahesh', 150, 14),
    confirmed('h9', 'j9', 'ramesh', 120, 11),
    confirmed('h10', 'j10', 'mahesh', 50, 3),
    HandIn(
      id: 'h12',
      jobId: 'j12',
      workerId: 'ramesh',
      good: 88,
      damaged: 2,
      enteredBy: 'ramesh',
      createdAt: now.subtract(const Duration(hours: 1, minutes: 20)),
    ),
  ];

  final jobRates = {'j8': 1600, 'j9': 1000, 'j10': 1400, 'j11': 1100, 'j12': 1200};

  PayEntry pay(String id, Job j, String handInId, int good, int days) => PayEntry(
    id: id,
    workerId: j.workerId,
    jobId: j.id,
    handInId: handInId,
    jobNumber: j.number,
    productName: j.productName,
    good: good,
    damaged: 0,
    damagedPaid: false,
    ratePaise: jobRates[j.id]!,
    date: daysAgo(days, 17),
  );

  final jobById = {for (final j in jobs) j.id: j};

  repo.load(
    users: users,
    pins: {for (final l in demoLogins) l.userId: l.pin},
    materials: materials,
    purchases: purchases,
    products: products,
    jobs: jobs,
    handIns: handIns,
    rates: {
      'ramesh': {'S': 1000, 'M': 1200, 'L': 1400, 'XL': 1600},
      'mahesh': {'S': 1000, 'M': 1200, 'L': 1400, 'XL': 1600},
      'suresh': {'S': 1100, 'M': 1300, 'L': 1500, 'XL': 1700},
    },
    jobRates: jobRates,
    payEntries: [
      pay('pe8', jobById['j8']!, 'h8', 150, 14),
      pay('pe9', jobById['j9']!, 'h9', 120, 11),
      pay('pe10', jobById['j10']!, 'h10', 50, 3),
    ],
    payments: [
      Payment(
        id: 'pay1',
        workerId: 'mahesh',
        amountPaise: 240000,
        date: today.subtract(const Duration(days: 13)),
        createdAt: daysAgo(13, 18),
      ),
      Payment(
        id: 'pay2',
        workerId: 'ramesh',
        amountPaise: 100000,
        date: today.subtract(const Duration(days: 8)),
        createdAt: daysAgo(8, 18),
      ),
    ],
  );
  return repo;
}
