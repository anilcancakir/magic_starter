import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/suspension_gate.dart';
import 'package:material_ui/material_ui.dart';

/// The package's own English copy, so a key the view uses that the stub lacks
/// renders raw and fails here.
class _ShippedLoader implements TranslationLoader {
  const _ShippedLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final raw = File('${Directory.current.path}/assets/stubs/install/en.stub')
        .readAsStringSync();

    return _flatten(jsonDecode(raw) as Map<String, dynamic>);
  }

  static Map<String, dynamic> _flatten(
    Map<String, dynamic> json, [
    String prefix = '',
  ]) {
    return <String, dynamic>{
      for (final MapEntry<String, dynamic> entry in json.entries)
        if (entry.value case final Map<String, dynamic> nested)
          ..._flatten(nested, '$prefix${entry.key}.')
        else
          '$prefix${entry.key}': entry.value,
    };
  }
}

class _FakeLaunchAdapter implements LaunchAdapter {
  final List<String> opened = <String>[];
  bool answer = true;

  @override
  Future<bool> launch(
    Uri url, {
    LaunchMode mode = LaunchMode.externalApplication,
    String? webOnlyWindowName,
  }) async {
    opened.add('$url');

    return answer;
  }

  @override
  Future<bool> canLaunch(Uri url) async => answer;
}

const String _appeal = 'Appeal';
const String _check = 'Check again';
const String _delete = 'Delete Account';
const String _subscription = 'Manage subscription';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeLaunchAdapter launcher;
  late FakeAuthManager auth;
  late MagicStarterAuthUser? Function() server;

  MagicStarterAuthUser account({
    Map<String, dynamic>? suspension,
    bool guest = false,
  }) => MagicStarterAuthUser.fromMap(<String, dynamic>{
    'id': 1,
    if (guest) 'is_guest': true,
    'suspension': ?suspension,
  });

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Kernel.flush();
    SuspensionGate.resetForTesting();
    Log.fake();
    Vault.fake();
    Http.fake();
    launcher = _FakeLaunchAdapter();
    Magic.singleton('launch', () => LaunchService(adapter: launcher));
    Config.set('magic_starter.features.suspensions', true);
    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    SuspensionGate.resetForTesting();
    for (final String key in <String>[
      'magic_starter.features.suspensions',
      'magic_starter.features.billing',
      'magic_starter.routes.account_deletion',
      'magic_starter.suspension.open_paths',
    ]) {
      Config.set(key, null);
    }
    Http.unfake();
    Vault.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    Kernel.flush();
    MagicApp.reset();
    Magic.flush();
  });

  /// Boots the starter with an account the server suspended.
  Future<void> show(
    WidgetTester tester, {
    String message = 'Your account is suspended for sending spam.',
    String? until,
    String? appealUrl,
    bool guest = false,
    bool hasBillingPage = false,
    Size size = const Size(390, 1200),
    double textScale = 1,
    Locale? locale,
    DateTime Function(DateTime at)? timeZone,
  }) async {
    final Map<String, dynamic> suspension = <String, dynamic>{
      'reason': 'spam',
      'message': message,
      'until': until,
      'appeal_url': appealUrl,
    };
    auth = Auth.fake(
      user: account(suspension: suspension, guest: guest),
    );
    server = () => account(suspension: suspension, guest: guest);
    auth.refreshUserUsing(() => server());

    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
    if (timeZone != null) MagicStarter.useTimeZone(timeZone);
    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.page('/auth/login', () => const Text('login'));
    MagicRoute.page('/goodbye', () => const Text('goodbye'));
    if (hasBillingPage) {
      MagicRoute.page(
        MagicStarterConfig.billingRoute(),
        () => const Text('billing'),
      );
    }

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      WindTheme(
        data: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
        child: MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    MagicStarterSuspension.resetForTesting();
  }

  testWidgets('says why and that there is no end, with no appeal to make', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Account suspended'), findsOneWidget);
    expect(
      find.text('Your account is suspended for sending spam.'),
      findsOneWidget,
    );
    expect(find.text('This suspension has no end date.'), findsOneWidget);
    expect(find.text(_appeal), findsNothing);
    await finish(tester);
  });

  testWidgets('names the end in the zone the app resolves', (tester) async {
    await show(
      tester,
      until: '2090-02-01T08:30:00Z',
      timeZone: (DateTime at) => at.add(const Duration(hours: 2)),
    );

    final String end = Jiffy.parseFromDateTime(DateTime.utc(2090, 2, 1, 10, 30))
        .yMMMMdjm;
    expect(find.textContaining(end), findsOneWidget);
    await finish(tester);
  });

  testWidgets('names the end in the time zone of the device', (tester) async {
    await show(tester, until: '2090-02-01T08:30:00Z');

    final String end = Jiffy.parseFromDateTime(
      DateTime.utc(2090, 2, 1, 8, 30).toLocal(),
    ).yMMMMdjm;
    expect(end, contains('2090'));
    expect(find.textContaining(end), findsOneWidget);
    expect(find.text('This suspension has no end date.'), findsNothing);
    await finish(tester);
  });

  testWidgets('says a sentence of its own when the server sent none', (
    tester,
  ) async {
    await show(tester, message: '');

    expect(find.text('Your account is suspended.'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('opens the appeal, and says when it does not open', (
    tester,
  ) async {
    await show(tester, appealUrl: 'https://example.com/appeal');
    launcher.answer = false;
    await tap(tester, _appeal);
    expect(find.textContaining('could not be opened'), findsOneWidget);

    launcher.answer = true;
    await tap(tester, _appeal);
    expect(launcher.opened, <String>[
      'https://example.com/appeal',
      'https://example.com/appeal',
    ]);
    expect(find.textContaining('could not be opened'), findsNothing);
    await finish(tester);
  });

  group('Check again', () {
    testWidgets('says so while still suspended, though the read changed the '
        'user', (tester) async {
      await show(tester);
      Finder button() => find.widgetWithText(MSButton, _check);

      await tester.tap(find.text(_check));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Your account is still suspended.'), findsOneWidget);
      expect(tester.widget<MSButton>(button()).isLoading, isFalse);
      await finish(tester);
    });

    testWidgets('says so when the server did not answer', (tester) async {
      await show(tester);
      server = () => null;
      await tap(tester, _check);

      expect(find.textContaining('could not check'), findsOneWidget);
      expect(find.text('Your account is still suspended.'), findsNothing);
      await finish(tester);
    });

    testWidgets('leaves once the suspension is lifted', (tester) async {
      await show(tester);
      server = account;
      await tap(tester, _check);

      expect(find.text('home'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Delete account', () {
    testWidgets('asks on the page itself without a page of the app', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, _delete);

      expect(find.text('Delete now, permanently'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('opens the page of the app, and back returns', (tester) async {
      Config.set('magic_starter.routes.account_deletion', '/goodbye');
      await show(tester);
      await tap(tester, _delete);
      expect(find.text('goodbye'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_delete), findsOneWidget);
      await finish(tester);
    });

    testWidgets('is not offered when its page is closed', (tester) async {
      Config.set('magic_starter.routes.account_deletion', '/goodbye');
      Config.set('magic_starter.suspension.open_paths', <String>['/other']);
      await show(tester);

      expect(find.text(_delete), findsNothing);
      await finish(tester);
    });

    testWidgets('is not offered to a guest', (tester) async {
      await show(tester, guest: true);

      expect(find.text(_delete), findsNothing);
      await finish(tester);
    });
  });

  group('Manage subscription', () {
    testWidgets('opens the billing page, and back returns', (tester) async {
      Config.set('magic_starter.features.billing', true);
      await show(tester, hasBillingPage: true);
      await tap(tester, _subscription);
      expect(find.text('billing'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_subscription), findsOneWidget);
      await finish(tester);
    });

    testWidgets('needs the feature', (tester) async {
      await show(tester, hasBillingPage: true);
      expect(find.text(_subscription), findsNothing);
      await finish(tester);
    });

    testWidgets('needs the page', (tester) async {
      Config.set('magic_starter.features.billing', true);
      await show(tester);
      expect(find.text(_subscription), findsNothing);
      await finish(tester);
    });

    testWidgets('needs the page to be open', (tester) async {
      Config.set('magic_starter.features.billing', true);
      Config.set('magic_starter.suspension.open_paths', <String>[]);
      await show(tester, hasBillingPage: true);
      expect(find.text(_subscription), findsNothing);
      await finish(tester);
    });
  });

  testWidgets('signs out to the login page', (tester) async {
    await show(tester);
    await tap(tester, trans('auth.logout'));

    auth.assertLoggedOut();
    expect(find.text('login'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('fits 320 px at 200% text, with a header and live lines', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    Config.set('magic_starter.features.billing', true);
    await show(
      tester,
      until: '2090-02-01T08:30:00Z',
      appealUrl: 'https://example.com/appeal',
      hasBillingPage: true,
      size: const Size(320, 568),
      textScale: 2,
    );
    launcher.answer = false;
    await tap(tester, _appeal);
    await tap(tester, _check);
    expect(tester.takeException(), isNull);

    for (final Element text in find.byType(RichText).evaluate()) {
      final Rect box = tester.getRect(find.byWidget(text.widget));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(320));
    }
    expect(
      tester.getSemantics(find.text('Account suspended')),
      isSemantics(isHeader: true),
    );
    for (final Finder line in <Finder>[
      find.textContaining('could not be opened'),
      find.text('Your account is still suspended.'),
    ]) {
      expect(tester.getSemantics(line), isSemantics(isLiveRegion: true));
    }

    semantics.dispose();
    await finish(tester);
  });
}
