import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../facades/magic_starter.dart';
import '../../../models/magic_starter_switched_off.dart';
import '../../components/bottom_sheet/index.dart';
import '../../theme/magic_starter_tokens.dart';

/// What the person sees when they reach for a capability staff switched off:
/// the reason and one button that closes it.
///
/// Open it with [show]; it draws the view registered under [viewKey], so an
/// app replaces the content and keeps the way it is opened.
///
/// ```dart
/// final MagicStarterSwitchedOff? off =
///     MagicStarterRemoteConfig.instance.off('photo_upload');
/// if (off != null) await MagicStarterSwitchedOffView.show(context, off);
/// ```
class MagicStarterSwitchedOffView extends StatelessWidget {
  /// Creates a [MagicStarterSwitchedOffView].
  const MagicStarterSwitchedOffView({super.key, required this.off});

  /// The `MagicStarter.view` key a host registers, with
  /// `registerFor<MagicStarterSwitchedOff>`, to draw its own content.
  static const String viewKey = 'remote_config.switched_off';

  /// The switch that is off, with the reason to show.
  final MagicStarterSwitchedOff off;

  /// Opens the sheet for [off] and completes when it is closed.
  ///
  /// It is a bottom sheet, or a dialog where the modal theme's presentation is
  /// adaptive and the screen is wide. Throws a [StateError] while
  /// `magic_starter.features.remote_config` is off and no app registered
  /// [viewKey].
  static Future<void> show(BuildContext context, MagicStarterSwitchedOff off) {
    return MSBottomSheet.show<void>(
      context,
      body: MagicStarter.view.makeFor<MagicStarterSwitchedOff>(viewKey, off),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = MagicStarter.manager.modalTheme;
    final String ring = MagicStarterTokens.focusRing(
      context,
      fill: 'bg-primary',
    );

    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        WDiv(
          className: 'w-full flex flex-col gap-2',
          children: [
            Semantics(
              header: true,
              child: WText(
                trans('magic_starter.switched_off.title'),
                className: theme.titleClassName,
              ),
            ),
            WText(
              off.message ?? trans('magic_starter.switched_off.description'),
              className: theme.descriptionClassName,
            ),
          ],
        ),
        // The theme's own classes come last, so what it names wins.
        WButton(
          onTap: () => Navigator.of(context).pop(),
          className:
              'w-full min-h-[44px] flex items-center justify-center '
              'focus:ring-2 $ring ${theme.primaryButtonClassName}',
          child: WText(
            trans('magic_starter.switched_off.close'),
            className: 'text-center',
          ),
        ),
      ],
    );
  }
}
