import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pholders_app/core/network/api_client.dart';
import 'package:pholders_app/core/notifications/web_push_service.dart';
import 'package:pholders_app/core/auth/token_storage.dart';
import 'package:pholders_app/shared/widgets/push_permission_prompt.dart';

class _NoSession implements TokenStorage {
  const _NoSession();
  @override
  dynamic noSuchMethod(Invocation invocation) => Future.value(null);
}

/// The browser, as far as the prompt can tell: whether it would ask, and
/// what the user answers when it does.
class _Push extends WebPushService {
  _Push({this.ask = true, this.answer = WebPushStatus.on})
      : super(ApiClient(tokenStorage: const _NoSession()));

  final bool ask;
  final WebPushStatus answer;
  int enables = 0;
  int snoozes = 0;

  @override
  Future<bool> shouldAsk({DateTime? now}) async => ask;

  @override
  Future<WebPushStatus> enable() async {
    enables++;
    return answer;
  }

  @override
  void snoozePrompt({DateTime? now}) => snoozes++;
}

Future<void> _show(WidgetTester tester, _Push push) async {
  await tester.pumpWidget(MaterialApp(
    home: PushPermissionPrompt(
      push: push,
      child: const Scaffold(body: Text('Dashboard')),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get _prompt => find.byKey(const ValueKey('push-prompt'));

void main() {
  testWidgets('a pharmacy is asked just after signing in', (tester) async {
    final push = _Push()
      ..useRole('pharmacy')
      ..markSignedIn();
    await _show(tester, push);
    expect(_prompt, findsOneWidget);
    expect(find.text('Turn on browser notifications?'), findsOneWidget);
    expect(find.textContaining('new orders, claim requests'), findsOneWidget);
  });

  testWidgets('Allow asks the browser and says it worked', (tester) async {
    final push = _Push()
      ..useRole('pharmacy')
      ..markSignedIn();
    await _show(tester, push);
    await tester.tap(find.byKey(const ValueKey('push-prompt-allow')));
    await tester.pumpAndSettle();
    expect(push.enables, 1);
    expect(_prompt, findsNothing);
    expect(find.text('Browser notifications are on'), findsOneWidget);
    expect(push.snoozes, 0);
  });

  testWidgets('a block in the browser is explained', (tester) async {
    final push = _Push(answer: WebPushStatus.blocked)..markSignedIn();
    await _show(tester, push);
    await tester.tap(find.byKey(const ValueKey('push-prompt-allow')));
    await tester.pumpAndSettle();
    expect(find.textContaining("browser's site settings"), findsOneWidget);
  });

  testWidgets('Not now closes it and waits before asking again',
      (tester) async {
    final push = _Push()..markSignedIn();
    await _show(tester, push);
    await tester.tap(find.byKey(const ValueKey('push-prompt-later')));
    await tester.pumpAndSettle();
    expect(_prompt, findsNothing);
    expect(push.enables, 0);
    expect(push.snoozes, 1);
  });

  testWidgets('a doctor is told about their own notifications',
      (tester) async {
    final push = _Push()
      ..useRole('doctor')
      ..markSignedIn();
    await _show(tester, push);
    expect(find.textContaining('prescription claims, appointments'),
        findsOneWidget);
  });

  testWidgets('reopening the app on a saved session does not ask',
      (tester) async {
    await _show(tester, _Push());
    expect(_prompt, findsNothing);
  });

  testWidgets('a browser that was already asked is not asked again',
      (tester) async {
    await _show(tester, _Push(ask: false)..markSignedIn());
    expect(_prompt, findsNothing);
  });

  testWidgets('it asks once per sign-in', (tester) async {
    final push = _Push()..markSignedIn();
    await _show(tester, push);
    await tester.tap(find.byKey(const ValueKey('push-prompt-later')));
    await tester.pumpAndSettle();
    // The shell is built again, as on moving between pages.
    await tester.pumpWidget(const SizedBox());
    await _show(tester, push);
    expect(_prompt, findsNothing);
  });
}
