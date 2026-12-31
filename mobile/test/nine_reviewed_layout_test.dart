import 'dart:convert';
import 'dart:io';

import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'unsplit_bank.dart';

// Papers rebuilt from a reviewed layout ledger, drawn whole at phone width:
// stem, choices and solution, with every figure and formula in place.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  final reviews = [
    for (final file in Directory(
      'content/reviews',
    ).listSync().whereType<File>())
      if (RegExp(r'nine-(national|local)-\d{4}-\w+\.json$').hasMatch(file.path))
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
  ].where((r) => r['layout'] != null).toList();

  test('reviewed layout ledgers exist', () => expect(reviews, isNotEmpty));

  for (final r in reviews) {
    final name = '${r['year']}-${r['examType']}-${r['subjectId']}';
    final pending = [for (final p in r['pending'] ?? []) p['number']];
    final numbers = [
      for (var n = 1; n <= 20; n++)
        if (!pending.contains(n)) n,
    ];
    testWidgets('$name at phone width', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final counts = <int, int>{};
      // Print crops stand in for drawn figures and for bare HWP fragments.
      final layout = r['layout'];
      final fragments = layout['fragments'] ?? [];
      for (final number in [
        for (final figure in layout['figures'] as List)
          if (!fragments.contains(figure[2])) figure[2] as int,
        for (final region in layout['drawings']?['regions'] ?? [])
          region['number'] as int,
      ]) {
        counts.update(number, (v) => v + 1, ifAbsent: () => 1);
      }
      for (final n in numbers) {
        final id = 'official-$name-${n.toString().padLeft(2, '0')}';
        final q = bank.byId[id]!;
        expect(q.options, hasLength(4), reason: id);
        await tester.pumpWidget(const MaterialApp(home: Scaffold()));
        for (final media in q.authored['media']) {
          await tester.runAsync(
            () => precacheImage(
              AssetImage('assets/bank/${media['path']}'),
              tester.element(find.byType(Scaffold)),
            ),
          );
        }
        // The body already holds the choices; count its figures once.
        final answers = [...q.options, q.solutionHtml].join('<hr>');
        for (final (html, figures) in [
          (q.body, findsNWidgets(counts[n] ?? 0)),
          (answers, anything),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: PaperHtml(html)),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(Image), figures, reason: id);
          // A formula that cannot be drawn falls back to its spoken label.
          expect(
            find
                .byType(Math)
                .evaluate()
                .where((e) => (e.widget as Math).parseError != null),
            isEmpty,
            reason: id,
          );
          expect(tester.takeException(), isNull, reason: id);
        }
      }
    });
  }
}
