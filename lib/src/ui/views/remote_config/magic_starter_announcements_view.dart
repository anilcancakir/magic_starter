import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../../models/magic_starter_announcement.dart';
import '../../../support/remote_config.dart';
import '../../theme/magic_starter_tokens.dart';

/// The default drawing of the live announcements, one strip each, newest
/// first. A warning has its own icon, name and tint.
///
/// `MagicStarterAnnouncementStrip` decides when this shows; a host registers its
/// own view under `MagicStarterAnnouncementStrip.viewKey` to draw them
/// otherwise. The title and body are plain text in the server's language and
/// wrap.
class MagicStarterAnnouncementsView extends StatelessWidget {
  /// Creates a [MagicStarterAnnouncementsView].
  const MagicStarterAnnouncementsView({super.key, required this.announcements});

  /// The notices to draw.
  final List<MagicStarterAnnouncement> announcements;

  static const IconData _infoIcon = Icons.info_outlined;
  static const IconData _warningIcon = Icons.warning_amber_outlined;
  static const IconData _dismissIcon = Icons.close_outlined;

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: 'w-full flex flex-col',
      children: [
        for (final MagicStarterAnnouncement notice in announcements)
          KeyedSubtree(
            key: ValueKey<String>(notice.id),
            child: _buildNotice(context, notice),
          ),
      ],
    );
  }

  Widget _buildNotice(BuildContext context, MagicStarterAnnouncement notice) {
    final bool isWarning =
        notice.severity == MagicStarterAnnouncementSeverity.warning;
    final WindThemeData? theme = WindTheme.maybeDataOf(context);
    String role(String token) => MagicStarterTokens.role(theme, token);

    final String fill = role(
      isWarning ? 'bg-warning-soft' : 'bg-primary-container',
    );
    // `text-primary` is under 2:1 on the primary container in dark mode.
    final String iconColour = role(
      isWarning ? 'text-warning-soft-foreground' : 'text-fg',
    );

    return Semantics(
      liveRegion: true,
      container: true,
      child: WDiv(
        className:
            'w-full flex flex-row items-start gap-3 px-4 py-3 border-b '
            '${role('border-color-border')} $fill',
        children: [
          Semantics(
            label: trans(
              isWarning
                  ? 'magic_starter.announcements.warning'
                  : 'magic_starter.announcements.info',
            ),
            child: WIcon(
              isWarning ? _warningIcon : _infoIcon,
              className: 'text-lg $iconColour',
            ),
          ),
          WDiv(
            className: 'flex-1 min-w-0 flex flex-col gap-0.5',
            children: [
              WText(
                notice.title,
                className: 'text-sm font-semibold ${role('text-fg')}',
              ),
              WText(notice.body, className: 'text-sm ${role('text-fg')}'),
            ],
          ),
          if (notice.dismissible) _buildDismiss(context, notice, role),
        ],
      ),
    );
  }

  Widget _buildDismiss(
    BuildContext context,
    MagicStarterAnnouncement notice,
    String Function(String token) role,
  ) {
    final String ring = MagicStarterTokens.focusRing(
      context,
      fill: 'bg-primary',
    );

    return WButton(
      // The reader logs a refused write, so nothing is left to await.
      onTap: () =>
          unawaited(MagicStarterRemoteConfig.instance.dismiss(notice.id)),
      semanticLabel: trans('magic_starter.announcements.dismiss', {
        'title': notice.title,
      }),
      className:
          'w-11 h-11 shrink-0 rounded-md flex items-center justify-center '
          'hover:opacity-70 focus:ring-2 $ring',
      child: WIcon(_dismissIcon, className: 'text-lg ${role('text-fg')}'),
    );
  }
}
