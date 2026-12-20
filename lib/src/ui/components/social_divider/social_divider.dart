import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../facades/magic_starter.dart';

/// Visual divider with "Or continue with" text, or the text of [labelKey].
///
/// Appears between the primary auth form and social login buttons.
/// Follows the Magic Starter design system with dark-mode support.
/// Reads className tokens from [MagicStarterAuthTheme] so the consumer can
/// override divider styling via `MagicStarter.useAuthTheme()`.
///
/// ### Example
/// ```dart
/// const MSSocialDivider()
/// const MSSocialDivider(labelKey: 'auth.or_with_email')
/// ```
@immutable
class MSSocialDivider extends StatelessWidget {
  /// The translation key of the text between the lines.
  final String labelKey;

  const MSSocialDivider({super.key, this.labelKey = 'auth.or_continue_with'});

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: MagicStarter.authTheme.socialDividerClassName,
      children: [
        WDiv(
          className: MagicStarter.authTheme.socialDividerLineClassName,
          child: const SizedBox.shrink(),
        ),
        WDiv(
          className: 'px-4',
          child: WText(
            trans(labelKey),
            className: MagicStarter.authTheme.socialDividerTextClassName,
          ),
        ),
        WDiv(
          className: MagicStarter.authTheme.socialDividerLineClassName,
          child: const SizedBox.shrink(),
        ),
      ],
    );
  }
}
