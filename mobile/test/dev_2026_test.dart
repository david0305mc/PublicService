import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  for (final (year, track) in [
    for (final y in [2026, 2025, 2024, 2023]) (y, 'computer-9'),
    (2026, 'building-9'),
    (2026, 'electric-9'),
    (2026, 'machine-9'),
    (2026, 'farmer-9'),
    (2026, 'librarian-9'),
    (2026, 'chemical-9'),
    (2026, 'safety-9'),
    (2026, 'electronics-9'),
    (2026, 'environment-9'),
    (2026, 'communications-9'),
    (2026, 'forest-9'),
    (2026, 'cadastral-9'),
    (2026, 'nursing-8'),
    (2026, 'health-9'),
    (2026, 'protection-9'),
    (2026, 'railway-9'),
    (2026, 'prosecution-9'),
    (2026, 'narcotics-9'),
    (2026, 'labor-9'),
    (2026, 'counseling-9'),
    (2026, 'database-9'),
    (2026, 'wireless-9'),
    (2026, 'landscape-9'),
    (2026, 'network-9'),
    (2026, 'migration-9'),
    (2026, 'corrections-9'),
    (2026, 'election-9'),
    (2026, 'statistics-9'),
    (2026, 'tax-9'),
    (2026, 'customs-9'),
  ]) {
    final subjects = switch (track) {
      'prosecution-9' || 'narcotics-9' => ['criminal', 'procedure'],
      'protection-9' => ['criminology'],
      'railway-9' => ['criminalgeneral', 'procedureintro'],
      'labor-9' => ['laborintro'],
      'counseling-9' => ['laborintro', 'counseling'],
      'database-9' => ['database', 'algorithms'],
      'wireless-9' => ['wireless', 'electronics'],
      'landscape-9' => ['landscapeplan', 'landscape'],
      'network-9' => ['network', 'systemsecurity'],
      'migration-9' => ['international'],
      'corrections-9' => ['corrections', 'procedureintro'],
      'election-9' => ['election'],
      'statistics-9' => ['economicsintro', 'statisticsintro'],
      'communications-9' => ['communications', 'electronics'],
      'forest-9' => ['management', 'forest'],
      'cadastral-9' => ['cadastralcomputing', 'cadastralsurvey'],
      'nursing-8' => ['nursing', 'communitynursing'],
      'health-9' => ['publichealth', 'health'],
      'building-9' => ['construction', 'structure'],
      'tax-9' => ['accounting', 'tax', 'localtax'],
      'customs-9' => ['accountingprinciples', 'customs'],
      'environment-9' => ['chemistry', 'engineering'],
      'electronics-9' => ['electronics'],
      'safety-9' => ['safety', 'disaster'],
      'chemical-9' => ['industrialchemistry', 'chemicalengineering'],
      'librarian-9' => ['libraryreference', 'libraryorganization'],
      'farmer-9' => ['food', 'crop'],
      'machine-9' => ['machine', 'design'],
      'electric-9' => ['electrical', 'machines'],
      _ => ['computer', 'security'],
    };
    final exams = switch (track) {
      'customs-9' || 'prosecution-9' || 'narcotics-9' => ['national'],
      'protection-9' || 'railway-9' || 'landscape-9' || 'wireless-9' => ['national'],
      'database-9' || 'labor-9' || 'counseling-9' || 'network-9' => ['national'],
      'statistics-9' || 'election-9' || 'corrections-9' || 'migration-9' => ['national'],
      'librarian-9' || 'nursing-8' || 'health-9' || 'cadastral-9' || 'communications-9' => ['local'],
      _ => ['national', 'local'],
    };
    test('$year $track papers restore all graded answers', () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam(track, exams);
      final papers = c.myPapers
          .where((p) => p.year == year && subjects.contains(p.subject))
          .toList();
      if (track == 'tax-9') {
        expect(papers.where((p) => p.subject == 'accounting'), hasLength(2));
        final local = papers.singleWhere((p) => p.subject == 'localtax');
        expect(local.questions.map((q) => q.id), contains('official-2026-local-localtax-17'));
        expect(local.questions.last.id, 'official-2026-local-localtax-20');
        final tax = papers.singleWhere((p) => p.subject == 'tax');
        expect(tax.questions.first.id, 'official-2026-national-tax-01');
      } else if (track == 'customs-9') {
        expect(c.examSubjects, isNot(contains('accounting')));
        expect(papers.where((p) => p.subject == 'accountingprinciples'), hasLength(1));
        final customs = papers.singleWhere((p) => p.subject == 'customs');
        expect(customs.questions.first.id, 'official-2026-national-customs-01');
      } else {
        expect(papers, hasLength(subjects.length * exams.length));
      }
      for (final p in papers) {
        if (track == 'nursing-8') expect(p.coverTitle, '지방직\n8급');
        if(p.subject=='localtax'){expect(p.questions[16].pendingExplanation,isTrue);expect(p.questions[16].key,[1]);}
        if (p.questions.first.id == 'official-2026-national-management-01') {
          expect(p.questions[13].id, 'official-2026-national-management-14');
          expect(p.questions[13].key.single, 0);
          expect(p.questions.last.id, 'official-2026-national-management-20');
        }
        expect(p.questions, hasLength(20));
        expect(p.partiallyReviewed, isFalse);
        expect(
          p.booklet,
          {
            2026: ['가', 'D'],
            2025: ['나', 'B'],
            2024: ['가', 'C'],
            2023: ['나', 'B'],
          }[year]![p.questions.first.id.contains('-local-') ? 1 : 0],
        );
        await c.openPaper(p);
        await c.star(p.questions.first.id);
        for (final q in p.questions) {
          expect(
            q.key,
            hasLength(q.id == 'official-2023-national-computer-17' ? 2 : 1),
          );
          await c.answer(q, q.key.last, 'sure');
          if (q != p.questions.last) await c.next();
        }
      }
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(c.export());
      expect(restored.attempts, hasLength(papers.expand((p) => p.questions).length));
      expect(restored.attempts.every((a) => a['correct'] == true), isTrue);
      for (final p in papers) {
        final total = p.questions.length;
        expect(restored.paperTotal(p), total);
        expect(restored.paperDone(p), total);
        expect(restored.paperCorrect(p), total);
        expect(restored.paperCheckpoint(p)!['index'], total - 1);
        expect(restored.state['bookmarks'], contains(p.questions.first.id));
      }
    });
  }
  test('2024 criminal papers show the case law instruction once', () {
    for (final subject in [
      'criminal',
      'criminalgeneral',
      'procedure',
      'procedureintro',
    ]) {
      for (var n = 1; n <= 20; n++) {
        final number = n.toString().padLeft(2, '0');
        final q = bank.byId['official-2024-national-$subject-$number']!;
        expect('판례에 의함'.allMatches(q.body), hasLength(1));
      }
    }
  });

  test('2025 accounting papers show the original assumptions once', () {
    for (final paper in [
      'national-accountingprinciples',
      'national-accounting',
      'local-accounting',
    ]) {
      for (var n = 1; n <= 20; n++) {
        final number = n.toString().padLeft(2, '0');
        final q = bank.byId['official-2025-$paper-$number']!;
        expect('본 과목 풀이 시'.allMatches(q.body), hasLength(1));
        expect(q.body, contains('매년 1월 1일부터 12월 31일까지'));
        expect(q.body, contains('한국채택국제회계기준'));
        expect(q.body, contains('법인세 효과'));
      }
    }
  });
  test('legacy customs backup retains accounting progress and shows the national syllabus', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('customs-9', ['national']);
    c.state['settings']['mobileExamSources'] = ['local'];
    final old = bank.byId['official-2026-local-accounting-01']!;
    await c.start([old]);
    await c.star(old.id);
    await c.answer(old, old.key.first, 'sure');
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(c.export());
    expect(restored.attempts.single['correct'], isTrue);
    expect(restored.state['bookmarks'], contains(old.id));
    expect(restored.myPapers.map((p) => p.subject), contains('accountingprinciples'));
    expect(restored.myPapers.every((p) => p.source == 'national'), isTrue);
  });
  testWidgets('2025 statistical tables and equations at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final n in ['03', '07', '08', '11', '12', '16', '19', '20']) {
      final q = bank.byId['official-2025-national-statisticsintro-$n']!;
      expect(q.body, isNot(contains('LDOTS')));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 quantum numbers and charges at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final n in ['01', '04', '08', '20']) {
      final q = bank.byId['official-2025-national-chemistry-$n']!;
      if (n == '01') expect(q.body, contains('ClO₄⁻'));
      if (n == '04') expect(q.body, contains('＋1/2'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 chemical cycle at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.byId['official-2025-national-chemicalengineering-16']!;
    expect(q.body, contains('공정별 에너지 변화'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('2025 design tolerances and exponents at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final n in ['06', '07', '09', '12', '20']) {
      final q = bank.byId['official-2025-national-design-$n']!;
      if (n == '07') expect(q.body, contains('μm'));
      if (n == '20') expect(q.body, contains('≥'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 economics tables and equations at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final n in ['05', '07', '08', '12', '15', '17', '19', '20']) {
      final q = bank.byId['official-2025-national-economicsintro-$n']!;
      if (n == '05') {
        expect('<table'.allMatches(q.body), hasLength(4));
        expect(q.body, contains('게임 D'));
      }
      if (n == '17') expect(q.body, contains('Y재 가격'));
      if (n == '20') expect(q.body, contains('한계비용(만 원)'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 logic and resonance at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '05']) {
      final q = bank.byId['official-2025-local-electronics-$number']!;
      expect(q.body, contains(number == '01' ? '출력 F' : '<sup>5'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 radar and Fourier integral at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['08', '16', '17']) {
      final q = bank.byId['official-2025-local-communications-$number']!;
      if (number == '08') expect(q.body, contains('<sup>8'));
      if (number == '17') expect(q.body, contains('<sup>−jωt'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 chemistry charges at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['09', '16', '18']) {
      final q = bank.byId['official-2025-local-chemistry-$number']!;
      if (number == '09') expect(q.body, contains('<sup>－1'));
      if (number == '18') expect(q.body, contains('<sup>＋'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 local reaction rates at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['06', '07', '17']) {
      final q = bank.byId['official-2025-local-chemicalengineering-$number']!;
      if (number == '06') expect(q.body, contains('k₋₁'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 bearing coefficients and chain speed at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['15', '19']) {
      final q = bank.byId['official-2025-local-design-$number']!;
      expect(q.body, contains(number == '15' ? '0.68' : 'cot'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('2025 process memory blank at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.byId['official-2025-national-systemsecurity-19']!;
    expect(q.body, contains('그중 □은 프로세스'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('2025 ESP tunnel packet at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.byId['official-2025-national-network-20']!;
    expect(q.body, contains('(가) │ (나) │ (다) │ TCP │ 데이터 │ …'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('2025 database relations and schedules at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['03', '07', '09', '10', '12', '15', '18']) {
      final q = bank.byId['official-2025-national-database-$number']!;
      expect(q.body, contains('<table'));
      if (number == '07') {
        expect(q.body, contains('<u>CID</u>'));
        expect(q.body, contains('π'));
        expect(q.body, contains('σ'));
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  test('database keys and join clauses survive the mobile export', () {
    final six = bank.byId['official-2026-national-database-06']!;
    expect(six.body, contains('<u>사번</u>'));
    expect(six.body, contains('<u>부서코드</u>'));
    final eight = bank.byId['official-2026-national-database-08']!;
    expect(eight.options.first, isNot(contains('<u>전화번호</u>')));
    expect(eight.options[1], contains('<u>전화번호</u>'));
    final join = bank.byId['official-2026-national-database-13']!;
    expect('LEFT JOIN'.allMatches(join.body), hasLength(2));
  });
  test(
    '2023 LEFT JOIN accepts exactly choices one and two after restore',
    () async {
      final q = bank.byId['official-2023-national-computer-17']!;
      expect(q.key, [0, 1]);
      for (var i = 0; i < 4; i++) {
        final c = await StudyController.load(MemoryStorage(), bank);
        await c.start([q]);
        await c.answer(q, i, 'sure');
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(c.export());
        expect(restored.attempts.single['correct'], i < 2);
      }
    },
  );
  test('2025 beam diagram accepts only the second choice', () async {
    final q = bank.byId['official-2025-national-structure-20']!;
    expect(q.key, [1]);
    for (var i = 0; i < 4; i++) {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.start([q]);
      await c.answer(q, i, 'sure');
      expect(c.attempts.single['correct'], i == 1);
    }
  });
  for (final (id, count) in [
    ('local-food-08', 1),
    ('local-libraryreference-02', 4),
    ('national-construction-04', 4),
    ('national-database-14', 1),
    ('national-algorithms-16', 5),
    for (var n = 1; n <= 20; n++)
      ('regional9-korean-${n.toString().padLeft(2, '0')}', 1),
    for (var n = 1; n <= 20; n++)
      ('regional9-english-${n.toString().padLeft(2, '0')}', 1),
    for (var n = 1; n <= 20; n++)
      ('regional9-history-${n.toString().padLeft(2, '0')}', 1),
    ('local-chemicalengineering-05', 1),
    ('local-chemicalengineering-14', 1),
    ('local-chemistry-07', 1),
    ('local-communications-18', 2),
    ('local-communications-19', 1),
    ('local-cadastralsurvey-18', 1),
    ('local-cadastralsurvey-20', 1),
    ('local-electronics-06', 1),
    ('local-electronics-10', 1),
    ('local-electronics-13', 1),
    ('local-electronics-15', 1),
    ('local-electronics-16', 1),
    ('local-electronics-18', 1),
    ('local-electronics-19', 1),
    ('local-electronics-20', 1),
    ('local-electrical-02', 1),
    ('local-electrical-03', 1),
    ('local-electrical-05', 1),
    ('local-electrical-06', 1),
    ('local-electrical-07', 1),
    ('local-electrical-08', 1),
    ('local-electrical-10', 1),
    ('local-electrical-11', 1),
    ('local-electrical-12', 1),
    ('local-electrical-13', 1),
    ('local-electrical-14', 1),
    ('local-electrical-16', 1),
    ('local-electrical-17', 1),
    ('local-electrical-18', 1),
    ('local-electrical-19', 1),
    ('local-electrical-20', 1),
    ('local-machines-10', 1),
    ('local-design-09', 1),
    ('local-design-12', 1),
    ('local-industrialchemistry-17', 4),
    ('local-industrialchemistry-11', 1),
    ('local-industrialchemistry-19', 1),
    ('local-industrialchemistry-20', 5),
    ('local-structure-03', 1),
    ('local-structure-05', 1),
    ('local-structure-11', 1),
    ('local-structure-12', 1),
    ('local-structure-16', 1),
    ('local-structure-19', 1),
    ('national-network-08', 1),
    ('national-network-09', 1),
    ('national-network-11', 1),
    ('national-industrialchemistry-10', 5),
    ('national-industrialchemistry-12', 4),
    ('national-industrialchemistry-13', 4),
    ('national-industrialchemistry-14', 1),
    ('national-industrialchemistry-18', 1),
    ('national-structure-08', 1),
    ('national-structure-11', 1),
    ('national-structure-15', 1),
    ('national-structure-17', 1),
    ('national-structure-20', 5),
    ('national-chemistry-06', 1),
    ('national-chemistry-10', 7),
    ('national-chemistry-11', 3),
    ('national-chemistry-13', 3),
    ('national-chemistry-14', 2),
    ('national-chemistry-17', 1),
    ('national-chemistry-18', 1),
    ('national-statisticsintro-02', 4),
    ('national-electrical-03', 1),
    ('national-electrical-04', 1),
    ('national-electrical-06', 1),
    ('national-electrical-07', 1),
    ('national-electrical-08', 1),
    ('national-electrical-09', 1),
    ('national-electrical-10', 1),
    ('national-electrical-13', 1),
    ('national-electrical-14', 1),
    ('national-electrical-15', 1),
    ('national-electrical-17', 1),
    ('national-electrical-18', 1),
    ('national-electrical-19', 1),
    ('national-electrical-20', 1),
    ('national-electronics-01', 1),
    ('national-electronics-02', 1),
    ('national-electronics-04', 1),
    ('national-electronics-06', 1),
    ('national-electronics-07', 5),
    ('national-electronics-08', 1),
    ('national-electronics-09', 1),
    ('national-electronics-11', 1),
    ('national-electronics-12', 1),
    ('national-electronics-13', 1),
    ('national-electronics-15', 1),
    ('national-electronics-16', 1),
    ('national-electronics-18', 1),
    ('national-machines-06', 1),
    ('national-machines-07', 1),
    ('national-machines-08', 1),
    ('national-machines-10', 1),
    ('national-machines-19', 1),
    ('national-wireless-04', 1),
    ('national-wireless-08', 1),
    ('national-chemicalengineering-14', 1),
    ('national-design-11', 1),
    ('national-design-16', 1),
  ]) {
    testWidgets('2025 $id images at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2025-$id']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(count));
      for (final element in find.byType(Image).evaluate()) {
        final bounds = tester.getRect(find.byElementPredicate((e) => e == element));
        expect(bounds.width, lessThanOrEqualTo(360));
        expect(bounds.height, greaterThan(0));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (id, count) in [
    for (final (year, subject) in [
      (2020, 'korean'),
      (2020, 'english'),
      (2020, 'history'),
      (2021, 'korean'),
      (2021, 'english'),
      (2021, 'history'),
      (2022, 'korean'),
      (2022, 'english'),
      (2022, 'history'),
      (2023, 'korean'),
      (2023, 'english'),
      (2023, 'history'),
      (2024, 'korean'),
      (2024, 'english'),
      (2024, 'history'),
    ])
      for (var n = 1; n <= 20; n++)
        ('$year-regional9-$subject-${n.toString().padLeft(2, '0')}', 1),
  ]) {
    testWidgets('$id images at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-$id']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(count));
      for (final element in find.byType(Image).evaluate()) {
        final bounds = tester.getRect(find.byElementPredicate((e) => e == element));
        expect(bounds.width, lessThanOrEqualTo(360));
        expect(bounds.height, greaterThan(0));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['07', '14', '18']) {
    testWidgets('2024 construction $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-construction-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '18' ? 0 : 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in [
    '06',
    '07',
    '08',
    '09',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '17',
    '20',
  ]) {
    testWidgets('2024 database $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-database-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(Image),
        findsNWidgets(
          number == '07'
              ? 4
              : ['08', '11', '15'].contains(number)
              ? 1
              : 0,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '04', '07', '12', '17', '19', '20']) {
    testWidgets('2024 local construction $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-construction-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'07': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '03', '06', '11', '13', '15', '16', '17', '18', '19']) {
    testWidgets('2024 local structure $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-structure-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'06': 1, '11': 1, '13': 1, '18': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '03', '05', '08', '11', '13', '17', '19', '20']) {
    testWidgets('2024 local industrialchemistry $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-industrialchemistry-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'08': 5, '13': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '04', '07', '11', '13', '15', '17', '18', '20']) {
    testWidgets('2024 local publichealth $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-publichealth-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['05', '08', '09', '13', '14', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local design $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-design-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'20': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '05', '06', '11', '14', '17', '19', '20']) {
    testWidgets('2024 local machine $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-machine-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '04', '08', '13', '14', '15', '17', '20']) {
    testWidgets('2024 local health $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-health-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['03', '06', '07', '09', '11', '12', '16', '18', '20']) {
    testWidgets('2024 local food $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-food-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '04', '06', '08', '11', '12', '17', '20']) {
    testWidgets('2024 local safety $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-safety-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '03', '06', '11', '15', '16', '17', '20']) {
    testWidgets('2024 local management $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-management-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '06', '07', '08', '09', '10', '15', '16', '17']) {
    testWidgets('2024 local libraryorganization $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-libraryorganization-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '07', '08', '10', '12', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local disaster $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-disaster-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['03', '04', '11', '14', '18', '19']) {
    testWidgets('2024 local crop $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-crop-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '04', '09', '10', '13', '19', '20']) {
    testWidgets('2024 local machines $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-machines-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'13': 1, '19': 1, '20': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '13', '14', '15', '16', '17', '18', '20']) {
    testWidgets('2024 local electrical $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-electrical-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'02': 1, '05': 1, '06': 1, '07': 1, '08': 1, '11': 1, '14': 1, '15': 1, '16': 1, '17': 1, '18': 1, '20': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '03', '04', '05', '06', '07', '08', '09', '11', '12', '13', '14', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local electronics $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-electronics-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'03': 1, '04': 1, '06': 1, '07': 1, '08': 1, '09': 1, '11': 1, '12': 5, '13': 4, '14': 1, '16': 1, '17': 1, '18': 4, '19': 1, '20': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['03', '07', '08', '09', '12', '13', '16', '18', '20']) {
    testWidgets('2024 local libraryreference $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-libraryreference-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '04', '05', '09', '13', '14', '15', '17', '18', '20']) {
    testWidgets('2024 local forest $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-forest-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'09': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '05', '08', '11', '13', '14', '15', '16', '17', '18', '20']) {
    testWidgets('2024 local localtax $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-localtax-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '04', '06', '08', '10', '14', '15', '16', '17', '18', '19']) {
    testWidgets('2024 local cadastralcomputing $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-cadastralcomputing-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '05', '06', '07', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local cadastralsurvey $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-cadastralsurvey-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'17': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local communications $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-communications-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local chemistry $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-chemistry-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'18': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local chemicalengineering $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-chemicalengineering-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local engineering $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-engineering-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 local accounting $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-local-accounting-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2023 local construction $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2023-local-construction-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'05': 1, '14': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2023 local structure $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2023-local-structure-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'05': 1, '06': 5, '07': 1, '10': 1}[number] ?? 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['06', '07', '19']) {
    testWidgets('2024 machine $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-machine-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '07' ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '05', '06', '08', '09', '10', '13', '14', '16', '17', '18', '19', '20']) {
    testWidgets('2024 chemicalengineering $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-chemicalengineering-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['09', '10', '13', '20'].contains(number) ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '11', '14', '15', '18']) {
    testWidgets('2024 landscape $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-landscape-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '11' ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['02', '05', '07', '11', '12', '19']) {
    testWidgets('2024 systemsecurity $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-systemsecurity-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '05' ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '06', '08', '10', '11', '13', '14', '16', '20']) {
    testWidgets('2024 electronics $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-electronics-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '20' ? 5 : ['01', '06'].contains(number) ? 0 : 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20']) {
    testWidgets('2024 electrical $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-electrical-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['04', '06', '09', '11', '12', '17'].contains(number) ? 0 : 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['06', '07', '12', '13', '17']) {
    testWidgets('2024 machines $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-machines-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['12', '13'].contains(number) ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['03', '05', '06', '09', '10', '11', '12', '14', '20']) {
    testWidgets('2024 algorithms $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-algorithms-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(number == '12' ? 4 : ['05', '11'].contains(number) ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['01', '06', '08', '10', '11', '18']) {
    testWidgets('2024 wireless $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-wireless-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['10', '18'].contains(number) ? 1 : 0));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['08', '11', '13', '14', '18', '20']) {
    testWidgets('2024 industrialchemistry $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-industrialchemistry-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets({'08': 0, '14': 5, '18': 0}[number] ?? 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['06', '07', '08', '11', '16', '17']) {
    testWidgets('2024 design $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-design-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['08', '16'].contains(number) ? 0 : 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final number in ['04', '06', '12', '16', '17']) {
    testWidgets('2024 structure $number at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2024-national-structure-$number']!;
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(['12', '16'].contains(number) ? 0 : 1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('2024 economics fractions and payoff matrix', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['16', '18']) {
      final q = bank.byId['official-2024-national-economicsintro-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 disaster plans at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['07', '12', '17', '20']) {
      final q = bank.byId['official-2024-national-disaster-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 forest units and exponents', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['07', '13', '14', '18']) {
      final q = bank.byId['official-2024-national-management-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 safety at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['04', '18']) {
      final q = bank.byId['official-2024-national-safety-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 food crops at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['04', '05', '20']) {
      final q = bank.byId['official-2024-national-food-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 tax valuation and exchange rates', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['07', '20']) {
      final q = bank.byId['official-2024-national-tax-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 network paper at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['04', '14', '19', '20']) {
      final q = bank.byId['official-2024-national-network-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 accounting principles at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '13', '16', '19', '20']) {
      final q = bank.byId['official-2024-national-accountingprinciples-$number']!;
      expect('한국채택국제회계기준'.allMatches(q.body), hasLength(1));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 accounting cost tables at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['13', '14', '15', '18', '20']) {
      final q = bank.byId['official-2024-national-accounting-$number']!;
      expect('한국채택국제회계기준'.allMatches(q.body), hasLength(1));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 criminology terms at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '06', '12', '17', '19', '20']) {
      final q = bank.byId['official-2024-national-criminology-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 procedure general cases at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '13', '14', '17', '19', '20']) {
      final q = bank.byId['official-2024-national-procedureintro-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 procedure charges at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '08', '12', '13', '16', '20']) {
      final q = bank.byId['official-2024-national-procedure-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 criminal general cases at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '13', '14', '17', '19', '20']) {
      final q = bank.byId['official-2024-national-criminalgeneral-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 criminal cases at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['03', '10', '13', '18', '20']) {
      final q = bank.byId['official-2024-national-criminal-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 statistics tables and formulae at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (var i = 1; i <= 20; i++) {
      final number = i.toString().padLeft(2, '0');
      final q = bank.byId['official-2024-national-statisticsintro-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 counseling choice boundaries at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['06', '08', '16', '20']) {
      final q = bank.byId['official-2024-national-counseling-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 landscapeplan titles and units at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['06', '11', '14', '18', '20']) {
      final q = bank.byId['official-2024-national-landscapeplan-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 election long options at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['09', '18', '20']) {
      final q = bank.byId['official-2024-national-election-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 customs conditions at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['04', '10', '18']) {
      final q = bank.byId['official-2024-national-customs-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 corrections at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['06', '11', '17']) {
      final q = bank.byId['official-2024-national-corrections-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 international law at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['03', '08', '20']) {
      final q = bank.byId['official-2024-national-international-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2024 labor law at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in ['01', '09', '15']) {
      final q = bank.byId['official-2024-national-laborintro-$number']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2025 forest formulae and matrix at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final id in [
      'national-management-13',
      'national-management-20',
      'local-management-02',
      'local-management-11',
      'local-management-20',
      'national-forest-19',
    ]) {
      final q = bank.byId['official-2025-$id']!;
      if (id == 'local-management-02') {
        expect(q.body, contains('임업소득 / 임업조수익'));
      }
      expect(q.body, isNot(contains('프로세스')));
      expect(q.body, isNot(contains('LEFT')));
      expect(q.body, isNot(contains('prime')));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('2025 local bearing fraction at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.byId['official-2025-local-machine-15']!;
    expect(q.body, contains('1/10,000'));
    expect(q.body, isNot(contains('프로세스')));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: PaperHtml(q.body)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1/10,000', findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'national code, original table and nested blanks at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final id in [
        'economicsintro-07',
        'economicsintro-13',
        'economicsintro-15',
        'economicsintro-18',
        'economicsintro-19',
        'criminalgeneral-18',
        'procedureintro-18',
        'procedure-09',
        'procedure-13',
        'criminal-12',
        'criminal-17',
        'management-04',
        'management-19',
        'counseling-17',
        'counseling-20',
        for (var i = 1; i <= 20; i++) 'statisticsintro-${i.toString().padLeft(2, '0')}',
        'laborintro-13',
        'laborintro-17',
        for (final n in ['06', '08', '11', '13', '15', '16', '17', '19'])
          'database-$n',
        for (final n in ['05', '09', '12', '13', '15', '16', '19'])
          'algorithms-$n',
        'wireless-07',
        'wireless-11',
        'wireless-13',
        'wireless-14',
        'systemsecurity-18',
        'systemsecurity-20',
        'landscapeplan-18',
        'landscapeplan-19',
        'landscape-05',
        'landscape-18',
        'network-04',
        'network-17',
        'international-03',
        'international-20',
        'corrections-03',
        'corrections-16',
        'customs-11',
        'customs-13',
        'customs-17',
        'accountingprinciples-09',
        'accountingprinciples-13',
        'accounting-06',
        'accounting-09',
        'accounting-20',
        'engineering-05',
        'engineering-08',
        'engineering-14',
        'chemistry-06',
        'chemistry-09',
        'chemistry-10',
        'chemistry-12',
        'electronics-06',
        'computer-10',
        'election-07',
        'election-11',
        'election-12',
        'election-15',
        'election-18',
        'computer-13',
        'computer-16',
        'computer-18',
        'computer-20',
        'security-17',
      ]) {
        final q = bank.byId['official-2026-national-$id']!;
        expect(q.body, contains('paper-choices'));
        if (id.startsWith('counseling-') || ['computer-13', 'chemistry-06', 'chemistry-10'].contains(id)) {
          expect(q.body, contains('<table'));
        }
        if (id == 'economicsintro-07' || id == 'economicsintro-13') {
          expect(q.body, contains('<table'));
          expect(q.body, contains('(다)'));
        }
        if (id == 'accounting-09' || id == 'accountingprinciples-09') {
          expect('<table'.allMatches(q.body), hasLength(2));
          expect(q.body, contains('매출채권'));
          expect(q.body, contains('소모품비'));
        }
        if (id == 'chemistry-12') expect(q.body, contains('Sn⁴⁺'));
        if (id == 'computer-18') {
          expect(
            q.body,
            contains('&nbsp;&nbsp;&nbsp;&nbsp;while low &lt; high'),
          );
        }
        if (id == 'security-17') expect(q.body, contains('(가)는 기밀성'));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: PaperHtml(q.body)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('2026 original diagram and PDF zoom at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Discard pending asset-manifest futures from the previous widget test's fake clock.
    rootBundle.clear();
    for (final id in [
      'national-machine-02',
      'national-design-05',
      'local-design-15',
      'local-machine-05',
      'local-food-15',
      'local-libraryreference-20',
      'local-libraryorganization-15',
      'local-crop-16',
      'national-crop-09',
      'national-crop-12',
      'local-forest-20',
      'national-industrialchemistry-18',
      'national-chemicalengineering-18',
      'local-industrialchemistry-17',
      'local-chemicalengineering-19',
      'national-economicsintro-08',
      'national-economicsintro-17',
      'national-chemistry-19',
      'local-health-07',
      'local-health-19',
      'local-publichealth-12',
      'local-publichealth-20',
      'local-communitynursing-07',
      'local-communitynursing-20',
      'local-cadastralcomputing-07',
      'local-cadastralcomputing-18',
      'local-cadastralsurvey-12',
      'local-cadastralsurvey-15',
      'local-communications-02',
      'local-communications-18',
      'local-management-06',
      'local-management-19',
      'local-nursing-12',
      'local-nursing-17',
      'local-accounting-13',
      'local-accounting-20',
      'local-engineering-19',
      'local-engineering-20',
      'local-chemistry-13',
      'local-chemistry-19',
      'national-electronics-16',
      'national-electronics-09',
      'local-electronics-20',
      'local-safety-17',
      'local-disaster-14',
      'national-machines-06',
      'national-electrical-09',
      'national-electrical-11',
      'local-electrical-16',
      'local-machines-20',
      'national-structure-09',
      'national-construction-20',
      'local-structure-15',
      'local-construction-11',
      '2023-national-computer-17',
      '2024-local-computer-09',
      '2024-national-computer-16',
      '2025-local-computer-20',
      '2025-national-computer-10',
      'national-security-14',
      'local-computer-12',
      'local-computer-18',
      'local-security-03',
      'local-security-18',
    ]) {
      final q = bank
          .byId[id.startsWith('20') ? 'official-$id' : 'official-2026-$id']!;
      expect(q.data['answerLabelsOnly'], isTrue);
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.authored['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(Image),
        findsNWidgets(
          id == 'national-electronics-16'
              ? 6
              : id.endsWith('computer-09')
              ? 5
              : id.endsWith('computer-20') || id == 'national-machines-06'
              ? 4
              : 1,
        ),
      );
      expect(
        q.body.contains('paper-choices'),
        id.startsWith('national') || id.startsWith('2025'),
      );
      if (id == 'local-computer-12') {
        final bounds = tester.getRect(find.byType(Image));
        expect(bounds.height, greaterThan(0));
        await tester.tapAt(bounds.topCenter + const Offset(0, 25));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
  });
}
