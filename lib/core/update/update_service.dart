import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'update_platform.dart';

/// A failed check or download, worded for the reader.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The `latest.json` published with each release by `tool/release.sh`.
class UpdateManifest {
  const UpdateManifest._({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    required this.source,
  });

  factory UpdateManifest.parse(String source) {
    const invalid = UpdateException('The update information is not readable.');
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw invalid;
    }
    if (json case {
      'versionName': final String versionName,
      'versionCode': final int versionCode,
      'apkUrl': final String apkUrl,
      'sha256': final String sha256,
    }) {
      final url = Uri.tryParse(apkUrl);
      if (url != null &&
          url.scheme == 'https' &&
          RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
        return UpdateManifest._(
          versionName: versionName,
          versionCode: versionCode,
          apkUrl: url,
          sha256: sha256,
          source: source,
        );
      }
    }
    throw invalid;
  }

  final String versionName;
  final int versionCode;
  final Uri apkUrl;
  final String sha256;

  /// The text this was parsed from, kept so a found update can be remembered.
  final String source;
}

/// Finds and downloads new releases. Nothing about the reader is sent: both
/// requests are plain downloads of public files.
class UpdateService {
  UpdateService({
    required this._client,
    required this._platform,
    this._now = DateTime.now,
  });

  static final Uri manifestUrl = Uri.parse(
    'https://github.com/bharathselvas/shelf'
    '/releases/latest/download/latest.json',
  );

  static const _interval = Duration(hours: 24);
  static const _timeout = Duration(seconds: 20);

  final http.Client _client;
  final UpdatePlatform _platform;
  final DateTime Function() _now;

  /// The release newer than this build, or `null` when there is none.
  ///
  /// Unless [force] is set, the network is asked at most once a day and the
  /// previous answer is reused in between.
  Future<UpdateManifest?> check({bool force = false}) async {
    final build = await _platform.appBuild();
    final memory = File('${build.updateDirectory}/last_check.json');
    if (!force) {
      final remembered = await _remembered(memory);
      if (remembered != null) return _newer(remembered.manifest, build);
    }

    final http.Response response;
    try {
      response = await _client.get(manifestUrl).timeout(_timeout);
    } on Exception {
      throw const UpdateException('Check your connection and try again.');
    }
    // No release has been published yet, so there is nothing newer.
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw const UpdateException("Couldn't reach GitHub. Try again later.");
    }
    final manifest = UpdateManifest.parse(response.body);

    await memory.parent.create(recursive: true);
    await memory.writeAsString(
      jsonEncode({
        'checkedAt': _now().toIso8601String(),
        'manifest': manifest.source,
      }),
    );
    final update = _newer(manifest, build);
    if (update == null) await _removeApks(memory.parent);
    return update;
  }

  /// The APK for [manifest], downloaded and matched against its checksum.
  Future<File> download(
    UpdateManifest manifest, {
    void Function(double fraction)? onProgress,
  }) async {
    final build = await _platform.appBuild();
    final directory = Directory(build.updateDirectory);
    final file = File('${directory.path}/shelf-${manifest.versionCode}.apk');
    if (await file.exists() && await _matches(file, manifest)) return file;

    await directory.create(recursive: true);
    await _removeApks(directory);
    try {
      final response = await _client
          .send(http.Request('GET', manifest.apkUrl))
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw const UpdateException('The download is not available.');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream.timeout(_timeout)) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
    } on UpdateException {
      rethrow;
    } on Exception {
      await _removeApks(directory);
      throw const UpdateException('The download stopped. Try again.');
    }
    if (!await _matches(file, manifest)) {
      await file.delete();
      throw const UpdateException('The download was damaged. Try again.');
    }
    return file;
  }

  Future<bool> _matches(File file, UpdateManifest manifest) async =>
      await _platform.sha256Of(file.path) == manifest.sha256;

  UpdateManifest? _newer(UpdateManifest manifest, AppBuild build) =>
      manifest.versionCode > build.versionCode ? manifest : null;

  /// The answer from the last day, if it is still readable.
  Future<({UpdateManifest manifest})?> _remembered(File memory) async {
    try {
      final json = jsonDecode(await memory.readAsString());
      if (json case {
        'checkedAt': final String at,
        'manifest': final String source,
      }) {
        final age = _now().difference(DateTime.parse(at));
        // A negative age means the clock moved back: ask again.
        if (age.isNegative || age >= _interval) return null;
        return (manifest: UpdateManifest.parse(source));
      }
    } on Exception {
      // Missing or damaged: ask the network.
    }
    return null;
  }

  Future<void> _removeApks(Directory directory) async {
    if (!await directory.exists()) return;
    await for (final entry in directory.list()) {
      if (entry is File && entry.path.endsWith('.apk')) await entry.delete();
    }
  }
}
