/// Identity of the reader.
///
/// Statistics deliberately do not live here: they are derived from the real
/// library by the application state, so Profile cannot display an invented
/// number.
///
/// [memberSince] is *stored data, not a constant*. The local backend writes the
/// date the profile row was first created on this device; it is never a literal
/// compiled into the build. [memberSinceYear] is the only thing the UI shows, so
/// a stored `2026-10-08` and a legacy `2026` both render correctly.
class UserProfile {
  final String id;
  final String name;
  final String avatarUrl;

  /// When this profile was created, as stored. Format-tolerant: readers parse
  /// it through [memberSinceYear] rather than assuming an ISO date.
  final String memberSince;

  const UserProfile({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.memberSince,
  });

  /// The four-digit year of [memberSince], or `null` when the stored value has
  /// no leading year.
  ///
  /// Deliberately tolerant rather than throwing: a profile row written by an
  /// older build, or imported from a hand-edited backup, must still render
  /// instead of taking the Profile screen down.
  String? get memberSinceYear {
    final match = RegExp(r'^(\d{4})').firstMatch(memberSince.trim());
    return match?.group(1);
  }

  /// The same profile with edited fields.
  UserProfile copyWith({String? name, String? avatarUrl, String? memberSince}) =>
      UserProfile(
        id: id,
        name: name ?? this.name,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        memberSince: memberSince ?? this.memberSince,
      );

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.id == id &&
      other.name == name &&
      other.avatarUrl == avatarUrl &&
      other.memberSince == memberSince;

  @override
  int get hashCode => Object.hash(id, name, avatarUrl, memberSince);

  @override
  String toString() => 'UserProfile($id, $name)';
}