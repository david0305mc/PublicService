part of 'study.dart';

enum QuestionStatus {
  multiple('복수 정답'),
  allAccepted('모든 선택지 인정'),
  credit('전원 정답'),
  unscored('정답 없음'),
  error('공식 출제 오류'),
  law('법령 변경'),
  standard('기준 변경'),
  pending('해설 검토 중'),
  changed('정답 변경');

  const QuestionStatus(this.label);
  final String label;
}

enum StatusOption {
  preview('문항 상태 미리 보기', '일반 학습에서 복수 정답, 모든 선택지 인정, 정답 변경을 미리 표시합니다.', false),
  law('법령 변경 문항 사전 표시', '개정 사실만 표시합니다. 정답과 근거는 채점 뒤에 공개합니다.', false),
  pending('해설 검토 중 문항 표시', '채점 뒤에 검토 사유를 표시합니다.', true),
  notice('채점 불가 문항 사전 안내', '학습 전 안내를 추가합니다. 채점 제외 표시는 항상 유지됩니다.', true),
  exclude(
    '모의고사 오류 문항 제외',
    '회차 모의고사에서 전원 정답·모든 선택지 인정 문항 등을 같은 과목의 다른 문항으로 보충합니다. 정답 없는 문항은 항상 제외합니다.',
    true,
  );

  const StatusOption(this.title, this.description, this.initial);
  final String title, description;
  final bool initial;
}

extension StatusVisibility on StudyController {
  bool statusEnabled(StatusOption option) =>
      _statusOptions[option] ?? option.initial;
  Future<void> setStatusOption(StatusOption option, bool value) async {
    if (storage case final SqliteStudyStorage db) {
      await db.database.insert('local_metadata', {
        'key': 'question_status_${option.name}',
        'value': value ? '1' : '0',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    _statusOptions[option] = value;
    notifyDeviceMetadata();
  }

  Future<void> _loadStatusOptions() async {
    if (storage case final SqliteStudyStorage db) {
      final values = {
        for (final row in await db.database.query(
          'local_metadata',
          where: 'key GLOB ?',
          whereArgs: ['question_status_*'],
        ))
          row['key']: row['value'],
      };
      for (final o in StatusOption.values) {
        final value = values['question_status_${o.name}'];
        if (value == '1' || value == '0') _statusOptions[o] = value == '1';
      }
    }
  }

  List<QuestionStatus> visibleStatuses(
    Question q, {
    required bool submitted,
    bool timed = false,
  }) => q.statuses.where((s) {
    if (submitted) {
      return s != QuestionStatus.pending || statusEnabled(StatusOption.pending);
    }
    if (timed) return false;
    return switch (s) {
      QuestionStatus.unscored ||
      QuestionStatus.credit ||
      QuestionStatus.error => statusEnabled(StatusOption.notice),
      QuestionStatus.law ||
      QuestionStatus.standard => statusEnabled(StatusOption.law),
      QuestionStatus.pending => false,
      _ => statusEnabled(StatusOption.preview),
    };
  }).toList();
}
