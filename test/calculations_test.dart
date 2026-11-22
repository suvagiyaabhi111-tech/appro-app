import 'package:appro/logic/calculations.dart';
import 'package:appro/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

MaterialItem material(String id, MaterialUnit unit, double stock) => MaterialItem(
  id: id,
  nameEn: id,
  kind: unit == MaterialUnit.piece ? MaterialKind.vendor : MaterialKind.raw,
  unit: unit,
  stock: stock,
  createdAt: DateTime(2026),
);

void main() {
  final materials = {
    'raw': material('raw', MaterialUnit.kg, 15),
    'partA': material('partA', MaterialUnit.piece, 400),
    'partB': material('partB', MaterialUnit.piece, 0),
    'sheet': material('sheet', MaterialUnit.sheet, 7),
  };

  group('piecesAllowed', () {
    test('kg and sheets: stock × pieces per unit', () {
      expect(piecesAllowed(stock: 15, mode: RecipeMode.piecesPerUnit, amount: 10), 150);
      expect(piecesAllowed(stock: 7, mode: RecipeMode.piecesPerUnit, amount: 6), 42);
    });

    test('counted parts: stock ÷ parts per piece, rounded down', () {
      expect(piecesAllowed(stock: 400, mode: RecipeMode.unitsPerPiece, amount: 2), 200);
      expect(piecesAllowed(stock: 401, mode: RecipeMode.unitsPerPiece, amount: 2), 200);
    });

    test('floating point noise does not lose a piece', () {
      expect(piecesAllowed(stock: 0.3, mode: RecipeMode.piecesPerUnit, amount: 10), 3);
      expect(piecesAllowed(stock: 1.1, mode: RecipeMode.piecesPerUnit, amount: 10), 11);
    });

    test('empty or negative stock allows nothing; amount 0 limits nothing', () {
      expect(piecesAllowed(stock: 0, mode: RecipeMode.unitsPerPiece, amount: 1), 0);
      expect(piecesAllowed(stock: -5, mode: RecipeMode.piecesPerUnit, amount: 10), 0);
      expect(piecesAllowed(stock: 10, mode: RecipeMode.piecesPerUnit, amount: 0), isNull);
    });
  });

  group('canMake', () {
    test('matches the spec example: Size M can make 150, raw material first', () {
      final result = canMake(const [RecipeLine(materialId: 'raw', amount: 10), RecipeLine(materialId: 'partA', amount: 2)], materials);
      expect(result.pieces, 150);
      expect(result.limitingMaterialId, 'raw');
      expect(result.hasRecipe, isTrue);
    });

    test('a part with no stock stops the product', () {
      final result = canMake(const [
        RecipeLine(materialId: 'raw', amount: 6),
        RecipeLine(materialId: 'partA', amount: 2),
        RecipeLine(materialId: 'partB', amount: 1),
      ], materials);
      expect(result.pieces, 0);
      expect(result.limitingMaterialId, 'partB');
    });

    test('no recipe lines, or only zero amounts, means no recipe', () {
      expect(canMake(const [], materials).hasRecipe, isFalse);
      expect(canMake(const [RecipeLine(materialId: 'raw', amount: 0)], materials).hasRecipe, isFalse);
      expect(canMake(const [RecipeLine(materialId: 'gone', amount: 3)], materials).hasRecipe, isFalse);
    });
  });

  group('materialNeeded', () {
    test('kg rounds up to 10 grams', () {
      expect(materialNeeded(pieces: 100, unit: MaterialUnit.kg, amount: 10), 10);
      expect(materialNeeded(pieces: 105, unit: MaterialUnit.kg, amount: 12), 8.75);
      expect(materialNeeded(pieces: 100, unit: MaterialUnit.kg, amount: 3), 33.34);
    });

    test('sheets and parts round up to whole units', () {
      expect(materialNeeded(pieces: 100, unit: MaterialUnit.sheet, amount: 6), 17);
      expect(materialNeeded(pieces: 100, unit: MaterialUnit.piece, amount: 2), 200);
      expect(materialNeeded(pieces: 3, unit: MaterialUnit.piece, amount: 0.5), 2);
    });

    test('nothing needed for 0 pieces or amount 0', () {
      expect(materialNeeded(pieces: 0, unit: MaterialUnit.kg, amount: 10), 0);
      expect(materialNeeded(pieces: 10, unit: MaterialUnit.kg, amount: 0), 0);
    });

    test('materialsForJob copies names and skips unused lines', () {
      final sent = materialsForJob(
        pieces: 100,
        recipe: const [
          RecipeLine(materialId: 'raw', amount: 10),
          RecipeLine(materialId: 'partA', amount: 2),
          RecipeLine(materialId: 'partB', amount: 0),
        ],
        materials: materials,
      );
      expect(sent.map((s) => s.materialId), ['raw', 'partA']);
      expect(sent.map((s) => s.quantity), [10, 200]);
    });
  });

  group('pay', () {
    test('damaged pieces are paid only when ticked', () {
      expect(payForHandIn(good: 88, damaged: 2, payDamaged: false, ratePaise: 1200), 105600);
      expect(payForHandIn(good: 88, damaged: 2, payDamaged: true, ratePaise: 1200), 108000);
    });

    test('owed is earned minus paid, per worker', () {
      final entries = [
        PayEntry(
          id: '1',
          workerId: 'r',
          jobId: 'j9',
          handInId: 'h9',
          jobNumber: 9,
          productName: const ProductName('S', ''),
          good: 120,
          damaged: 0,
          damagedPaid: false,
          ratePaise: 1000,
          date: DateTime(2026),
        ),
        PayEntry(
          id: '2',
          workerId: 'r',
          jobId: 'j12',
          handInId: 'h12',
          jobNumber: 12,
          productName: const ProductName('M', ''),
          good: 88,
          damaged: 2,
          damagedPaid: false,
          ratePaise: 1200,
          date: DateTime(2026),
        ),
        PayEntry(
          id: '3',
          workerId: 'other',
          jobId: 'j1',
          handInId: 'h1',
          jobNumber: 1,
          productName: const ProductName('M', ''),
          good: 10,
          damaged: 0,
          damagedPaid: false,
          ratePaise: 1200,
          date: DateTime(2026),
        ),
      ];
      final payments = [Payment(id: 'p', workerId: 'r', amountPaise: 100000, date: DateTime(2026), createdAt: DateTime(2026))];
      final summary = paySummary('r', entries, payments);
      expect(summary.earnedPaise, 225600);
      expect(summary.paidPaise, 100000);
      expect(summary.owedPaise, 125600);
    });
  });

  group('pending', () {
    Job job({int pieces = 100, int good = 0, int damaged = 0, JobStatus status = JobStatus.open}) => Job(
      id: 'j',
      number: 1,
      workerId: 'w',
      productId: 'p',
      productName: const ProductName('M', ''),
      pieces: pieces,
      issuedAt: DateTime(2026),
      status: status,
      goodConfirmed: good,
      damagedConfirmed: damaged,
    );

    HandIn handIn(int good, int damaged, HandInStatus status) => HandIn(
      id: 'h$good$damaged${status.name}',
      jobId: 'j',
      workerId: 'w',
      good: good,
      damaged: damaged,
      status: status,
      enteredBy: 'w',
      createdAt: DateTime(2026),
    );

    test('pending is issued minus confirmed good and damaged', () {
      expect(job(good: 88, damaged: 2).pending, 10);
      expect(job(good: 88, damaged: 2, status: JobStatus.closed).pending, 0);
    });

    test('only waiting hand-ins reduce what can still be handed in', () {
      final j = job(good: 50);
      final list = [handIn(20, 1, HandInStatus.waiting), handIn(5, 0, HandInStatus.rejected), handIn(50, 0, HandInStatus.confirmed)];
      expect(waitingPieces('j', list), 21);
      expect(availableToHandIn(j, list), 29);
    });

    test('a job closed by hand records what never came back', () {
      final closed = job(good: 97, damaged: 1, status: JobStatus.closed).copyWith(closedByHand: true);
      expect(closed.shortAtClose, 2);
    });
  });
}
