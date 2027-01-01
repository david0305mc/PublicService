import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Only locations, answer keys and our existing explanations ship with the app.
/// The learner chooses which original papers to keep on this device.
class HannPaper {
  static const eras = <String, String>{
    'A': '선사·고대',
    'B': '고려',
    'C': '조선',
    'D': '근대',
    'E': '일제 강점기',
    'F': '현대',
    'X': '여러 시대',
  };
  HannPaper(this.meta);
  final Map<String, dynamic> meta;
  int get round => meta['round'] as int;
  String get level => meta['level'] as String;
  bool get basic => level == '기본';
  String get profile => basic ? 'hann-basic' : 'hann-advanced';
  String get subject => basic ? 'hann-basic-history' : 'hann-history';
  String get examId => '$profile-$round';
  String get name => '제$round회 $level';
  String get sha => meta['sha256'] as String;
  int get size => meta['bytes'] as int;
  String get source => meta['paperUrl'] as String;
  static Future<List<HannPaper>> catalog({AssetBundle? bundle}) async {
    final raw = await (bundle ?? rootBundle).loadString(
      'content/hann-papers.json',
    );
    return (jsonDecode(raw) as List)
        .cast<Map<String, dynamic>>()
        .map(HannPaper.new)
        .toList();
  }

  List<List<int>> regions(int number) => [
    if (meta['shared']['$number'] case final List shared) shared.cast<int>(),
    (meta['boxes'][number - 1] as List).cast<int>(),
  ];

  Future<List<Map<String, dynamic>>> records({AssetBundle? bundle}) async {
    final raw = await (bundle ?? rootBundle).loadString(
      'content/${meta['commentary']}',
    );
    final items = (jsonDecode(raw)['items'] as List)
        .cast<Map<String, dynamic>>();
    final count = basic ? 4 : 5;
    final date = meta['examDate'] as String;
    if (items.length != 50) throw const FormatException('해설 수가 다릅니다.');
    return List.generate(50, (i) {
      final item = items[i];
      final n = i + 1;
      final key = meta['answers'][i];
      final auto = key == '*';
      final summary = (item['summary'] as String).replaceFirst(
        RegExp(r'^문제지 \d+쪽 · [123]점\n'),
        '',
      );
      if (item['number'] != n ||
          (item['notes'] as List).length != count ||
          item['answer'] != null && item['answer'].toString() != key) {
        throw FormatException('$name $n번 해설을 확인해 주세요.');
      }
      return <String, dynamic>{
        'id': 'hann-$round-${basic ? "basic" : "advanced"}-$n',
        'kind': 'official', 'examId': examId, 'programId': 'hann',
        'profileId': profile, 'subjectId': subject, 'examType': 'hann',
        'examName': '제$round회 한국사능력검정시험 $level',
        'year': int.parse(date.substring(0, 4)), 'examDate': date,
        'source': '국사편찬위원회', 'sourceUrl': source,
        'answerSourceUrl': meta['notice'] ?? source,
        'answerPublished': meta['answerPublished'],
        'booklet': meta['booklet'],
        'number': n,
        'points': int.parse(meta['points'][i]),
        'gradingRevision': 1, 'contentRevision': 1,
        'answer': auto ? 0 : int.parse(key) - 1,
        if (auto) ...{
          'autoCredit': true,
          'acceptedAnswers': List.generate(count, (i) => i),
        },
        // Keep the solution's topic out of the reader before grading.
        'unit': eras[meta['eras'][i]]!,
        'topic': item['topic'],
        'prompt': '$name $n번',
        'preview': '$name $n번 · 문제지 ${meta['boxes'][i][0]}쪽',
        'text':
            '${item['topic']}\n$summary\n${(item['notes'] as List).join("\n")}',
        'answerLabelsOnly': true,
        'structured': true,
        'optionsHtml': List.generate(count, (j) => '${j + 1}'),
        'bodyHtml': '', 'hannPaper': this,
        'explanation': summary, 'choiceNotes': item['notes'],
      };
    });
  }
}

class HannFileError implements Exception {
  const HannFileError(this.message);
  final String message;
}

/// Native PDF decoders receive only hash-checked files, never an arbitrary
/// picker URI. The directory is private and excluded from cloud backups.
class HannFiles {
  HannFiles(this.folder);
  final Directory folder;
  static const channel = MethodChannel('kr.smartgichul.app/hann');
  static Future<HannFiles> open() async {
    final path = await channel.invokeMethod<String>('directory');
    if (path == null || path.isEmpty) {
      throw const HannFileError('저장 공간을 열 수 없습니다.');
    }
    return HannFiles(Directory(path));
  }

  File file(HannPaper paper) => File('${folder.path}/${paper.sha}.pdf');
  Future<bool> matches(File input, HannPaper paper) async =>
      await input.exists() &&
      await input.length() == paper.size &&
      (await sha256.bind(input.openRead()).first).toString() == paper.sha;

  Future<void> accept(HannPaper paper, File temp) async {
    if (!await matches(temp, paper)) {
      throw HannFileError(
        '${paper.name} 공식 문제지와 다른 파일입니다. 회차·등급과 문제지 PDF인지 확인해 주세요.',
      );
    }
    await temp.rename(file(paper).path);
  }

  Future<bool> install(
    HannPaper paper, {
    required bool pick,
    required void Function(double) progress,
  }) async {
    final temp = File('${folder.path}/${paper.sha}.part');
    try {
      if (pick) {
        final got = await channel.invokeMethod<bool>('pick', {
          'sha': paper.sha,
          'bytes': paper.size,
        });
        if (got != true) return false;
      } else {
        await _download(paper, temp, progress);
      }
      await accept(paper, temp);
      return true;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _download(
    HannPaper paper,
    File temp,
    void Function(double) progress,
  ) async {
    final uri = Uri.parse(paper.meta['download'] as String);
    if (uri.scheme != 'https' ||
        uri.host != 'www.historyexam.go.kr' ||
        !uri.path.startsWith('/api/site/files/')) {
      throw const HannFileError('공식 첨부파일 주소를 확인할 수 없습니다.');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    const timeout = Duration(seconds: 30);
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      req.followRedirects = false;
      final res = await req.close().timeout(timeout);
      if (res.statusCode != 200) {
        throw const HannFileError(
          '공식 첨부파일을 받을 수 없습니다. 자료실에서 받은 문제지 PDF를 선택해 주세요.',
        );
      }
      var length = 0;
      var reported = 0;
      await res
          .timeout(timeout)
          .map((chunk) {
            length += chunk.length;
            if (length > paper.size) {
              throw const HannFileError('공식 문제지와 크기가 다릅니다.');
            }
            if (length - reported >= 131072) {
              progress(length / paper.size);
              reported = length;
            }
            return chunk;
          })
          .pipe(temp.openWrite());
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> render(HannPaper paper, List<int> region) async {
    final bytes = await channel.invokeMethod<Uint8List>('render', {
      'sha': paper.sha,
      'region': region,
    });
    if (bytes == null || bytes.isEmpty) {
      throw const HannFileError('문제지를 표시할 수 없습니다.');
    }
    return bytes;
  }
}
