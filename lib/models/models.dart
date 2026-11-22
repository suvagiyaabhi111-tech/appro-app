// Data the app works with. Money is kept in paise (₹1 = 100 paise) as whole
// numbers so sums never pick up rounding errors. Material quantities are
// doubles because raw material is weighed (kg) or counted in sheets.

enum UserRole { admin, worker }

enum AppLanguage {
  en,
  gu;

  String get code => name;

  static AppLanguage fromCode(String? code) => code == 'gu' ? AppLanguage.gu : AppLanguage.en;
}

enum MaterialKind { raw, vendor }

enum MaterialUnit { kg, sheet, piece }

/// How a recipe line is read. Weighed or sheet materials say how many
/// pieces one unit makes (1 kg makes 10 pieces). Counted parts say how many
/// are needed for one piece (2 of Part A per piece).
enum RecipeMode { piecesPerUnit, unitsPerPiece }

enum JobStatus { open, closed }

enum HandInStatus { waiting, confirmed, rejected }

/// Something with a name in English and in Gujarati.
mixin Bilingual {
  String get nameEn;
  String get nameGu;

  /// The name to show in [lang]; falls back to English when no Gujarati name was given.
  String label(AppLanguage lang) {
    if (lang == AppLanguage.gu && nameGu.trim().isNotEmpty) return nameGu;
    return nameEn;
  }
}

class AppUser with Bilingual {
  const AppUser({
    required this.id,
    required this.role,
    required this.nameEn,
    this.nameGu = '',
    required this.mobile,
    this.language = AppLanguage.gu,
    this.active = true,
    required this.createdAt,
  });

  final String id;
  final UserRole role;
  @override
  final String nameEn;
  @override
  final String nameGu;
  final String mobile;
  final AppLanguage language;
  final bool active;
  final DateTime createdAt;

  bool get isAdmin => role == UserRole.admin;

  AppUser copyWith({String? nameEn, String? nameGu, String? mobile, AppLanguage? language, bool? active}) {
    return AppUser(
      id: id,
      role: role,
      nameEn: nameEn ?? this.nameEn,
      nameGu: nameGu ?? this.nameGu,
      mobile: mobile ?? this.mobile,
      language: language ?? this.language,
      active: active ?? this.active,
      createdAt: createdAt,
    );
  }
}

class MaterialItem with Bilingual {
  const MaterialItem({
    required this.id,
    required this.nameEn,
    this.nameGu = '',
    required this.kind,
    required this.unit,
    this.stock = 0,
    required this.createdAt,
  });

  final String id;
  @override
  final String nameEn;
  @override
  final String nameGu;
  final MaterialKind kind;
  final MaterialUnit unit;

  /// Purchases minus material sent out in jobs. Never typed in directly.
  final double stock;
  final DateTime createdAt;

  RecipeMode get recipeMode => unit == MaterialUnit.piece ? RecipeMode.unitsPerPiece : RecipeMode.piecesPerUnit;

  MaterialItem copyWith({String? nameEn, String? nameGu, MaterialKind? kind, double? stock}) {
    return MaterialItem(
      id: id,
      nameEn: nameEn ?? this.nameEn,
      nameGu: nameGu ?? this.nameGu,
      kind: kind ?? this.kind,
      unit: unit,
      stock: stock ?? this.stock,
      createdAt: createdAt,
    );
  }
}

class Purchase {
  const Purchase({
    required this.id,
    required this.materialId,
    required this.quantity,
    this.pricePaise,
    this.vendor = '',
    required this.date,
    this.opening = false,
    required this.createdAt,
  });

  final String id;
  final String materialId;
  final double quantity;
  final int? pricePaise;
  final String vendor;
  final DateTime date;

  /// Stock the owner already had when the material was added to the app.
  final bool opening;
  final DateTime createdAt;
}

class RecipeLine {
  const RecipeLine({required this.materialId, required this.amount});

  final String materialId;

  /// Pieces made from one unit (kg, sheet), or units needed for one piece
  /// (counted parts). See [MaterialItem.recipeMode].
  final double amount;

  RecipeLine copyWith({double? amount}) => RecipeLine(materialId: materialId, amount: amount ?? this.amount);
}

class Product with Bilingual {
  const Product({
    required this.id,
    required this.nameEn,
    this.nameGu = '',
    this.recipe = const [],
    this.active = true,
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  @override
  final String nameEn;
  @override
  final String nameGu;
  final List<RecipeLine> recipe;
  final bool active;
  final int sortOrder;
  final DateTime createdAt;

  Product copyWith({String? nameEn, String? nameGu, List<RecipeLine>? recipe, bool? active}) {
    return Product(
      id: id,
      nameEn: nameEn ?? this.nameEn,
      nameGu: nameGu ?? this.nameGu,
      recipe: recipe ?? this.recipe,
      active: active ?? this.active,
      sortOrder: sortOrder,
      createdAt: createdAt,
    );
  }
}

/// One material handed to a worker with a job. Names are copied onto the job
/// so a worker's phone can show them without reading the owner's stock.
class MaterialSent with Bilingual {
  const MaterialSent({required this.materialId, required this.nameEn, this.nameGu = '', required this.unit, required this.quantity});

  final String materialId;
  @override
  final String nameEn;
  @override
  final String nameGu;
  final MaterialUnit unit;
  final double quantity;
}

/// A product name copied onto a job, for the same reason as [MaterialSent].
class ProductName with Bilingual {
  const ProductName(this.nameEn, this.nameGu);

  @override
  final String nameEn;
  @override
  final String nameGu;
}

class Job {
  const Job({
    required this.id,
    required this.number,
    required this.workerId,
    required this.productId,
    required this.productName,
    required this.pieces,
    this.materialsSent = const [],
    required this.issuedAt,
    this.status = JobStatus.open,
    this.goodConfirmed = 0,
    this.damagedConfirmed = 0,
    this.closedAt,
    this.closedByHand = false,
  });

  final String id;
  final int number;
  final String workerId;
  final String productId;
  final ProductName productName;
  final int pieces;
  final List<MaterialSent> materialsSent;
  final DateTime issuedAt;
  final JobStatus status;
  final int goodConfirmed;
  final int damagedConfirmed;
  final DateTime? closedAt;
  final bool closedByHand;

  bool get isOpen => status == JobStatus.open;

  /// Good plus damaged pieces the owner has confirmed.
  int get returned => goodConfirmed + damagedConfirmed;

  /// Pieces still with the worker. A closed job has nothing pending.
  int get pending {
    if (!isOpen) return 0;
    final left = pieces - returned;
    return left < 0 ? 0 : left;
  }

  /// Pieces that never came back on a job closed by hand.
  int get shortAtClose => !isOpen && closedByHand ? (pieces - returned).clamp(0, pieces) : 0;

  Job copyWith({JobStatus? status, int? goodConfirmed, int? damagedConfirmed, DateTime? closedAt, bool? closedByHand}) {
    return Job(
      id: id,
      number: number,
      workerId: workerId,
      productId: productId,
      productName: productName,
      pieces: pieces,
      materialsSent: materialsSent,
      issuedAt: issuedAt,
      status: status ?? this.status,
      goodConfirmed: goodConfirmed ?? this.goodConfirmed,
      damagedConfirmed: damagedConfirmed ?? this.damagedConfirmed,
      closedAt: closedAt ?? this.closedAt,
      closedByHand: closedByHand ?? this.closedByHand,
    );
  }
}

/// Finished pieces handed back for a job. The worker enters good and damaged
/// pieces; the owner confirms them (possibly with changed counts) or marks
/// them as not received.
class HandIn {
  const HandIn({
    required this.id,
    required this.jobId,
    required this.workerId,
    required this.good,
    required this.damaged,
    this.status = HandInStatus.waiting,
    required this.enteredBy,
    required this.createdAt,
    this.decidedAt,
    this.goodConfirmed,
    this.damagedConfirmed,
  });

  final String id;
  final String jobId;
  final String workerId;
  final int good;
  final int damaged;
  final HandInStatus status;

  /// User id of whoever entered it: the worker, or the owner for pieces
  /// brought to them directly.
  final String enteredBy;
  final DateTime createdAt;
  final DateTime? decidedAt;
  final int? goodConfirmed;
  final int? damagedConfirmed;

  int get total => good + damaged;
  bool get isWaiting => status == HandInStatus.waiting;

  /// The counts that stand: confirmed counts once confirmed, else as entered.
  int get finalGood => goodConfirmed ?? good;
  int get finalDamaged => damagedConfirmed ?? damaged;
  int get finalTotal => finalGood + finalDamaged;

  bool get countChanged => status == HandInStatus.confirmed && (finalGood != good || finalDamaged != damaged);

  HandIn decide({required HandInStatus status, required DateTime at, int? good, int? damaged}) {
    return HandIn(
      id: id,
      jobId: jobId,
      workerId: workerId,
      good: this.good,
      damaged: this.damaged,
      status: status,
      enteredBy: enteredBy,
      createdAt: createdAt,
      decidedAt: at,
      goodConfirmed: good,
      damagedConfirmed: damaged,
    );
  }
}

/// Pay for one confirmed hand-in. Only the owner can read these.
class PayEntry {
  const PayEntry({
    required this.id,
    required this.workerId,
    required this.jobId,
    required this.handInId,
    required this.jobNumber,
    required this.productName,
    required this.good,
    required this.damaged,
    required this.damagedPaid,
    required this.ratePaise,
    required this.date,
  });

  final String id;
  final String workerId;
  final String jobId;
  final String handInId;
  final int jobNumber;
  final ProductName productName;
  final int good;
  final int damaged;
  final bool damagedPaid;
  final int ratePaise;
  final DateTime date;

  int get piecesPaid => good + (damagedPaid ? damaged : 0);
  int get amountPaise => piecesPaid * ratePaise;
}

/// Money the owner paid a worker. Only the owner can read these.
class Payment {
  const Payment({
    required this.id,
    required this.workerId,
    required this.amountPaise,
    required this.date,
    this.note = '',
    required this.createdAt,
  });

  final String id;
  final String workerId;
  final int amountPaise;
  final DateTime date;
  final String note;
  final DateTime createdAt;
}
