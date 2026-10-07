import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/user_profile.dart';
import '../../../domain/repositories/profile_repository.dart';

/// SQLite-backed [ProfileRepository]: the single local reader identity row.
///
/// A fresh install has no profile row yet. Rather than seeding a fake user at
/// migration time, the first read materializes a plain local profile
/// (`Reader`), which the reader can later overwrite through import. Nothing
/// here is account data or a credential.
class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository(this._db);

  final Database _db;

  static const _default = UserProfile(
    id: 'local-user',
    name: 'Reader',
    avatarUrl: '',
    memberSince: '2026',
  );

  @override
  Future<UserProfile> getProfile() async {
    final rows = _db.select('SELECT * FROM profiles LIMIT 1');
    if (rows.isEmpty) {
      _db.execute(
        'INSERT INTO profiles (id, name, avatar_url, member_since) VALUES (?, ?, ?, ?)',
        [_default.id, _default.name, _default.avatarUrl, _default.memberSince],
      );
      return _default;
    }
    final row = rows.first;
    return UserProfile(
      id: row['id'] as String,
      name: row['name'] as String,
      avatarUrl: row['avatar_url'] as String,
      memberSince: row['member_since'] as String,
    );
  }
}
