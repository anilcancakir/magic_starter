import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/magic_starter_feedback_controller.dart';
import '../http/controllers/magic_starter_support_controller.dart';
import '../ui/widgets/magic_starter_hide_bottom_nav.dart';
import 'layout_ids.dart';

/// Full path of the "Send feedback" page (`support_feedback`).
String magicStarterSupportFeedbackRoute() =>
    '${MagicStarterConfig.supportRoute()}/feedback';

/// Leaves a support page: the back control of every support screen.
///
/// In a layout with tab branches it returns to the page the reader came from,
/// and goes to [parent] only when there is none, such as after a link. Without
/// branches, with [parent] in the stack it closes the pages above it; else it
/// goes back to the page beneath, and opens [parent] when there is none.
/// [context] is one inside the page.
void magicStarterSupportBack(BuildContext context, String parent) {
  if (MagicShell.maybeOf(context) == null) {
    final GoRouter router = MagicRouter.instance.routerConfig;
    final bool isBeneath = router.canPop();
    if (isBeneath &&
        !_holdsPage(
          router.routerDelegate.currentConfiguration.matches,
          Uri.parse(parent).path,
        )) {
      MagicRoute.back(fallback: parent);
    } else {
      MagicRoute.backTo(parent);
    }

    return;
  }

  MagicRoute.back(fallback: parent);
}

/// Whether [matches], or a layout or a push nested in them, holds the page at
/// [path].
bool _holdsPage(List<RouteMatchBase> matches, String path) => matches.any(
  (RouteMatchBase match) => switch (match) {
    ShellRouteMatch() => _holdsPage(match.matches, path),
    ImperativeRouteMatch() => match.matches.uri.path == path,
    RouteMatch() => match.matchedLocation == path,
    _ => false,
  },
);

/// Resolves a support screen, registering the shared controller first.
///
/// The views resolve their controller with `Magic.find<T>()`, which needs it
/// already in the container, so the put happens here before the view builds.
Widget _supportView(String key) {
  Magic.findOrPut(MagicStarterSupportController.new);
  return MagicStarter.view.make(key);
}

/// Registers the support desk routes provided by Magic Starter plugin.
///
/// Routes are only registered when `magic_starter.features.support` is
/// enabled. When disabled, calling this function is a no-op.
///
/// `/support/new`, `/support/help` and, behind `support_feedback`,
/// `/support/feedback` are registered before `/support/:id` so the literal
/// segment wins over the parameter. Every page is `.stacked()`, the list too:
/// in a layout with tab branches a replaced page opens in the tab that claims
/// its path, which for the desk is the first one, so it has to be pushed to
/// stay in the tab it was opened from. Where a support page goes back to is
/// [magicStarterSupportBack].
///
/// The thread is a chat screen, so its page is wrapped in
/// [MagicStarterHideBottomNav]: the phone's bottom navigation slides away under
/// the composer with the push and comes back with the pop, and stays on the
/// list and the create page. Every support page shares the one app shell, so
/// moving between them never rebuilds the layout.
///
/// The host calls this from its route provider, as it does the other
/// `registerMagicStarter*Routes()`: the profile dropdown shows its Support item
/// whenever the feature is on, and without this call that item leads nowhere.
/// The view keys (`support.index`, `support.create`, `support.thread`,
/// `support.help`, `support.article`, and `support.feedback` behind its flag)
/// have default builders; `MagicStarter.view.register(...)` replaces one.
void registerMagicStarterSupportRoutes() {
  if (!MagicStarterConfig.hasSupportFeatures()) return;

  MagicRoute.group(
    middleware: ['auth'],
    layoutId: MagicStarterLayoutIds.app,
    layout: (child) => MagicStarter.view.makeLayout('layout.app', child: child),
    routes: () {
      MagicRoute.page(
        MagicStarterConfig.supportRoute(),
        () => _supportView('support.index'),
      ).title('magic_starter.titles.support').stacked();

      MagicRoute.page(
        MagicStarterConfig.supportCreateRoute(),
        () => _supportView('support.create'),
      ).title('magic_starter.titles.support_create').stacked();

      MagicRoute.page(
        MagicStarterConfig.supportHelpRoute(),
        () => _supportView('support.help'),
      ).title('magic_starter.titles.support_help').stacked();

      MagicRoute.page(
        MagicStarterConfig.supportArticleRoute(),
        () => _supportView('support.article'),
      ).title('magic_starter.titles.support_article').stacked();

      if (MagicStarterConfig.hasSupportFeedbackFeatures()) {
        MagicRoute.page(magicStarterSupportFeedbackRoute(), () {
          Magic.findOrPut(MagicStarterFeedbackController.new);
          return MagicStarter.view.make('support.feedback');
        }).title('magic_starter.titles.support_feedback').stacked();
      }

      MagicRoute.page(
        MagicStarterConfig.supportThreadRoute(),
        () => MagicStarterHideBottomNav(child: _supportView('support.thread')),
      ).title('magic_starter.titles.support_thread').stacked();
    },
  );
}
