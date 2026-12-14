import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/user_profile.dart';

import 'helpers/mock/mock_profile_repository.dart';

void main() {
  group('UserProfile', () {
    test('memberSinceYear reads the year from a stored ISO date', () {
      const profile = UserProfile(
        id: 'local-user',
        name: 'Reader',
        avatarUrl: '',
        memberSince: '2024-03-17',
      );
      expect(profile.memberSinceYear, '2024');
    });

    test('memberSinceYear accepts a legacy bare year', () {
      const profile = UserProfile(
        id: 'local-user',
        name: 'Reader',
        avatarUrl: '',
        memberSince: '2019',
      );
      expect(profile.memberSinceYear, '2019');
    });

    test('memberSinceYear is null for an unreadable value, not a crash', () {
      const profile = UserProfile(
        id: 'local-user',
        name: 'Reader',
        avatarUrl: '',
        memberSince: '',
      );
      expect(profile.memberSinceYear, isNull);
    });

    test('copyWith edits the given fields and keeps the rest', () {
      const profile = UserProfile(
        id: 'local-user',
        name: 'Reader',
        avatarUrl: '',
        memberSince: '2026-10-08',
      );
      final renamed = profile.copyWith(name: 'Sam');
      expect(renamed.name, 'Sam');
      expect(renamed.memberSince, '2026-10-08');
      expect(renamed.id, 'local-user');
    });

    test('equality covers every field', () {
      const a = UserProfile(
        id: 'u',
        name: 'A',
        avatarUrl: '',
        memberSince: '2020',
      );
      expect(a, a.copyWith());
      expect(a, isNot(a.copyWith(name: 'B')));
      expect(a, isNot(a.copyWith(memberSince: '2021')));
    });
  });

  group('MockProfileRepository', () {
    test('a rename is visible on the next read', () async {
      final repo = MockProfileRepository();
      await repo.saveProfile(
        const UserProfile(
          id: 'user-001',
          name: '  Sam Rivera  ',
          avatarUrl: '  https://example.com/a.png  ',
          memberSince: '2019',
        ),
      );
      final stored = await repo.getProfile();
      expect(stored.name, 'Sam Rivera', reason: 'whitespace is trimmed');
      expect(stored.avatarUrl, 'https://example.com/a.png');
      expect(
        stored.memberSince,
        '2019',
        reason: 'a rename must not rewrite the join date',
      );
    });

    test('refuses a blank name', () async {
      final repo = MockProfileRepository();
      await expectLater(
        repo.saveProfile(
          const UserProfile(
            id: 'user-001',
            name: '   ',
            avatarUrl: '',
            memberSince: '2019',
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
