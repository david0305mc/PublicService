import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Source metadata shared by bundled papers and local imports.
abstract class ExamDocument {
  const ExamDocument();
  String get sha;
  String get name;
  String get source;
  String get download;
  int get size;
  String get fileDigest => sha;
  bool get imagesOnly => false;
  List<List> get images => const [];
}

/// Printed lines relative to the question crop: left, top, right, bottom,
/// then optional horizontal breaks in the whitespace between words.
class HannLayout {
  HannLayout(List row, this.words)
    : start = row[0] as int,
      end = row[1] as int,
      kind = kinds[row[2] as int],
      // A flat rectangle keeps the printed number, artwork and caption together.
      hasTiles = row.length > 4 && (row[4] as List).first is int,
      passage = row[3] is Map ? _lines(row[3]['passage'] as List) : const [],
      lines = [
        _lines((row[3] is Map ? row[3]['stem'] : row[3]) as List),
        for (final block in row.skip(4))
          if ((block as List).first is int)
            [block.cast<int>()]
          else
            _lines(block),
      ];
  static List<List<int>> _lines(List block) => [
    for (final line in block) (line as List).cast<int>(),
  ];
  final List<List<int>> passage;
  static const kinds = [
    '자료 해석',
    '맞지 않는 내용 찾기',
    '순서 배열',
    '보기 조합',
    '연표 읽기',
    '지도 읽기',
  ];
  final int start, end;
  final String kind;
  final List<List<List<int>>> lines;
  final bool hasTiles;
  // The first entry is the prompt. Illustrated options remain in the source.
  final List<String> words;
  bool wideTile(int index) {
    final [l, t, r, b] = lines[index].single;
    return r - l > 3 * (b - t);
  }

  /// Use the widest available gap without cutting a printed word. If the
  /// word itself exceeds the available space, the view fits just that word.
  static Iterable<int> breaks(List<int> line, double available) sync* {
    var left = line.first;
    for (var i = 4; i < line.length; i++) {
      final next = i + 1 == line.length ? line[2] : line[i + 1];
      if (next - left > available) {
        left = line[i];
        yield left;
      }
    }
    yield line[2];
  }

  bool get hasMaterial => end - start > 24;
}

class HannPaper extends ExamDocument {
  static const eras = <String, String>{
    'A': '선사·고대',
    'B': '고려',
    'C': '조선',
    'D': '근대',
    'E': '일제 강점기',
    'F': '현대',
    'X': '여러 시대',
  };
  HannPaper(this.meta, {this.assets});
  final AssetBundle? assets;
  String assetPath(List<int> region) =>
      'assets/bank/images/hann-offline/$examId-${region.join("-")}.webp';
  final Map<String, dynamic> meta;
  int get round => meta['round'] as int;
  @override
  bool get imagesOnly => meta['images'] != null;
  @override
  List<List> get images => (meta['images'] as List).cast<List>();
  @override
  String get fileDigest => imagesOnly ? meta['bundleHash'] as String : sha;
  String get level => meta['level'] as String;
  bool get basic => level == '기본';
  String get profile => basic ? 'hann-basic' : 'hann-advanced';
  String get subject => basic ? 'hann-basic-history' : 'hann-history';
  String get examId => '$profile-$round';
  @override
  String get name => '제$round회 $level';
  @override
  String get sha => meta['sha256'] as String;
  @override
  int get size => meta['bytes'] as int;
  @override
  String get source => meta['paperUrl'] as String;
  @override
  String get download => meta['download'] as String;
  static Future<List<HannPaper>> catalog({AssetBundle? bundle}) async {
    final raw = await (bundle ?? rootBundle).loadString(
      'content/hann-papers.json',
    );
    return (jsonDecode(raw) as List)
        .cast<Map<String, dynamic>>()
        .map(HannPaper.new)
        .toList();
  }

  List<List<int>> regions(int number) => imagesOnly
      ? [
          [
            number,
            0,
            0,
            images[number - 1][2] as int,
            images[number - 1][3] as int,
          ],
        ]
      : [
          if (meta['shared']['$number'] case final List shared)
            shared.cast<int>(),
          (meta['boxes'][number - 1] as List).cast<int>(),
        ];

  Future<List<Map<String, dynamic>>> records({AssetBundle? bundle}) async {
    final raw = await (bundle ?? rootBundle).loadString(
      'content/${meta['commentary']}',
    );
    final doc = jsonDecode(raw) as Map<String, dynamic>;
    final items = (doc['items'] as List).cast<Map<String, dynamic>>();
    final rows = jsonDecode(
      await (bundle ?? rootBundle).loadString('content/${meta['reading']}'),
    ) as List;
    if (rows.length != 50) throw const FormatException('문항 자료를 확인해 주세요.');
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
      final words = (meta['transcript'][i] as List).cast<String>();
      final layout = HannLayout(rows[i] as List, words);
      if (layout.lines.length != count + 1 ||
          words.length != (layout.hasTiles ? 1 : count + 1)) {
        throw FormatException('$name $n번 보기 수를 확인해 주세요.');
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
        'prompt': words.first,
        'layout': layout,
        'preview': '$name $n번 · ${words.first}',
        'text':
            '${words.join("\n")}\n${layout.kind}\n${item['topic']}\n$summary\n${(item['notes'] as List).join("\n")}',
        'answerLabelsOnly': false,
        'structured': true,
        'optionsHtml': layout.hasTiles
            ? List.generate(count, (j) => '${j + 1}')
            : words.skip(1).map(htmlEscape.convert).toList(),
        'bodyHtml': htmlEscape.convert(words.first), 'hannPaper': this,
        'explanation': summary, 'choiceNotes': item['notes'],
        if (item['sources'] case final List references)
          'hannReferences': [
            for (final id in references)
              doc['sources'][id] as Map<String, dynamic>,
          ],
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
class ExamFiles {
  ExamFiles(this.folder, {this.native = false});
  final bool native;
  final Directory folder;
  static const channel = MethodChannel('kr.smartgichul.app/hann');
  static Future<ExamFiles> open() async {
    final path = await channel.invokeMethod<String>('directory');
    if (path == null || path.isEmpty) {
      throw const HannFileError('저장 공간을 열 수 없습니다.');
    }
    return ExamFiles(Directory(path), native: true);
  }

  File file(ExamDocument paper) => File(
    '${folder.path}/${paper.sha}.${paper.imagesOnly ? 'images' : 'pdf'}',
  );
  Future<bool> matches(File input, ExamDocument paper) async {
    if (!await input.exists() || await input.length() != paper.size) {
      return false;
    }
    // Recheck on the platform worker at startup. Temp files and the JPG
    // bundle always go through the independent Dart byte check.
    if (native && !paper.imagesOnly && input.path == file(paper).path) {
      try {
        return await channel.invokeMethod<bool>('verify', {'sha': paper.sha}) ==
            true;
      } on PlatformException {
        return false;
      }
    }
    return (await sha256.bind(input.openRead()).first).toString() ==
        paper.fileDigest;
  }

  Future<void> accept(ExamDocument paper, File temp) async {
    if (!await matches(temp, paper)) {
      if (paper.imagesOnly) {
        throw const HannFileError('원본 JPG 50장을 다시 확인해 주세요.');
      }
      throw HannFileError(
        '${paper.name} 공식 문제지와 다른 파일입니다. 회차·등급과 문제지 PDF인지 확인해 주세요.',
      );
    }
    await temp.rename(file(paper).path);
  }

  // While the library stays open, keep only verified originals in memory.
  // Copy each slice so a single selection never retains the platform buffer.
  final _picked = <String, Uint8List>{};
  List<int> missingImages(ExamDocument paper) => [
    for (var i = 0; i < paper.images.length; i++)
      if (!_picked.containsKey(paper.images[i].first)) i + 1,
  ];
  void clearPickedImages() => _picked.clear();

  Future<bool> install(
    ExamDocument paper, {
    required bool pick,
    required void Function(double) progress,
  }) async {
    final temp = File('${folder.path}/${paper.sha}.part');
    try {
      if (paper.imagesOnly) {
        final parts = await channel.invokeMethod<Object>('pickImages', {
          'sha': paper.sha,
          'bytes': paper.size,
        });
        if (parts == false || parts == null) return false;
        final previous = _picked.length;
        final originals = {
          for (final entry in paper.images) entry[0] as String: entry[1] as int,
        };
        for (final bytes in (parts as List).cast<Uint8List>()) {
          final hash = sha256.convert(bytes).toString();
          if (originals[hash] == bytes.length) {
            _picked.putIfAbsent(hash, () => Uint8List.fromList(bytes));
          }
        }
        final missing = missingImages(paper);
        if (missing.isNotEmpty) {
          if (_picked.length == previous) {
            throw const HannFileError('새로 추가할 원본이 없어요. 중복·축소·편집한 이미지는 제외합니다.');
          }
          progress(1 - missing.length / paper.images.length);
          return false;
        }
        await collectImages(paper, [
          for (final hash in originals.keys) _picked[hash]!,
        ], temp);
      } else if (pick) {
        final got = await channel.invokeMethod<bool>('pick', {
          'sha': paper.sha,
          'bytes': paper.size,
        });
        if (got != true) return false;
      } else {
        await _download(paper, temp, progress);
      }
      await accept(paper, temp);
      if (paper.imagesOnly) clearPickedImages();
      return true;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  // Run only at cold start, before a picker can be opened.
  Future<void> clearInterruptedPicks(Iterable<HannPaper> papers) async {
    final paths = {
      '${folder.path}/selecting.part',
      for (final p in papers) '${folder.path}/${p.sha}.batch',
      for (final p in papers) '${folder.path}/${p.sha}.part',
    };
    try {
      await for (final entry in folder.list(followLinks: false)) {
        if (entry is File && paths.contains(entry.path)) {
          await entry.delete();
        }
      }
    } on FileSystemException {
      // Cleanup failure must not stop restoration of installed papers.
    }
  }

  Future<({List<HannPaper> added, int skipped})?> importPdfs(
    List<HannPaper> candidates,
    void Function(int, int) checked,
  ) async {
    final allowed = {
      for (final p in candidates)
        if (!p.imagesOnly) p.sha: p,
    };
    if (allowed.isEmpty) return null;
    final sizes = allowed.map((key, p) => MapEntry(key, p.size));
    File staged(String sha) => File('${folder.path}/$sha.batch');
    try {
      final result = await channel.invokeMethod<Object>('pickPdfs', {
        'sha': allowed.keys.first,
        'papers': sizes,
        'bytes': sizes.values.reduce((a, b) => a > b ? a : b),
      });
      if (result == null || result == false) return null;
      final hashes = (result as List).cast<String>();
      final added = <HannPaper>[];
      final seen = <String>{};
      var processed = 0;
      for (final hash in hashes) {
        final p = allowed[hash];
        if (p != null && seen.add(hash)) {
          try {
            // Do not trust the filename or even the hash returned by the picker.
            await accept(p, staged(hash));
            added.add(p);
          } on HannFileError {
            // Keep other valid papers when a file was truncated or changed.
          } on FileSystemException {
            // Report missing files or insufficient disk space as skipped.
          }
        }
        checked(++processed, hashes.length);
      }
      return (added: added, skipped: hashes.length - added.length);
    } finally {
      for (final hash in allowed.keys) {
        final part = staged(hash);
        try {
          if (await part.exists()) await part.delete();
        } on FileSystemException {
          // A stale staging file cannot be loaded as an installed paper.
        }
      }
    }
  }

  // Compare original bytes, never rely on names or picker order.
  Future<void> collectImages(
    ExamDocument paper,
    List<Uint8List> images,
    File temp,
  ) async {
    final byHash = {
      for (final image in images) sha256.convert(image).toString(): image,
    };
    if (images.length != 50 ||
        byHash.length != 50 ||
        paper.images.any((entry) => byHash[entry.first]?.length != entry[1])) {
      throw const HannFileError(
        '제55회 기본 원본 JPG 50장을 모두 선택해 주세요. 중복되거나 편집한 이미지는 사용할 수 없습니다.',
      );
    }
    final data = BytesBuilder(copy: false);
    for (final item in paper.images) {
      data.add(byHash[item.first]!);
    }
    await temp.writeAsBytes(data.takeBytes(), flush: true);
  }

  Future<Uint8List> imageAt(ExamDocument paper, int number) async {
    final entry = paper.images[number - 1];
    final offset = paper.images
        .take(number - 1)
        .fold<int>(0, (sum, row) => sum + (row[1] as int));
    final source = await file(paper).open();
    try {
      await source.setPosition(offset);
      final bytes = await source.read(entry[1] as int);
      if (sha256.convert(bytes).toString() != entry.first) {
        throw const HannFileError('문제지 이미지를 다시 확인해 주세요.');
      }
      return bytes;
    } finally {
      await source.close();
    }
  }

  Future<void> _download(
    ExamDocument paper,
    File temp,
    void Function(double) progress,
  ) async {
    final uri = Uri.parse(paper.download);
    final history =
        uri.host == 'www.historyexam.go.kr' &&
        uri.path.startsWith('/api/site/files/');
    final driving =
        uri.host == 'www.koroad.or.kr' &&
        uri.path == '/file/FileDown.do' &&
        uri.query == 'atchFileId=FID00143753&fileSn=0';
    if (uri.scheme != 'https' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        !(history || driving)) {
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

  static Future<Uint8List> render(ExamDocument paper, List<int> region) async {
    if (paper is HannPaper && paper.assets != null) {
      final data = await paper.assets!.load(paper.assetPath(region));
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    if (paper.imagesOnly) return (await open()).imageAt(paper, region.first);
    final pages = paper is HannPaper ? paper.meta['appleRendering'] : null;
    final hints = pages is Map ? pages[region.first.toString()] : null;
    final bytes = await channel.invokeMethod<Uint8List>('render', {
      'sha': paper.sha,
      'region': region,
      if (hints case final List instructions) 'appleRendering': instructions,
    });
    if (bytes == null || bytes.isEmpty) {
      throw const HannFileError('문제지를 표시할 수 없습니다.');
    }
    return bytes;
  }
}

typedef HannFiles = ExamFiles;
