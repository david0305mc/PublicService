import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;

import 'hann_papers.dart';
import 'study.dart';

/// The original contains the answer immediately after each item.
class DrivingDocument extends ExamDocument {
  const DrivingDocument();
  @override
  String get sha =>
      '1bfb6ce0c96539645833a2a426c23e10508da28eef8c071d62524b7c5c13ec0e';
  @override
  int get size => 5093003;
  @override
  String get name => '2026. 11. 30. 시행 운전면허 한국어';
  @override
  String get source =>
      'https://www.safedriving.or.kr/subExamBoard/selectSubExamBoardKor.do?bbscttSn=1955&menuCd=MN-PO-1151';
  @override
  String get download =>
      'https://www.koroad.or.kr/file/FileDown.do?atchFileId=FID00143753&fileSn=0';
}

const drivingDocument = DrivingDocument();

class DrivingItem {
  const DrivingItem({
    required this.number,
    required this.kind,
    required this.prompt,
    required this.choices,
    required this.key,
    required this.explanation,
    this.notes = const [],
    this.context = const [],
    this.scene,
    this.region,
  });
  final int number;
  final String kind, prompt, explanation;
  final String? scene;
  final List<String> choices, context, notes;
  final List<int> key;
  final List<int>? region;
  String get group => kind == '문장형'
      ? '$kind · ${key.length}개 선택'
      : kind == '동영상형'
      ? '영상 상황 설명'
      : kind;

  bool correct(List selected) =>
      selected.length == key.length && key.every(selected.contains);
}

class DrivingPool {
  DrivingPool._(this.items);
  final Map<int, DrivingItem> items;
  static Future<DrivingPool> load(
    QuestionBank bank, {
    AssetBundle? bundle,
  }) async {
    final assets = bundle ?? rootBundle;
    final base = bank.questions
        .where((q) => q.data['profileId'] == 'driving-ko')
        .toList();
    final extra = jsonDecode(
      await assets.loadString('content/driving-extra.json'),
    ) as List;
    final regions = jsonDecode(
      await assets.loadString('content/driving-regions.json'),
    ) as Map;
    final items = <int, DrivingItem>{};
    await bank.ensureLoaded(base);
    for (final q in base) {
      final n = q.data['number'] as int;
      items[n] = DrivingItem(
        number: n,
        kind: '문장형',
        prompt: q.prompt,
        choices: [
          for (final value in q.options) html.parseFragment(value).text ?? '',
        ],
        key: [q.key.single + 1],
        explanation: q.explanation,
        notes: q.choiceNotes.cast<String>(),
      );
    }
    for (final q in extra) {
      // Conflicting commentary or key, and unclear selection instructions,
      // remain accessible only through the existing guided comparisons.
      if (q['sourceNote'] != null || q['reviewUrl'] != null) continue;
      final n = q['number'] as int;
      final region = (regions['$n'] as List?)?.cast<int>();
      if (n >= 681 &&
          n <= 965 &&
          (region == null || region.first != q['page'])) {
        throw const FormatException('문제은행 그림 위치를 확인해 주세요.');
      }
      items[n] = DrivingItem(
        number: n,
        kind: q['kind'],
        prompt: q['prompt'],
        choices: (q['options'] as List).cast<String>(),
        key: (q['answers'] as List).cast<int>(),
        explanation: q['explanation'],
        context: (q['context'] as List).cast<String>(),
        scene: q['scene'],
        region: region,
      );
    }
    if (items.length != 1122) throw const FormatException('문제은행 판본을 확인해 주세요.');
    return DrivingPool._(items);
  }

  /// These are practice quotas, not an official weighting table.
  List<int> draw({required bool pictures, required Random random}) {
    final out = <int>[];
    void take(String kind, int count, {int? keys}) {
      final options =
          items.values
              .where(
                (q) => q.kind == kind && (keys == null || q.key.length == keys),
              )
              .toList()
            ..shuffle(random);
      if (options.length < count) throw StateError('문제은행 문항이 부족합니다.');
      out.addAll(options.take(count).map((q) => q.number));
    }

    take('문장형', pictures ? 17 : 34, keys: 1);
    take('문장형', pictures ? 4 : 6, keys: 2);
    if (pictures) {
      take('사진형', 7);
      take('일러스트형', 6);
      take('안전표지형', 5);
      take('동영상형', 1);
    }
    return out..shuffle(random);
  }
}

extension DrivingStudy on StudyController {
  List<Map> get drivingRuns =>
      ((state['mobileDrivingRuns'] as Map?)?.values.cast<Map>().toList() ??
            <Map>[])
        ..sort((a, b) => (b['updatedAt'] as int).compareTo(a['updatedAt']));
  Map? drivingRun(String id) => state['mobileDrivingRuns']?[id] as Map?;

  Future<String> startDriving(
    DrivingPool pool, {
    required bool pictures,
    DateTime? now,
  }) async {
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final id = 'drive-$stamp-${Random.secure().nextInt(1 << 32)}';
    final numbers = pool.draw(pictures: pictures, random: Random());
    await change((s) {
      final all = s['mobileDrivingRuns'] ??= <String, dynamic>{};
      if (all.length >= 5000 ||
          all.values.any((r) => r['finishedAt'] == null)) {
        throw StateError('기존 연습을 먼저 마쳐 주세요.');
      }
      all[id] = <String, dynamic>{
        'id': id,
        'edition': '2026-11-30',
        'pictures': pictures,
        'numbers': numbers,
        'answers': <String, dynamic>{},
        'flags': <int>[],
        'index': 0,
        'remainingMs': 2400000,
        'runningSince': stamp,
        'startedAt': stamp,
        'updatedAt': stamp,
      };
    });
    return id;
  }

  /// Serialize timer and answer updates through the same SQLite transaction.
  /// A late tap submits the saved answers without accepting that tap.
  Future<void> drive(
    String id,
    DrivingPool pool,
    DriveAction action, {
    int? value,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();
    final stamp = time.millisecondsSinceEpoch;
    return change((s) {
      final r = s['mobileDrivingRuns']?[id] as Map?;
      if (r == null || r['finishedAt'] != null) return;
      final remaining = mockRemaining(r, time);
      final paused = r['runningSince'] == null;
      r['updatedAt'] = stamp;
      final numbers = (r['numbers'] as List).cast<int>();
      final answers = r['answers'] as Map;
      final n = numbers[r['index']];
      final item = pool.items[n]!;
      if (remaining == 0 || action == DriveAction.submit) {
        r['remainingMs'] = remaining;
        r['runningSince'] = null;
        r['finishedAt'] = stamp;
        r['right'] = numbers
            .where((n) => pool.items[n]!.correct(answers['$n'] ?? const []))
            .length;
        return;
      }
      if (action == DriveAction.pause) {
        r['remainingMs'] = remaining;
        r['runningSince'] = null;
        return;
      }
      if (action == DriveAction.resume && paused) {
        r['runningSince'] = stamp;
        return;
      }
      if (paused) return;
      switch (action) {
        case DriveAction.answer:
          if (value == null || value < 1 || value > item.choices.length) {
            throw const FormatException('잘못된 답안입니다.');
          }
          final selection = List<int>.from(answers['$n'] ?? const []);
          if (!selection.remove(value)) {
            if (item.key.length == 1) selection.clear();
            if (selection.length == item.key.length) return;
            selection.add(value);
          }
          if (selection.isEmpty) {
            answers.remove('$n');
          } else {
            answers['$n'] = selection..sort();
          }
        case DriveAction.move:
          if (value == null || value < 0 || value >= 40) {
            throw const FormatException('문항 번호를 확인해 주세요.');
          }
          r['index'] = value;
        case DriveAction.flag:
          final flags = r['flags'] as List;
          if (!flags.remove(n)) flags.add(n);
        default:
          break;
      }
    });
  }
}

enum DriveAction { answer, move, flag, pause, resume, submit }
