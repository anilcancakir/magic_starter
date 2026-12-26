import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The confirmation a catalogue of each language holds.
const Map<String, String> _updated = <String, String>{
  'en': 'Profile updated',
  'tr': 'Profil güncellendi',
};

/// Serves [_updated] by language. [gates] holds a language's load until its
/// completer completes, [failing] makes it throw.
class _CatalogueLoader implements TranslationLoader {
  final Map<String, Completer<void>> gates = <String, Completer<void>>{};
  final Set<String> failing = <String>{};

  @override
  Future<Map<String, dynamic>> load(Locale locale) async {
    await gates[locale.languageCode]?.future;
    if (failing.contains(locale.languageCode)) {
      throw StateError('no catalogue for ${locale.languageCode}');
    }

    return <String, dynamic>{'profile.updated': _updated[locale.languageCode]};
  }
}

/// Answers every request with an accepted save, once [gate] completes when one
/// is set.
class _SavingNetworkDriver extends FakeNetworkDriver {
  Completer<void>? gate;
  int statusCode = 200;

  @override
  Future<MagicResponse> put(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async {
    await gate?.future;

    return MagicResponse(data: <String, dynamic>{}, statusCode: statusCode);
  }
}

/// Counts how often the app under `MagicApplication` was mounted.
class _MountCounter extends StatefulWidget {
  const _MountCounter({required this.onMount, required this.child});

  final VoidCallback onMount;

  final Widget child;

  @override
  State<_MountCounter> createState() => _MountCounterState();
}

class _MountCounterState extends State<_MountCounter> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Viewer extends Model with Authenticatable {
  @override
  String get table => 'users';

  @override
  String get resource => 'users';

  @override
  List<String> get fillable => ['id'];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CatalogueLoader loader;
  late _SavingNetworkDriver network;
  late MagicStarterProfileController controller;
  late int mounts;

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    MagicViewRegistry.instance.reset();

    loader = _CatalogueLoader();
    Translator.instance.setLoader(loader);
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', MagicStarterManager.new);
    network = _SavingNetworkDriver();
    Magic.singleton('network', () => network);
    Auth.fake(user: _Viewer()..fill({'id': 1}));
    controller = MagicStarterProfileController();
    mounts = 0;
  });

  tearDown(() {
    controller.dispose();
    Auth.unfake();
    MagicViewRegistry.instance.reset();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await Translator.instance.setLocale(const Locale('en'));
    MagicRoute.page('/', () => const SizedBox.shrink());
    await tester.pumpWidget(
      MagicApplication(
        title: 'test',
        builder: (_, child) =>
            _MountCounter(onMount: () => mounts++, child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Every message toasted from now on, one entry per toast.
  List<String> recordToasts() {
    final List<String> toasts = <String>[];
    MagicViewRegistry.instance.setToastBuilder((String message) {
      toasts.add(message);

      return Text(message);
    });

    return toasts;
  }

  Future<bool> save({String? language}) => controller.doUpdateProfile(
    name: 'Alice',
    email: 'alice@example.com',
    language: language,
  );

  /// Lets the toast that is on screen run out its time.
  Future<void> expireToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  for (final (String name, String? language) in <(String, String?)>[
    ('no language', null),
    ('the language already current', 'en'),
  ]) {
    testWidgets('a save with $name toasts at once', (tester) async {
      await pumpApp(tester);
      final List<String> toasts = recordToasts();

      expect(await save(language: language), isTrue);

      expect(toasts, <String>['Profile updated']);
      await expireToast(tester);
      expect(mounts, 1);
    });
  }

  testWidgets('a save that changes the language toasts in the new one, and '
      'the toast outlives the reload', (tester) async {
    await pumpApp(tester);

    expect(await save(language: 'tr'), isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(mounts, 2);
    expect(find.text('Profil güncellendi'), findsOneWidget);
    expect(find.text('Profile updated'), findsNothing);
    await expireToast(tester);
  });

  testWidgets('a second save while the first switch runs toasts once per save, '
      'in the language that holds', (tester) async {
    await pumpApp(tester);
    final List<String> toasts = recordToasts();
    final Completer<void> gate = loader.gates['tr'] = Completer<void>();

    await save(language: 'tr');
    await tester.pump();
    await save(language: 'en');
    await tester.pump();
    expect(toasts, isEmpty);

    gate.complete();
    await tester.pumpAndSettle();

    expect(Lang.current.languageCode, 'en');
    expect(toasts, <String>['Profile updated', 'Profile updated']);
    await expireToast(tester);
  });

  testWidgets('a catalogue that fails to load toasts in the language that '
      'stayed', (tester) async {
    await pumpApp(tester);
    final List<String> toasts = recordToasts();
    loader.failing.add('tr');

    await save(language: 'tr');
    await tester.pumpAndSettle();

    expect(Lang.current.languageCode, 'en');
    expect(toasts, <String>['Profile updated']);
    await expireToast(tester);
  });

  testWidgets('a sign-out before the switch shows nothing', (tester) async {
    await pumpApp(tester);
    final List<String> toasts = recordToasts();
    final Completer<void> gate = loader.gates['tr'] = Completer<void>();

    await save(language: 'tr');
    await tester.pump();
    await Auth.logout();
    gate.complete();
    await tester.pumpAndSettle();

    expect(toasts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('a refused save with no auth bound ends as a refusal', () async {
    Auth.unfake();
    network.statusCode = 422;

    expect(await save(), isFalse);
    expect(controller.isLoading, isFalse);
  });

  testWidgets('a sign-out while the save is on its way shows nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    final List<String> toasts = recordToasts();
    final Completer<void> gate = network.gate = Completer<void>();

    final Future<bool> saving = save(language: 'tr');
    await Auth.logout();
    gate.complete();
    await saving;
    await tester.pumpAndSettle();

    expect(toasts, isEmpty);
  });

  testWidgets('a container flushed before the switch throws nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    final Completer<void> gate = loader.gates['tr'] = Completer<void>();

    await save(language: 'tr');
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    Magic.flush();
    gate.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('an app torn down before the switch shows nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    final List<String> toasts = recordToasts();
    final Completer<void> gate = loader.gates['tr'] = Completer<void>();

    await save(language: 'tr');
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    gate.complete();
    await tester.pumpAndSettle();

    expect(toasts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pendingLocaleSwitch is null when idle and completes once the '
      'switch is done', (tester) async {
    await pumpApp(tester);
    final MagicStarterManager manager = MagicStarter.manager;
    expect(manager.pendingLocaleSwitch, isNull);

    manager.applyLocale('tr');
    var done = false;
    unawaited(manager.pendingLocaleSwitch!.then((_) => done = true));
    expect(done, isFalse);
    await tester.pumpAndSettle();

    expect(done, isTrue);
    expect(manager.pendingLocaleSwitch, isNull);
  });

  testWidgets('a switch dropped by reset() does not complete the next one', (
    tester,
  ) async {
    await pumpApp(tester);
    final MagicStarterManager manager = MagicStarter.manager;
    final Completer<void> dropped = loader.gates['tr'] = Completer<void>();
    final Completer<void> next = loader.gates['de'] = Completer<void>();
    manager.applyLocale('tr');
    await tester.pump();

    manager.reset();
    manager.applyLocale('de');
    var done = false;
    unawaited(manager.pendingLocaleSwitch!.then((_) => done = true));
    await tester.pump();
    dropped.complete();
    await tester.pumpAndSettle();

    expect(done, isFalse);
    expect(manager.pendingLocaleSwitch, isNotNull);

    next.complete();
    await tester.pumpAndSettle();
    expect(done, isTrue);
  });

  testWidgets('reset() completes a waiter of pendingLocaleSwitch', (
    tester,
  ) async {
    await pumpApp(tester);
    final MagicStarterManager manager = MagicStarter.manager;
    manager.applyLocale('tr');
    var done = false;
    unawaited(manager.pendingLocaleSwitch!.then((_) => done = true));

    manager.reset();
    await tester.pumpAndSettle();

    expect(done, isTrue);
    expect(manager.pendingLocaleSwitch, isNull);
  });
}
