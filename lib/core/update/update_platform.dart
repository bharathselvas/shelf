import 'package:flutter/services.dart';

/// The installed build, and where a downloaded APK may be kept.
class AppBuild {
  const AppBuild({
    required this.versionName,
    required this.versionCode,
    required this.updateDirectory,
  });

  final String versionName;
  final int versionCode;
  final String updateDirectory;
}

/// What the updater needs from the operating system. Android only: no other
/// platform lets an app install a new copy of itself.
abstract class UpdatePlatform {
  Future<AppBuild> appBuild();
  Future<String> sha256Of(String path);

  /// Whether the reader has let Shelf install apps.
  Future<bool> canInstall();
  Future<void> openInstallSettings();

  /// Hands the APK to the system installer, which asks the reader to confirm.
  Future<void> install(String path);
}

class AndroidUpdatePlatform implements UpdatePlatform {
  const AndroidUpdatePlatform();

  static const _channel = MethodChannel('app.shelf/updater');

  @override
  Future<AppBuild> appBuild() async {
    final info = (await _channel.invokeMapMethod<String, Object?>('info'))!;
    return AppBuild(
      versionName: info['versionName']! as String,
      versionCode: info['versionCode']! as int,
      updateDirectory: info['updateDirectory']! as String,
    );
  }

  @override
  Future<String> sha256Of(String path) async =>
      (await _channel.invokeMethod<String>('sha256', {'path': path}))!;

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});
}
