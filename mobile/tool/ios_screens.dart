// Simulator-only entry point. Drive the production widgets and a fresh local
// guest database. Never include this target in a distribution build.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart' as app;
import 'package:gongbu_mobile/study.dart';

final output = Directory.systemTemp;
final issues = File('${output.path}/issues.txt');
void issue(Object error) {
  issues.writeAsStringSync('$error\n', mode: FileMode.append, flush: true);
}

Element? lookup<T extends Widget>() {
  Element? found;
  void visit(Element element) {
    if (found != null ||
        element.widget is Offstage && (element.widget as Offstage).offstage) {
      return;
    }
    if (element.widget is T) {
      found = element;
    } else {
      element.visitChildren(visit);
    }
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

Future<void> pause(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<Element> waitFor<T extends Widget>() async {
  for (var i = 0; i < 450; i++) {
    final element = lookup<T>();
    if (element != null) return element;
    await pause(200);
  }
  throw StateError('Missing screen: $T');
}

Future<void> capture(String name) async {
  await pause(1400);
  await WidgetsBinding.instance.endOfFrame;
  final marker = File('${output.path}/$name.ready');
  marker.writeAsStringSync(name);
  for (var i = 0; i < 300; i++) {
    await pause(150);
    if (!marker.existsSync()) return;
  }
  throw StateError('No screenshot acknowledgement: $name');
}

Future<void> tab(int index, String name) async {
  final nav = lookup<NavigationBar>()?.widget as NavigationBar?;
  final rail = lookup<NavigationRail>()?.widget as NavigationRail?;
  (nav?.onDestinationSelected ?? rail!.onDestinationSelected)!(index);
  await pause(600);
  final selected =
      (lookup<NavigationBar>()?.widget as NavigationBar?)?.selectedIndex ??
      (lookup<NavigationRail>()!.widget as NavigationRail).selectedIndex;
  if (selected != index) throw StateError('Tab $index not selected');
  await capture(name);
}

Future<void> main() async {
  if (!kDebugMode || !Platform.isIOS) throw StateError('iOS debug only');
  FlutterError.onError = (details) {
    issue(details);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    issue('$error\n$stack');
    return true;
  };
  try {
    app.main();
    final gate = (await waitFor<app.LoginGate>()).widget as app.LoginGate;
    final c = gate.controller;
    await capture('00-login');
    await c.continueAsGuest();
    await waitFor<app.ExamPicker>();
    await capture('01-exams');
    await c.configureExam('civil-9', ['national', 'local']);
    await waitFor<app.Home>();
    final papers =
        c.myPapers
            .where((p) => p.first.canPractice && !p.partiallyReviewed)
            .toList()
          ..sort((a, b) => b.year.compareTo(a.year));
    final seen = <String>{};
    final choices = papers.where((p) => seen.add(p.subject)).take(12).toList();
    for (final paper in choices.reversed) {
      await c.savePaper(paper, true);
    }
    for (final p in choices.take(6)) {
      await c.openPaper(p);
      final q = p.first;
      final correct = choices.indexOf(p).isEven;
      final picked = List.generate(
        q.options.length,
        (i) => i,
      ).firstWhere((i) => q.key.contains(i) == correct);
      await c.answer(q, picked, correct ? 'sure' : 'unsure', elapsedMs: 32000);
      if (!correct) await c.star(q.id);
    }
    await c.pinPaper(choices.first, true);
    await tab(0, '02-home');
    await tab(1, '03-catalog');
    await tab(2, '04-shelf');
    await tab(3, '05-review');
    await tab(4, '06-profile');
    await tab(0, '07-dashboard');
    final nav = Navigator.of(lookup<app.Home>()!);
    unawaited(
      nav.push(
        MaterialPageRoute<void>(builder: (_) => app.MockLobby(controller: c)),
      ),
    );
    await waitFor<app.MockLobby>();
    await capture('08-mock');
    nav.pop();
    await pause(750);
    final p = c.bank.papers.firstWhere(
      (p) =>
          p.source == 'national' && p.year == 2021 && p.subject == 'mechanics',
    );
    await c.openPaper(p, restart: true);
    final q = p.questions[6];
    await c.start([
      q,
      ...p.questions.where((item) => item != q),
    ], label: p.title);
    unawaited(
      nav.push(
        MaterialPageRoute<void>(builder: (_) => app.Reader(controller: c)),
      ),
    );
    await waitFor<app.Reader>();
    await capture('09-question');
    await c.answer(q, q.key.first, 'sure', elapsedMs: 42000);
    await capture('10-answer');
    nav.pop();
    await pause(700);
    await c.openPaper(choices.first, restart: true);
    unawaited(
      nav.push(
        MaterialPageRoute<void>(builder: (_) => app.Reader(controller: c)),
      ),
    );
    await capture('11-paper');
  } catch (e, st) {
    issue('$e\n$st');
  } finally {
    File('${output.path}/done').writeAsStringSync('done');
  }
}
