import 'package:flutter/widgets.dart';

import 'update_platform.dart';
import 'update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  needsPermission,
  failed,
}

/// The state of the in-app update, shared by the banner and Settings.
class UpdateController extends ChangeNotifier {
  UpdateController(this._service, this._platform);

  final UpdateService _service;
  final UpdatePlatform _platform;

  UpdatePhase get phase => _phase;
  UpdatePhase _phase = UpdatePhase.idle;

  /// The newer release, once one is found.
  UpdateManifest? get manifest => _manifest;
  UpdateManifest? _manifest;

  /// The installed version, once known.
  String? get versionName => _versionName;
  String? _versionName;

  /// Why the last check or download failed.
  String? get message => _message;
  String? _message;

  double get progress => _progress;
  double _progress = 0;

  bool get _busy =>
      _phase == UpdatePhase.checking || _phase == UpdatePhase.downloading;

  /// The quiet daily check. A failure here is never shown.
  Future<void> checkOnLaunch() => _check(manual: false);

  /// The check the reader asked for, which always reports its outcome.
  Future<void> checkNow() => _check(manual: true);

  Future<void> _check({required bool manual}) async {
    if (_busy) return;
    _set(UpdatePhase.checking);
    try {
      _versionName = (await _platform.appBuild()).versionName;
      _manifest = await _service.check(force: manual);
      _set(
        _manifest != null
            ? UpdatePhase.available
            : manual
            ? UpdatePhase.upToDate
            : UpdatePhase.idle,
      );
    } on Exception catch (error) {
      if (manual) {
        _fail(error);
      } else {
        _set(UpdatePhase.idle);
      }
    }
  }

  /// Downloads the update and opens the system installer. When Android has not
  /// yet allowed installs, the first tap says so and the next opens the switch.
  Future<void> update() async {
    final manifest = _manifest;
    if (manifest == null || _busy) return;
    final asked = _phase == UpdatePhase.needsPermission;
    try {
      _progress = 0;
      _set(UpdatePhase.downloading);
      final apk = await _service.download(
        manifest,
        onProgress: (fraction) {
          // One rebuild per percent, not per network packet.
          if ((fraction * 100).floor() == (_progress * 100).floor()) return;
          _progress = fraction;
          notifyListeners();
        },
      );
      if (!await _platform.canInstall()) {
        _set(UpdatePhase.needsPermission);
        if (asked) await _platform.openInstallSettings();
        return;
      }
      await _platform.install(apk.path);
      // The reader may still cancel the system prompt, so keep offering it.
      _set(UpdatePhase.available);
    } on Exception catch (error) {
      _fail(error);
    }
  }

  void _fail(Exception error) {
    _message = error is UpdateException
        ? error.message
        : 'Something went wrong. Try again.';
    _set(UpdatePhase.failed);
  }

  void _set(UpdatePhase phase) {
    _phase = phase;
    notifyListeners();
  }
}

/// Makes the [UpdateController] available where updating is supported.
class UpdateScope extends InheritedNotifier<UpdateController> {
  const UpdateScope({
    super.key,
    required UpdateController updates,
    required super.child,
  }) : super(notifier: updates);

  static UpdateController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}
