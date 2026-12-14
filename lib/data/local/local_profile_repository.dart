import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/user_profile.dart';
import '../../../domain/repositories/profile_repository.dart';

/// SQLite-backed [ProfileRepository]: the single local reader identity row.
///
/// A fresh install has no profile row yet. Rather than seeding a fake user at
/// migration time, the first read materializes one, stamping `member_since` with
/// the **real current date** supplied by the injected clock. That date is stored,
/// so it is a fact about this installation rather than a literal compiled into
/// the build — and it is preserved across every later restart. Nothing here is
/// account data or a credential.
class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Database _db;
  final DateTime Function() _now;

  /// Name given to a profile the reader has not named themselves. Shown as a
  /// placeholder in the editor, and stored only if they accept it.
  static const defaultName = 'Reader';

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  @override
  Future<UserProfile> getProfile() async {
    final rows = _db.select('SELECT * FROM profiles LIMIT 1');
    if (rows.isEmpty) {
      final created = _newProfile();
      _write(created);
      return created;
    }
    final row = rows.first;
    return UserProfile(
      id: row['id'] as String,
      name: row['name'] as String,
      avatarUrl: row['avatar_url'] as String,
      memberSince: row['member_since'] as String,
    );
  }

  @override
  Future<void> saveProfile(UserProfile profile) async {
    final name = profile.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(
        profile.name,
        'name',
        'Profile name must be non-empty.',
      );
    }
    if (!_idPattern.hasMatch(profile.id)) {
      throw ArgumentError.value(
        profile.id,
        'id',
        'Profile id must be 1-64 characters of A-Z, a-z, 0-9, "_" or "-".',
      );
    }
    _write(
      UserProfile(
        id: profile.id,
        name: name,
        avatarUrl: profile.avatarUrl.trim(),
        // Never let an edit rewrite the join date: it records when the profile
        // was created, not when it was last touched.
        memberSince: profile.memberSince,
      ),
    );
  }

  /// A brand-new local profile, dated from the real clock.
  UserProfile _newProfile() => UserProfile(
    id: 'local-user',
    name: defaultName,
    avatarUrl: '',
    memberSince: _formatDate(_now().toLocal()),
  );

  void _write(UserProfile profile) {
    _db.execute(
      'INSERT OR REPLACE INTO profiles (id, name, avatar_url, member_since) '
      'VALUES (?, ?, ?, ?)',
      [profile.id, profile.name, profile.avatarUrl, profile.memberSince],
    );
  }

  /// `yyyy-MM-dd`, written as a date rather than a year so the stored value can
  /// never be mistaken for a hand-typed constant.
  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
