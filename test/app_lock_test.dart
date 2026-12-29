import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/widgets/AppLockGate.dart';
import 'package:onemorecoin/widgets/PinDialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('5.3: khoá khi quay lại app', () {
    late DateTime now;
    late StorageStageProxy storage;

    Future<void> open(WidgetTester tester, {bool pin = true}) async {
      tester.view.physicalSize = const Size(1080, 2280);
      addTearDown(tester.view.reset);
      now = DateTime(2026, 12, 1);
      SharedPreferences.setMockInitialValues({'isLogin': true});
      storage = StorageStageProxy();
      await tester.runAsync(() async {
        await storage.ensureInitialized();
        if (pin) await storage.savePin('', '123456');
      });
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: storage,
        child: AppLockGate(
          now: () => now,
          builder: (context, lock) => MaterialApp(
            builder: lock,
            locale: const Locale('vi'),
            supportedLocales: const [Locale('vi'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(
                              body: TextField(key: Key('form'))))),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('form')), 'đang nhập dở');
    }

    Future<void> leaveFor(WidgetTester tester, int seconds) async {
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      now = now.add(Duration(seconds: seconds));
      for (final s in const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String pin) async {
      for (final c in pin.split('')) {
        await tester.tap(find.descendant(
            of: find.byType(PinDialog), matching: find.text(c)));
        await tester.pump();
      }
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
    }

    testWidgets('khoá, chặn Back, sai PIN không mở, đúng PIN giữ nguyên form',
        (tester) async {
      await open(tester);
      await leaveFor(tester, 60);
      expect(find.byType(PinDialog), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form')), findsOneWidget);

      await type(tester, '111111');
      expect(find.byType(PinDialog), findsOneWidget);
      await type(tester, '123456');
      expect(find.byType(PinDialog), findsNothing);
      expect(find.text('đang nhập dở'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form')), findsNothing);
    });

    testWidgets(
        'rời app ngắn, không có PIN, hoặc đang hỏi PIN: không khoá thêm',
        (tester) async {
      await open(tester);
      await leaveFor(tester, 10);
      expect(find.byType(PinDialog), findsNothing);
      storage.awaitingPin = true;
      await leaveFor(tester, 60);
      expect(find.byType(PinDialog), findsNothing);
      storage.awaitingPin = false;
      await tester.runAsync(() => storage.removePin(''));
      await leaveFor(tester, 60);
      expect(find.byType(PinDialog), findsNothing);
    });
  });
}
