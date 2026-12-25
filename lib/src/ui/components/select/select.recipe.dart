import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';
import '../../theme/magic_starter_tokens.dart';

/// Builds the slot recipe for [MSSelect] from semantic tokens.
///
/// Slots:
/// - `trigger` — the closed-state trigger button.
/// - `popup` — the dropdown overlay container.
/// - `item` — each option row inside the dropdown.
///
/// The recipe reads semantic token aliases (Step 7) so a `design:sync`-generated
/// theme override re-skins the entire select without touching this file.
///
/// The padding, minimum height, type and fill of the `trigger` come from [theme]
/// ([MagicStarterFieldTheme.selectSizeClassName] and
/// [MagicStarterFieldTheme.fillClassName]); the widgets pass
/// `MagicStarter.fieldTheme`, and the default is the stock look. The `popup` ends
/// with [MagicStarterMenuTheme.panelClassName] of [menuTheme].
///
/// [ringClassName] is the focus ring colour of the trigger, which takes a
/// context to resolve ([MagicStarterTokens.focusRing]). It opens the slot, so a
/// ring in the theme's size string wins.
Map<String, String> selectRecipe({
  MagicStarterFieldTheme theme = const MagicStarterFieldTheme(),
  MagicStarterMenuTheme menuTheme = const MagicStarterMenuTheme(),
  String ringClassName = MagicStarterTokens.primaryFocusRing,
  Map<String, String?>? variants,
  Map<String, String>? classNames,
}) {
  final recipe = WindSlotRecipe(
    slots: {
      'trigger':
          'focus:ring-2 $ringClassName '
          'w-full px-3 ${theme.selectSizeClassName} rounded-lg ${theme.fillClassName} border '
          'border-color-border text-fg flex items-center justify-between gap-2',
      'popup': <String>[
        'bg-surface border border-color-border rounded-lg shadow-md overflow-hidden',
        if (menuTheme.panelClassName.isNotEmpty) menuTheme.panelClassName,
      ].join(' '),
      'item':
          'px-3 py-2 text-sm text-fg hover:bg-surface-container cursor-pointer',
    },
  );
  return recipe(variants: variants, classNames: classNames);
}
