import 'package:material_ui/material_ui.dart';
import 'package:magic/magic.dart';

import '../../facades/magic_starter.dart';
import '../../support/control_name.dart';

/// Consistent card wrapper for all auth forms.
///
/// Provides title, subtitle, optional error banner, theme toggle, and content area.
/// Matches the Magic Starter AuthFormCard pattern — constrained width, centered content.
///
/// A result page that carries its own heading (the forgot-password sent page)
/// leaves [title] and [subtitle] out, and the card draws neither.
class MagicStarterAuthFormCard extends StatelessWidget {
  final String? title;

  /// The className of [title] on this screen alone; null draws
  /// `MagicStarter.authTheme.titleClassName`, which every auth screen shares.
  final String? titleClassName;

  final String? subtitle;
  final String? errorMessage;
  final Widget child;

  const MagicStarterAuthFormCard({
    super.key,
    required this.child,
    this.title,
    this.titleClassName,
    this.subtitle,
    this.errorMessage,
  });

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: MagicStarter.authTheme.cardClassName,
      children: [
        // Theme Toggle: the row's className may hide it per device.
        WDiv(
          className: MagicStarter.authTheme.themeToggleRowClassName,
          child: WAnchor(
            onTap: () => context.windTheme.toggleTheme(),
            semanticLabel: magicStarterControlName(
              'common.toggle_theme',
              'Toggle theme',
            ),
            child: WDiv(
              className:
                  '${MagicStarter.authTheme.themeToggleClassName} '
                  '${MagicStarter.formTheme.focusRingOf(context)}',
              child: WIcon(
                Icons.brightness_6_outlined,
                className: MagicStarter.authTheme.themeToggleIconClassName,
              ),
            ),
          ),
        ),

        // Title
        if (title case final String title) ...[
          WText(
            title,
            className: titleClassName ?? MagicStarter.authTheme.titleClassName,
          ),
          const WSpacer(className: 'h-1'),
        ],

        // Subtitle
        if (subtitle case final String subtitle) ...[
          WText(subtitle, className: MagicStarter.authTheme.subtitleClassName),
          const WSpacer(className: 'h-6'),
        ],

        // Error Banner
        if (errorMessage != null) ...[
          WDiv(
            className: MagicStarter.authTheme.errorBannerClassName,
            child: WText(errorMessage!),
          ),
          const WSpacer(className: 'h-4'),
        ],

        // Form Content
        child,
      ],
    );
  }
}
