import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../theme/magic_starter_tokens.dart';

/// Why a call was refused, on the page that made it.
///
/// It appears after the person acted, away from where they are, so it is a
/// live region: a screen reader speaks it without being moved there.
class MagicStarterRefusalText extends StatelessWidget {
  /// Creates a [MagicStarterRefusalText] that says [message].
  const MagicStarterRefusalText(
    this.message, {
    super.key,
    this.className = 'text-sm',
    this.tone,
  });

  /// The sentence to show.
  final String message;

  /// Size, spacing and alignment.
  final String className;

  /// The colour classes; the `text-destructive` role when null.
  final String? tone;

  @override
  Widget build(BuildContext context) {
    final String colour =
        tone ??
        MagicStarterTokens.role(
          WindTheme.maybeDataOf(context),
          'text-destructive',
        );

    return Semantics(
      container: true,
      liveRegion: true,
      child: WText(message, className: '$className $colour'),
    );
  }
}
