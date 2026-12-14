import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/core/update/update_banner.dart';
import 'package:shelf/core/update/update_controller.dart';
import 'package:shelf/core/update/update_service.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';

import '../../test_state.dart';
import 'fake_update_platform.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('shelf-banner'));
  tearDown(() => dir.deleteSync(recursive: true));

  UpdateController controller(int versionCode) {
    final platform = FakeUpdatePlatform(dir);
    return UpdateController(
      UpdateService(
        client: MockClient(
          (_) async =>
              http.Response(manifestJson(versionCode: versionCode), 200),
        ),
        platform: platform,
      ),
      platform,
    );
  }

  Widget host(UpdateController? updates) {
    const app = Scaffold(body: UpdateBanner());
    return MaterialApp(
      theme: AppTheme.light,
      home: updates == null ? app : UpdateScope(updates: updates, child: app),
    );
  }

  testWidgets('shows nothing without an update controller', (tester) async {
    await tester.pumpWidget(host(null));
    expect(find.textContaining('available'), findsNothing);
  });

  testWidgets('announces a new version', (tester) async {
    final updates = controller(2);
    await tester.runAsync(updates.checkNow);
    await tester.pumpWidget(host(updates));
    expect(find.text('Shelf 1.0.1 is available'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('stays hidden when up to date', (tester) async {
    final updates = controller(1);
    await tester.runAsync(updates.checkNow);
    await tester.pumpWidget(host(updates));
    expect(find.textContaining('available'), findsNothing);
  });

  testWidgets('does not overflow at 200% text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final updates = controller(2);
    await tester.runAsync(updates.checkNow);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: host(updates),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings checks on demand and shows the version', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final updates = controller(1);
    await tester.pumpWidget(
      UpdateScope(
        updates: updates,
        child: ShelfScope(
          state: testMocks(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Check for updates'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Check for updates'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('Up to date'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
  });
}
