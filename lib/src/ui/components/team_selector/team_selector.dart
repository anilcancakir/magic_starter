import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_team_controller.dart';
import '../../../models/magic_starter_team.dart';
import '../../../magic_starter_manager.dart';
import '../../../support/announce_refusal.dart';
import '../../../support/control_name.dart';
import '../../../support/refusal_message.dart';
import '../../theme/magic_starter_tokens.dart';

/// Team selector widget.
///
/// Displays the current team initial and allows switching between teams via a
/// [WPopover] dropdown. Uses the team resolver registered via
/// `MagicStarter.useTeamResolver()`: teamResolver callbacks, team list
/// rendering, settings/create links.
///
/// ### Example
/// ```dart
/// const MSTeamSelector()
/// // or compact (icon-only) mode:
/// const MSTeamSelector(compact: true)
/// ```
class MSTeamSelector extends StatelessWidget {
  static const _iconCollapse = Icons.unfold_less;
  static const _iconExpand = Icons.unfold_more;

  /// When `true`, hides the team name label and expand icon (icon-only mode).
  final bool compact;

  /// Whether the list opens with the `teams.team` heading above the teams.
  final bool showHeading;

  /// Appended to the trigger after its own classes (`mx-3 p-2 rounded-lg` and
  /// the navigation theme's hover), so a host lines it up with the rows around
  /// it: `'mx-0'`.
  final String? triggerClassName;

  const MSTeamSelector({
    super.key,
    this.compact = false,
    this.showHeading = true,
    this.triggerClassName,
  });

  @override
  Widget build(BuildContext context) {
    final resolver = MagicStarter.teamResolver;
    if (resolver == null) return const SizedBox.shrink();

    final currentTeam = resolver.currentTeam();
    final allTeams = resolver.allTeams();

    if (allTeams.isEmpty) return const SizedBox.shrink();

    final dropdownTheme = MagicStarter.dropdownTheme;
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );

    // The theme comes after the stock radius and shadow, so a host replaces
    // them. `overflow-hidden` is not a theme field: a hovered row fills its full
    // width, and without the clip its square corners paint over the panel's
    // rounded ones.
    return WPopover(
      alignment: PopoverAlignment.bottomCenter,
      className:
          '''
        w-58 rounded-xl shadow-xl
        ${dropdownTheme.panelClassName}
        overflow-hidden
      ''',
      triggerBuilder: (context, isOpen, isHovering) => _nameCompact(
        currentTeam,
        WDiv(
          className:
              'flex flex-row items-center gap-2 mx-3 p-2 rounded-lg ${MagicStarter.navigationTheme.hoverItemClassName} ${triggerClassName ?? ''}',
          children: [
            WDiv(
              className: 'w-8 h-8 rounded-lg bg-primary/10 dark:bg-primary/10 flex items-center justify-center',
              child: WText(
                (currentTeam?.name ?? '?')[0].toUpperCase(),
                className: 'text-sm font-bold $brand',
              ),
            ),
            if (!compact) ...[
              Expanded(
                child: WText(
                  currentTeam?.name ?? trans('teams.select_team'),
                  className:
                      'text-sm font-medium ${dropdownTheme.textClassName} truncate',
                ),
              ),
              WIcon(
                isOpen ? _iconCollapse : _iconExpand,
                className: '${dropdownTheme.mutedTextClassName} text-lg',
              ),
            ],
          ],
        ),
      ),
      contentBuilder: (context, close) =>
          _buildTeamList(allTeams, currentTeam, resolver, close, brand),
    );
  }

  /// Names the compact trigger, which draws the team's initial and nothing
  /// else, so the popover's button node had only a letter to announce.
  ///
  /// The team's name rides as the node's value; the labelled trigger reads
  /// its own text and is returned as it is.
  Widget _nameCompact(MagicStarterTeam? currentTeam, Widget trigger) {
    if (!compact) return trigger;

    return Semantics(
      label: magicStarterControlName('nav.team_menu', 'Team menu'),
      value: currentTeam?.name,
      excludeSemantics: true,
      child: trigger,
    );
  }

  /// Switches through the host's `onSwitch` and says why when the starter's
  /// own switch was refused.
  ///
  /// `onSwitch` is typed `Future<void>`, but one that returns
  /// `MagicStarter.switchTeam` completes with its answer. Any other value
  /// means the host switches its own way and reports a failure itself.
  Future<void> _switchTo(
    Object? teamId,
    MagicStarterTeamResolverConfig resolver,
  ) async {
    final controller = MagicStarterTeamController.instance;
    // Another write holds the controller, so nothing is sent and an error it
    // carries belongs to something else.
    final bool busy = controller.isSubmitting;
    final RxStatus before = controller.rxStatus;
    final Object? userId = Auth.id();
    final String? page = MagicRouter.instance.currentPath;

    final Future<Object?> switching = resolver.onSwitch(teamId);
    if (await switching != false || busy || !controller.isError) return;
    // An older error says nothing about a switch the host made its own way.
    if (identical(controller.rxStatus, before)) return;
    // The reason belongs to the person who asked, not to the next session.
    if (Auth.id() != userId) return;
    // Nor to the page they opened meanwhile. Asked by path: the layout keeps
    // the selector across pages, and a closed drawer takes it away on one.
    await announceRefusal(
      nonBlank(controller.rxStatus.message) ?? trans('teams.switch_failed'),
      isPageOpen: MagicRouter.instance.currentPath == page,
    );
  }

  Widget _buildTeamList(
    List<MagicStarterTeam> teams,
    MagicStarterTeam? currentTeam,
    MagicStarterTeamResolverConfig resolver,
    VoidCallback close,
    String brand,
  ) {
    final theme = MagicStarter.dropdownTheme;

    return WDiv(
      className: 'py-2',
      children: [
        if (showHeading)
          WDiv(
            className: 'px-3 pb-1',
            child: WText(
              trans('teams.team').toUpperCase(),
              className:
                  'text-xs font-bold tracking-wide ${theme.mutedTextClassName}',
            ),
          ),
        ...teams.map((team) {
          final isActive = team.id == currentTeam?.id;
          return WAnchor(
            onTap: () {
              close();
              if (!isActive) _switchTo(team.id, resolver);
            },
            child: WDiv(
              states: {if (isActive) 'active'},
              className:
                  'w-full px-3 py-2.5 flex flex-row items-center gap-3 ${theme.itemClassName} active:bg-primary/5',
              children: [
                WDiv(
                  className:
                      'w-8 h-8 rounded-lg ${isActive ? "bg-primary/15" : theme.tileClassName} flex items-center justify-center',
                  child: WText(
                    (team.name ?? '?')[0].toUpperCase(),
                    className:
                        'text-xs font-bold ${isActive ? brand : theme.mutedTextClassName}',
                  ),
                ),
                Expanded(
                  child: WText(
                    team.name ?? '',
                    className:
                        'text-sm ${isActive ? "font-semibold" : "font-medium"} ${theme.textClassName} truncate',
                  ),
                ),
                if (isActive)
                  WIcon(Icons.check_circle, className: '$brand text-lg'),
              ],
            ),
          );
        }),
        WDiv(className: 'my-1.5 mx-3 border-t ${theme.dividerClassName}'),
        WAnchor(
          onTap: () {
            close();
            MagicRoute.to(MagicStarterConfig.teamSettingsRoute());
          },
          child: WDiv(
            className:
                'w-full px-3 py-2.5 flex flex-row items-center gap-3 ${theme.itemClassName}',
            children: [
              WDiv(
                className:
                    'w-8 h-8 rounded-lg ${theme.tileClassName} flex items-center justify-center',
                child: WIcon(
                  Icons.settings_outlined,
                  className: 'text-base ${theme.mutedTextClassName}',
                ),
              ),
              Expanded(
                child: WText(
                  trans('teams.settings'),
                  className:
                      'text-sm font-medium ${theme.textClassName} truncate',
                ),
              ),
            ],
          ),
        ),
        WAnchor(
          onTap: () {
            close();
            MagicRoute.to(MagicStarterConfig.teamCreateRoute());
          },
          child: WDiv(
            className:
                'w-full px-3 py-2.5 flex flex-row items-center gap-3 ${theme.itemClassName}',
            children: [
              WDiv(
                className: 'w-8 h-8 rounded-lg bg-primary/10 dark:bg-primary/10 flex items-center justify-center',
                child: WIcon(Icons.add, className: 'text-base $brand'),
              ),
              Expanded(
                child: WText(
                  trans('teams.create_team'),
                  className:
                      'text-sm font-medium ${theme.textClassName} truncate',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
