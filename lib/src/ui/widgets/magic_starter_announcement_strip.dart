import 'package:flutter/widgets.dart';

import '../../facades/magic_starter.dart';
import '../../models/magic_starter_announcement.dart';
import '../../support/remote_config.dart';

/// The announcements `MagicStarterRemoteConfig` holds, wherever a host places
/// it, usually above the page content. It adds no safe area of its own.
///
/// It follows the reader and draws nothing while there is no live notice, and
/// with `magic_starter.features.remote_config` off. The notices are drawn by
/// the view registered under [viewKey], `MagicStarterAnnouncementsView` by
/// default, so an app replaces the look and keeps when it shows. A notice that
/// ends on an open screen goes at the next build or read.
///
/// ```dart
/// Column(children: [const MagicStarterAnnouncementStrip(), Expanded(child: page)]);
/// ```
class MagicStarterAnnouncementStrip extends StatelessWidget {
  /// Creates a [MagicStarterAnnouncementStrip].
  const MagicStarterAnnouncementStrip({super.key});

  /// The `MagicStarter.view` key a host registers, with
  /// `registerFor<List<MagicStarterAnnouncement>>`, to draw the notices itself.
  static const String viewKey = 'remote_config.announcements';

  @override
  Widget build(BuildContext context) {
    final MagicStarterRemoteConfig config = MagicStarterRemoteConfig.instance;

    return ListenableBuilder(
      listenable: config,
      builder: (context, _) {
        final List<MagicStarterAnnouncement> live = config.announcements;
        if (live.isEmpty) return const SizedBox.shrink();

        return MagicStarter.view.makeFor<List<MagicStarterAnnouncement>>(
          viewKey,
          live,
        );
      },
    );
  }
}
