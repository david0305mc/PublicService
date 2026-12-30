import 'dart:convert';
import 'dart:io';

import 'package:gongbu_mobile/study.dart';

/// The generated bank before it is split. It keeps authoring fields that the
/// app does not load, such as references, media and original options.
final Map<String, dynamic> unsplitBank = jsonDecode(
  File('assets/bank/questions.json').readAsStringSync(),
) as Map<String, dynamic>;

final Map<String, Map<String, dynamic>> _byId = {
  for (final q
      in (unsplitBank['questions'] as List).cast<Map<String, dynamic>>())
    q['id'] as String: q,
};

extension AuthoringData on Question {
  Map<String, dynamic> get authored => _byId[id]!;
}
