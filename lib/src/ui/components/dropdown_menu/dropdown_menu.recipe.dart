import 'package:magic/magic.dart';

import '../../theme/magic_starter_tokens.dart';

/// The [MSDropdownMenu] popover-panel [WindRecipe] (const).
///
/// The base carries the default panel styling with semantic alias tokens. A
/// caller `className` is APPENDED after the base (parser last-wins resolves
/// conflicts per family), so it refines the default rather than replacing it.
const WindRecipe dropdownMenuPanelRecipe = WindRecipe(
  base:
      'bg-surface border border-color-border rounded-lg shadow-lg '
      'py-1 overflow-hidden',
);

/// The [MSDropdownMenu] active-item [WindRecipe] (const).
///
/// Applied to each enabled item's container. A per-item `className` appends
/// after the base so callers refine an individual row without losing the base.
///
/// The focus ring is inset because the panel clips its overflow, and names the
/// shipped primary pair: [MSDropdownMenu] appends the context-resolved
/// [MagicStarterTokens.focusRing] after the recipe, where it wins. Used on its
/// own, the row belongs inside a [WAnchor]: elsewhere its `focus:` classes make
/// it a Tab stop that Enter does not run.
const WindRecipe dropdownMenuItemRecipe = WindRecipe(
  base:
      'flex flex-row items-center gap-2 px-4 py-2 text-sm text-fg '
      'hover:bg-surface-container '
      'focus:ring-2 focus:ring-inset ${MagicStarterTokens.primaryFocusRing}',
);

/// The [MSDropdownMenu] disabled-item [WindRecipe] (const).
///
/// Applied to each disabled item's container (muted, non-interactive). A
/// per-item `className` appends after the base.
const WindRecipe dropdownMenuItemDisabledRecipe = WindRecipe(
  base: 'flex flex-row items-center gap-2 px-4 py-2 text-sm text-fg-disabled',
);
