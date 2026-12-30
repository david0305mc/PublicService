part of 'study.dart';

/// Guest and account records are separate. Signing in to another account never
/// shows or uploads records that belong to someone else.
extension AccountStudy on StudyController {
  int get pendingCount =>
      account == null ? 0 : marks.values.where((m) => m.dirty).length;

  Future<void> _readAccountDetails(String? id) async {
    account = id;
    marks = {...derivedMarks(state), ...await storage.readMarks(account: id)};
    position = id == null
        ? const SyncPosition()
        : await storage.readPosition(id);
    final guest = id == null ? null : await storage.read();
    guestHasRecords = guest != null && hasStudyRecords(parseState(guest));
  }

  Future<void> _open(String? id) async {
    final saved = await storage.read(account: id);
    final next = saved == null ? initialState() : parseState(saved);
    await storage.commit(
      StudyCommit(
        account: id,
        payload: saved == null ? jsonEncode(next) : null,
        activate: true,
      ),
    );
    state = next;
    await _readAccountDetails(id);
  }

  Future<void> openAccount(String id) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) {
      throw const FormatException('계정 정보를 확인하지 못했습니다.');
    }
    await _exclusive(() async {
      if (account != id) await _open(id);
    });
    notifyDeviceMetadata();
    await finishExpiredMock();
  }

  /// After signing out the same records stay on screen and stop syncing. Guest
  /// records that were kept apart come back instead, or nobody could reach them.
  Future<void> closeAccount() async {
    await _exclusive(() async {
      if (account != null && guestHasRecords) await _open(null);
    });
    notifyDeviceMetadata();
    await finishExpiredMock();
  }

  /// Adds the guest records to the open account. Settings of the account win;
  /// for every other item the later change wins.
  Future<void> mergeGuest() async {
    await _exclusive(() async {
      final id = account;
      final saved = await storage.read();
      if (id == null || saved == null) return;
      final guest = parseState(saved);
      final guestMarks = {...derivedMarks(guest), ...await storage.readMarks()};
      final merged = mergeStudyRecords(state, guest);
      final mine = syncItems(state);
      final theirs = syncItems(guest);
      final joined = <String, SyncMark>{};
      for (final item in {
        ...mine.keys,
        ...marks.keys,
        ...theirs.keys,
        ...syncItems(merged).keys,
      }) {
        if (item.startsWith('points:')) {
          // Already united by mergeStudyRecords; upload what the account lacks.
          final had = (mine[item] as List?) ?? const [];
          if (!((theirs[item] as List?) ?? const []).every(had.contains)) {
            final a = marks[item]?.changedAt ?? 0;
            final b = guestMarks[item]?.changedAt ?? 0;
            joined[item] = SyncMark(a > b ? a : b);
          }
          continue;
        }
        final own = marks[item];
        final other = theirs[item] == null ? null : guestMarks[item];
        final setting = item.startsWith('setting:');
        if (other != null &&
            (own == null || !setting && other.changedAt > own.changedAt)) {
          // A choice made before signing in must lose to one that another
          // phone has already stored in this account.
          final at = setting ? 1 : other.changedAt;
          applySyncItem(merged, item, theirs[item], at);
          joined[item] = SyncMark(at);
        } else {
          applySyncItem(merged, item, mine[item], own?.changedAt ?? 0);
        }
      }
      merged['mobileSession'] ??= guest['mobileSession'];
      final draft = guest['mobileMock'];
      final archive = merged['mobileMockArchive'] as List;
      if (merged['mobileMock'] == null) {
        merged['mobileMock'] = draft;
      } else if (draft != null && archive.length < 5000) {
        // Two running exams: keep the answers of the guest's one.
        final time = DateTime.now();
        archive.add({
          ...draft as Map,
          'remainingMs': mockRemaining(draft.cast(), time),
          'runningSince': null,
          'archivedAt': time.millisecondsSinceEpoch,
        });
      }
      merged['mobileBeforeMerge'] = withoutRecovery(state);
      merged['mobileMergedGuest'] = true;
      final next = parseState(jsonEncode(merged));
      await storage.commit(
        StudyCommit(
          account: id,
          payload: jsonEncode(next),
          marks: joined,
          removeGuest: true,
          guestCopy: jsonEncode(withoutRecovery(guest)),
        ),
      );
      state = next;
      marks = {...marks, ...joined};
      guestHasRecords = false;
    });
    notifyDeviceMetadata();
  }

  /// Returns to the records from before the last merge. If guest records were
  /// joined to an account, they become separate guest records again.
  Future<void> undoMerge() async {
    final before = jsonEncode(state['mobileBeforeMerge']);
    final guest = account != null && state['mobileMergedGuest'] == true
        ? await storage.readGuestCopy()
        : null;
    // Bring the guest back first: a failure in between leaves a duplicate,
    // never a loss.
    if (guest != null) {
      await storage.commit(StudyCommit(payload: guest));
      guestHasRecords = hasStudyRecords(parseState(guest));
    }
    await restore(before);
  }

  /// Takes the account off this phone after the server has deleted it.
  Future<void> removeAccount({required bool keepRecords}) async {
    await _exclusive(() async {
      final id = account;
      if (id == null) return;
      final saved = await storage.read();
      final guest = saved == null ? initialState() : parseState(saved);
      final next = !keepRecords
          ? guest
          : hasStudyRecords(guest)
          ? mergeStudyRecords(guest, state)
          : withoutRecovery(state);
      await storage.commit(
        StudyCommit(
          payload: jsonEncode(next),
          activate: true,
          removeAccount: id,
          // The copy holds records that were joined to this account.
          removeGuestCopy: !keepRecords,
        ),
      );
      state = next;
      await _readAccountDetails(null);
    });
    notifyDeviceMetadata();
  }

  List<SyncItem> changedItems(int limit) {
    final dirty = marks.entries
        .where((e) => e.value.dirty)
        .take(limit)
        .toList();
    if (dirty.isEmpty) return const [];
    final values = syncItems(state);
    return [
      for (final e in dirty) SyncItem(e.key, values[e.key], e.value.changedAt),
    ];
  }

  /// Stores one server reply. [sent] items that were not edited meanwhile are
  /// settled and take the server's version; newer local edits are kept.
  Future<void> applySync({
    required String owner,
    required List<SyncItem> sent,
    required List<SyncItem> received,
    required SyncPosition next,
  }) async {
    await _exclusive(() async {
      if (account != owner) throw StateError('계정이 바뀌었습니다.');
      final updated = <String, SyncMark>{
        for (final item in sent)
          if (marks[item.item]?.changedAt == item.changedAt)
            item.item: SyncMark(item.changedAt, dirty: false),
      };
      Map<String, dynamic>? records;
      final current = received.isEmpty ? const {} : syncItems(state);
      for (final item in received) {
        final mark = updated[item.item] ?? marks[item.item];
        if (item.item.startsWith('points:')) {
          // Both sides count. Points earned meanwhile still have to go up.
          final mine = (current[item.item] as List?) ?? const [];
          final theirs = item.value as List;
          final ahead =
              theirs.length < maxDayPoints && !mine.every(theirs.contains);
          final at = mark?.changedAt ?? 0;
          updated[item.item] = SyncMark(
            at > item.changedAt ? at : item.changedAt,
            dirty: ahead,
          );
          if (!theirs.every(mine.contains)) {
            records ??= copyRecords(state);
            applySyncItem(records, item.item, theirs, item.changedAt);
          }
          continue;
        }
        if (mark != null && mark.dirty && mark.changedAt > item.changedAt) {
          continue;
        }
        updated[item.item] = SyncMark(item.changedAt, dirty: false);
        if (!sameSyncValue(current[item.item], item.value)) {
          records ??= copyRecords(state);
          applySyncItem(records, item.item, item.value, item.changedAt);
        }
      }
      // Never store something the app could not open again.
      final parsed = records == null ? null : parseState(jsonEncode(records));
      await storage.commit(
        StudyCommit(
          account: owner,
          payload: parsed == null ? null : jsonEncode(parsed),
          marks: updated,
          position: next,
        ),
      );
      if (parsed != null) state = parsed;
      marks = {...marks, ...updated};
      position = next;
    });
    notifyDeviceMetadata();
  }

  /// The server no longer knows this phone's position. Send everything again.
  Future<void> restartSync(String owner) async {
    await _exclusive(() async {
      if (account != owner) throw StateError('계정이 바뀌었습니다.');
      final all = {
        for (final e in marks.entries) e.key: SyncMark(e.value.changedAt),
      };
      final next = SyncPosition(syncedAt: position.syncedAt);
      await storage.commit(
        StudyCommit(account: owner, marks: all, position: next),
      );
      marks = all;
      position = next;
    });
  }
}
