import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The team route registered at [path], with the layout group it sits in.
(RouteDefinition, LayoutDefinition?)? teamRouteAt(String path) {
  for (final RouteDefinition route in MagicRouter.instance.routes) {
    if (route.fullPath == path) return (route, null);
  }
  for (final layout in MagicRouter.instance.mergedLayouts) {
    for (final RouteDefinition route in layout.children) {
      if (route.fullPath == path) return (route, layout);
    }
  }

  return null;
}

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.teams', true);
    Magic.singleton('magic_starter', () => MagicStarterManager());
  });

  tearDown(() {
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('the invitation route', () {
    test('is open to a visitor without a session', () {
      registerMagicStarterTeamRoutes();

      // The create route proves the lookup sees group middleware at all.
      final create = teamRouteAt(MagicStarterConfig.teamCreateRoute());
      expect(create!.$1.middlewares, contains('auth'));

      final invitation = teamRouteAt('/invitations/:token/accept');
      expect(invitation, isNotNull);
      expect(invitation!.$1.middlewares, isNot(contains('auth')));
      expect(invitation.$1.middlewares, isNot(contains('guest')));
      expect(invitation.$1.routeTitle, 'magic_starter.titles.team_invitation');
    });

    test('sits outside the app shell, which needs a session', () {
      registerMagicStarterTeamRoutes();

      final invitation = teamRouteAt('/invitations/:token/accept');
      expect(invitation!.$2?.id, isNot(MagicStarterLayoutIds.app));
    });

    // go_router takes the first match in registration order, and a host's app
    // group often ends in a signed-in not-found catch-all. The invitation has
    // to sit in a shell registered before the app shell, or that catch-all
    // claims the link and its `auth` sends a signed-out invitee to sign-in.
    test('is matched before a catch-all in the host app shell', () {
      registerMagicStarterAuthRoutes();
      registerMagicStarterProfileRoutes();
      registerMagicStarterTeamRoutes();
      MagicRoute.group(
        middleware: ['auth'],
        layoutId: MagicStarterLayoutIds.app,
        layout: (child) => child,
        routes: () {
          MagicRoute.page('/:path(.*)', (String path) => const SizedBox());
        },
      );

      final layouts = MagicRouter.instance.mergedLayouts;
      int slotOf(String path) => layouts.indexWhere(
        (layout) => layout.children.any((route) => route.fullPath == path),
      );

      expect(
        slotOf('/invitations/:token/accept'),
        lessThan(slotOf('/:path(.*)')),
      );
    });
  });
}
