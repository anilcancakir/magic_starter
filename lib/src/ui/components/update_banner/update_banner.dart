import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../theme/magic_starter_tokens.dart';
import '../button/index.dart';
import 'update_banner.recipe.dart';

/// **Non-modal strip announcing that a newer version of the app is available.**
///
/// An icon and a message that wraps, an action and a ghost dismiss button.
/// [version] and [installed] add a small line under the message, and
/// [actionIntent] lowers the action for a screen that already has its primary
/// button. Below `md:` the message and the buttons stack vertically; from
/// `md:` up they share one row.
///
/// Presentation only: it holds no state, reads no storage, starts no timer and
/// calls no `trans()`. The caller decides when it shows, supplies every string
/// already translated, and owns what the action and the dismissal do.
///
/// The strip is a polite live region, so a screen reader announces it when it
/// appears without taking focus.
///
/// ### Example:
/// ```dart
/// MSUpdateBanner(
///   message: 'A new version is available.',
///   actionLabel: 'Reload',
///   onAction: reloadPage,
///   dismissLabel: 'Later',
///   onDismiss: hideForThisBuild,
/// )
/// ```
@immutable
class MSUpdateBanner extends StatelessWidget {
  /// What happened, already translated. Wraps instead of truncating.
  final String message;

  /// The version on offer, as it should read, for example `1.5.0`.
  final String? version;

  /// The version that is running, as it should read, for example
  /// `yours 1.4.0`. Follows [version] on the same line.
  final String? installed;

  /// Label of the action button, already translated.
  final String actionLabel;

  /// Intent of the action button.
  final ButtonIntent actionIntent;

  /// Tapped when the action button is pressed.
  final VoidCallback onAction;

  /// Label of the ghost button, already translated.
  final String dismissLabel;

  /// Tapped when the ghost button is pressed.
  final VoidCallback onDismiss;

  /// Leading glyph; defaults to a system-update icon.
  final IconData icon;

  /// Creates an [MSUpdateBanner].
  const MSUpdateBanner({
    super.key,
    required this.message,
    this.version,
    this.installed,
    required this.actionLabel,
    this.actionIntent = ButtonIntent.primary,
    required this.onAction,
    required this.dismissLabel,
    required this.onDismiss,
    this.icon = _defaultIcon,
  });

  static const IconData _defaultIcon = Icons.system_update_alt;

  @override
  Widget build(BuildContext context) {
    final slots = updateBannerRecipe(variants: const <String, String>{});
    final String versions = [?version, ?installed].join(' · ');
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );

    return Semantics(
      liveRegion: true,
      container: true,
      child: WDiv(
        className: slots['root'],
        children: [
          WDiv(
            className: slots['body'],
            children: [
              // The brand after the recipe's own class, so a derived pair wins.
              WIcon(icon, className: '${slots['icon']} $brand'),
              WDiv(
                className: slots['copy'],
                children: [
                  WText(message, className: slots['message']),
                  if (versions.isNotEmpty)
                    WText(versions, className: slots['versions']),
                ],
              ),
            ],
          ),
          WDiv(
            className: slots['actions'],
            children: [
              MSButton(
                intent: actionIntent,
                size: ButtonSize.sm,
                onPressed: onAction,
                child: WText(actionLabel),
              ),
              MSButton(
                intent: ButtonIntent.ghost,
                size: ButtonSize.sm,
                onPressed: onDismiss,
                child: WText(dismissLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
