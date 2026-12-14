import 'dart:ffi';

import 'package:sqlite3/open.dart';

/// Loads the system SQLite library on Linux test hosts.
///
/// On Android/iOS the bundled `sqlite3_flutter_libs` provide it; a desktop
/// Linux host resolves the system library, which only ships as
/// `libsqlite3.so.0`, so the FFI lookup by bare name fails without this.
void ensureSqliteForTests() {
  open.overrideFor(
    OperatingSystem.linux,
    () => DynamicLibrary.open('/lib64/libsqlite3.so.0'),
  );
}
