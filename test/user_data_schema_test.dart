import 'package:embelia/authentication/user_data_schema.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserDataSchema.migrationPatch — lazy, non-destructive', () {
    test('a legacy doc gains new fields derived from existing values', () {
      final patch = UserDataSchema.migrationPatch({
        'email': 'a@b.com',
        'healthScore': 72,
        'streak': 4,
        'prizeMoney': 30,
        'name': 'A',
        'totalTask': 2,
        'healthProfileCreated': true,
      });
      expect(patch, {
        'assessmentScore': 72, // = clamp(legacy healthScore)
        'xp': 0,
        'currentStreak': 4, // = max(0, legacy streak)
        'longestStreak': 4,
        'lastActiveDate': null,
      });
    });

    test('assessmentScore is clamped from an out-of-range legacy healthScore',
        () {
      final patch =
          UserDataSchema.migrationPatch({'healthScore': 130, 'streak': 0});
      expect(patch['assessmentScore'], 100);
    });

    test('a negative legacy streak floors currentStreak/longestStreak to 0',
        () {
      final patch =
          UserDataSchema.migrationPatch({'healthScore': 50, 'streak': -3});
      expect(patch['currentStreak'], 0);
      expect(patch['longestStreak'], 0);
    });

    test('an already-migrated doc yields an empty patch (no write)', () {
      final patch = UserDataSchema.migrationPatch({
        'assessmentScore': 60,
        'xp': 40,
        'currentStreak': 2,
        'longestStreak': 5,
        'lastActiveDate': '2026-06-18',
        'healthScore': 60,
      });
      expect(patch, isEmpty);
    });

    test('missing legacy fields default to neutral values', () {
      final patch = UserDataSchema.migrationPatch({});
      expect(patch, {
        'assessmentScore': 0,
        'xp': 0,
        'currentStreak': 0,
        'longestStreak': 0,
        'lastActiveDate': null,
      });
    });
  });

  group('UserDataSchema.fromMap — robust to legacy/partial docs', () {
    test('reads a legacy doc without throwing and derives the new fields', () {
      final s = UserDataSchema.fromMap({
        'email': 'a@b.com',
        'healthScore': 80,
        'streak': 3,
        'prizeMoney': 15,
        'name': 'A',
        'totalTask': 1,
        'healthProfileCreated': true,
      });
      expect(s.assessmentScore, 80); // derived from healthScore
      expect(s.currentStreak, 3); // derived from streak
      expect(s.longestStreak, 3);
      expect(s.xp, 0);
      expect(s.lastActiveDate, isNull);
    });

    test('handles doubles coming back from Firestore numerics', () {
      final s = UserDataSchema.fromMap(
          {'healthScore': 50.0, 'xp': 20.0, 'prizeMoney': 5.0});
      expect(s.healthScore, 50);
      expect(s.xp, 20);
      expect(s.prizeMoney, 5);
    });

    test('prefers stored new fields over legacy derivations', () {
      final s = UserDataSchema.fromMap({
        'healthScore': 80,
        'assessmentScore': 65,
        'streak': 3,
        'currentStreak': 9,
      });
      expect(s.assessmentScore, 65);
      expect(s.currentStreak, 9);
    });

    test('an empty map produces all defaults without throwing', () {
      final s = UserDataSchema.fromMap({});
      expect(s.email, '');
      expect(s.assessmentScore, 0);
      expect(s.healthProfileCreated, false);
      expect(s.lastActiveDate, isNull);
    });

    test('clamps and floors out-of-range stored values', () {
      final s = UserDataSchema.fromMap({
        'healthScore': 250,
        'assessmentScore': -5,
        'prizeMoney': -10,
        'xp': -1,
        'currentStreak': -2,
      });
      expect(s.healthScore, 100);
      expect(s.assessmentScore, 0);
      expect(s.prizeMoney, 0);
      expect(s.xp, 0);
      expect(s.currentStreak, 0);
    });
  });

  group('UserDataSchema.toMap — writes legacy + new fields', () {
    final full = UserDataSchema(
      email: 'a@b.com',
      healthScore: 70,
      assessmentScore: 68,
      streak: 2,
      currentStreak: 2,
      longestStreak: 5,
      lastActiveDate: '2026-06-18',
      xp: 120,
      prizeMoney: 40,
      name: 'A',
      totalTask: 3,
      healthProfileCreated: true,
    );

    test('includes the new gamification fields', () {
      final map = full.toMap();
      expect(map['assessmentScore'], 68);
      expect(map['xp'], 120);
      expect(map['currentStreak'], 2);
      expect(map['longestStreak'], 5);
      expect(map['lastActiveDate'], '2026-06-18');
      // legacy fields are kept during the migration window
      expect(map['healthScore'], 70);
      expect(map['prizeMoney'], 40);
    });

    test('round-trips through fromMap', () {
      final round = UserDataSchema.fromMap(full.toMap());
      expect(round.assessmentScore, 68);
      expect(round.currentStreak, 2);
      expect(round.longestStreak, 5);
      expect(round.lastActiveDate, '2026-06-18');
      expect(round.xp, 120);
    });
  });

  group('a brand-new user (default-constructed) is born already migrated', () {
    test('migrationPatch over a fresh toMap is empty', () {
      final fresh = UserDataSchema(
        email: 'new@b.com',
        healthScore: 0,
        streak: 0,
        prizeMoney: 0,
        name: 'New',
        totalTask: 0,
        healthProfileCreated: false,
      );
      expect(UserDataSchema.migrationPatch(fresh.toMap()), isEmpty);
    });
  });
}
