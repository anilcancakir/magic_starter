import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Pins the shell id a host's own app group has to share with the starter's.
///
/// Magic merges route groups into one go_router `ShellRoute` only when they
/// carry the same `layoutId`. A group with another id, or none, becomes a
/// second shell, and every crossing between the two re-animates the whole
/// layout.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
  });

  test('the app id stays the literal existing hosts already use', () {
    expect(MagicStarterLayoutIds.app, 'app');
  });

  test('the signed-out pages share one guest shell', () {
    for (final String feature in ['teams', 'email_verification', 'handoff']) {
      Config.set('magic_starter.features.$feature', true);
    }

    registerMagicStarterAuthRoutes();
    registerMagicStarterTeamRoutes();

    final guest = MagicRouter.instance.mergedLayouts
        .where((layout) => layout.id == MagicStarterLayoutIds.guest)
        .toList();
    expect(guest, hasLength(1));

    final paths = guest.single.children.map((route) => route.fullPath);
    expect(paths, contains(MagicStarterConfig.loginRoute()));
    expect(paths, contains('/invitations/:token/accept'));
    expect(
      MagicRouter.instance.mergedLayouts.where((layout) => layout.id == null),
      isEmpty,
    );
  });

  test('profile, team and notification groups land in one app layout', () {
    for (final String feature in ['teams', 'notifications']) {
      Config.set('magic_starter.features.$feature', true);
    }

    registerMagicStarterProfileRoutes();
    registerMagicStarterTeamRoutes();
    registerMagicStarterNotificationRoutes();

    // The invitation page is the one team route in the guest card layout,
    // since it is open without a session; every signed-in page shares the app
    // shell.
    final layouts = MagicRouter.instance.mergedLayouts
        .where((layout) => layout.id == MagicStarterLayoutIds.app)
        .toList();
    expect(layouts, hasLength(1));

    final paths = layouts.single.children.map((route) => route.path);
    expect(paths, contains(MagicStarterConfig.settingsHubRoute()));
    expect(paths, contains('${MagicStarterConfig.teamsPrefix()}/create'));
    expect(paths, contains(MagicStarterConfig.notificationsRoute()));
    expect(paths, isNot(contains('/invitations/:token/accept')));
  });
}
