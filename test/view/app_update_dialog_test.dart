import 'package:book/common/app_colors.dart';
import 'package:book/entity/app_release.dart';
import 'package:book/widgets/app_update_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final forceUpdate in [false, true]) {
    testWidgets('update dialog respects forceUpdate=$forceUpdate', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final theme = buildWeReadTheme(dark: forceUpdate);
      final release = AppRelease(
        versionName: '1.0.4',
        changelog: List.filled(24, '优化阅读体验。').join('\n'),
        downloadUrl: 'https://example.invalid/update.apk',
        forceUpdate: forceUpdate,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => AppUpdateDialog(
                    release: release,
                    currentVersion: '1.0.3+2005',
                  ),
                ),
                child: const Text('检查更新'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('检查更新'));
      await tester.pumpAndSettle();
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('1.0.4'), findsOneWidget);
      expect(find.text('当前版本 1.0.3+2005'), findsOneWidget);
      final update = find.widgetWithText(FilledButton, '立即更新');
      expect(update.hitTestable(), findsOneWidget);
      expect(tester.getSize(update).height, greaterThanOrEqualTo(44));
      final scroll = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      );
      await tester.drag(scroll, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(scroll).position.pixels,
        greaterThan(0),
      );
      expect(update.hitTestable(), findsOneWidget);

      final later = find.text('稍后再说');
      if (forceUpdate) {
        expect(later, findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(AppUpdateDialog), findsOneWidget);
      } else {
        expect(later.hitTestable(), findsOneWidget);
        await tester.tap(later);
        await tester.pumpAndSettle();
        expect(find.byType(AppUpdateDialog), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
