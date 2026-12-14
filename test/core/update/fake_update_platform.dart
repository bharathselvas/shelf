import 'dart:convert';
import 'dart:io';

import 'package:shelf/core/update/update_platform.dart';

final fakeDigest = 'a' * 64;

String manifestJson({
  required int versionCode,
  String apkUrl = 'https://example.com/shelf.apk',
}) => jsonEncode({
  'versionName': '1.0.1',
  'versionCode': versionCode,
  'apkUrl': apkUrl,
  'sha256': fakeDigest,
});

class FakeUpdatePlatform implements UpdatePlatform {
  FakeUpdatePlatform(this.dir);

  final Directory dir;
  int versionCode = 1;
  String digest = fakeDigest;
  bool allowed = true;
  String? installed;
  int openedSettings = 0;

  @override
  Future<AppBuild> appBuild() async => AppBuild(
    versionName: '1.0.0',
    versionCode: versionCode,
    updateDirectory: dir.path,
  );

  @override
  Future<String> sha256Of(String path) async => digest;

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async => openedSettings++;

  @override
  Future<void> install(String path) async => installed = path;
}
