import 'package:embelia/features/tasks/task_record.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const hourMs = 3600000;
  const now = 1700000000000;

  group('TaskStatus', () {
    test('round-trips through value / fromValue', () {
      for (final s in TaskStatus.values) {
        expect(TaskStatus.fromValue(s.value), s);
      }
    });

    test('missing or unknown status reads as active (legacy migration)', () {
      expect(TaskStatus.fromValue(null), TaskStatus.active);
      expect(TaskStatus.fromValue('weird'), TaskStatus.active);
    });
  });

  group('TaskRecord.create — a new active task', () {
    test('defaults status active, createdAt=now, dueAt=now + totalTime hours',
        () {
      final r =
          TaskRecord.create(taskName: 'Walk', taskTotalTime: 2.0, now: now);
      expect(r.status, TaskStatus.active);
      expect(r.createdAt, now);
      expect(r.dueAt, now + 2 * hourMs);
      expect(r.completedAt, isNull);
      expect(r.onTime, isNull);
    });

    test('accepts an explicit dueAt', () {
      final r = TaskRecord.create(
          taskName: 'Walk',
          taskTotalTime: 2.0,
          now: now,
          dueAt: now + 5 * hourMs);
      expect(r.dueAt, now + 5 * hourMs);
    });
  });

  group('TaskRecord.fromMap — migration-friendly', () {
    test(
        'a legacy doc (taskStartTime, no status/dueAt) → active + derived dueAt',
        () {
      const start = now;
      final r = TaskRecord.fromMap({
        'taskName': 'Yoga',
        'taskStartTime': start,
        'taskTotalTime': 3.0,
        'email': 'a@b.com',
        'name': 'A',
      }, id: 'Yoga');
      expect(r.id, 'Yoga');
      expect(r.status, TaskStatus.active); // missing status → active
      expect(r.createdAt, start); // createdAt ← taskStartTime
      expect(r.dueAt, start + 3 * hourMs); // derived, preserves old semantics
      expect(r.completedAt, isNull);
      expect(r.onTime, isNull);
    });

    test('prefers explicit createdAt/dueAt/status/completion when present', () {
      final r = TaskRecord.fromMap({
        'taskName': 'Run',
        'taskTotalTime': 1.0,
        'createdAt': 100,
        'dueAt': 999,
        'status': 'completed',
        'completedAt': 500,
        'onTime': true,
        'taskStartTime': 50,
      }, id: 'abc');
      expect(r.createdAt, 100);
      expect(r.dueAt, 999);
      expect(r.status, TaskStatus.completed);
      expect(r.completedAt, 500);
      expect(r.onTime, true);
    });

    test('handles double timestamps and a missing taskName', () {
      final r = TaskRecord.fromMap(
          {'taskTotalTime': 2.0, 'createdAt': 100.0, 'dueAt': 200.0});
      expect(r.taskName, '');
      expect(r.createdAt, 100);
      expect(r.dueAt, 200);
    });
  });

  group('TaskRecord.toMap', () {
    test('writes status string, dueAt, createdAt + legacy taskStartTime', () {
      final m =
          TaskRecord.create(taskName: 'Walk', taskTotalTime: 2.0, now: 1000)
              .toMap();
      expect(m['taskName'], 'Walk');
      expect(m['taskTotalTime'], 2.0);
      expect(m['status'], 'active');
      expect(m['createdAt'], 1000);
      expect(m['dueAt'], 1000 + 2 * hourMs);
      expect(m['taskStartTime'], 1000); // legacy field for the current UI
      expect(m.containsKey('completedAt'), isFalse); // omitted while null
      expect(m.containsKey('onTime'), isFalse);
    });

    test('includes completion fields when set', () {
      final m = const TaskRecord(
        taskName: 'X',
        taskTotalTime: 1.0,
        createdAt: 0,
        dueAt: 100,
        status: TaskStatus.completed,
        completedAt: 50,
        onTime: true,
      ).toMap();
      expect(m['status'], 'completed');
      expect(m['completedAt'], 50);
      expect(m['onTime'], true);
    });

    test('round-trips through fromMap', () {
      const original = TaskRecord(
        taskName: 'X',
        taskTotalTime: 1.5,
        createdAt: 10,
        dueAt: 110,
        status: TaskStatus.completed,
        completedAt: 90,
        onTime: false,
      );
      final back = TaskRecord.fromMap(original.toMap(), id: 'id1');
      expect(back.taskName, 'X');
      expect(back.taskTotalTime, 1.5);
      expect(back.createdAt, 10);
      expect(back.dueAt, 110);
      expect(back.status, TaskStatus.completed);
      expect(back.completedAt, 90);
      expect(back.onTime, false);
      expect(back.id, 'id1');
    });
  });
}
