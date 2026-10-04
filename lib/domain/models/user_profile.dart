/// Identity of the reader.
///
/// Statistics deliberately do not live here: they are derived from the real
/// library by the application state, so Profile cannot display an invented
/// number.
class UserProfile {
  final String id;
  final String name;
  final String avatarUrl;
  final String memberSince;

  const UserProfile({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.memberSince,
  });
}
