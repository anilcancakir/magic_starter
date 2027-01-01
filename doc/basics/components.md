# Design-System Components

The `MS`-prefixed Wind components the starter's screens are built from, and the semantic token layer that skins them.

- [Introduction](#introduction)
- [Semantic Token Layer](#semantic-token-layer)
  - [MagicStarterTokens](#magicstartertokens)
  - [Wiring into WindThemeData](#wiring-into-windthemedata)
  - [Token Reference](#token-reference)
- [Atomic Folder Shape](#atomic-folder-shape)
- [Component Families](#component-families)
  - [Form Controls](#form-controls)
  - [Display and Feedback](#display-and-feedback)
  - [Selection and Navigation](#selection-and-navigation)
  - [Overlay](#overlay)
    - [Header controls](#header-controls)
    - [Placement](#placement)
    - [Expandable sheet](#expandable-sheet)
  - [Composition and App Chrome](#composition-and-app-chrome)
- [Import Collisions](#import-collisions)
- [design.md.stub](#designmdstub)
- [Component Previews](#component-previews)
- [Gotchas](#gotchas)
- [Settings List Theme](#settings-list-theme)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

Magic Starter ships an atomic design-system component library under `lib/src/ui/components/`. Each component is driven by a recipe that resolves colours through the `MagicStarterTokens` semantic alias layer, so a single brand configuration flows into all built-in screens and every component your host app composes directly.

The components are exported from `package:magic_starter/magic_starter.dart`. The families below cover the form, display, navigation, overlay and layout components; the barrel also exports `MSAvatar`, `MSConfirmDialog`, the settings rows (`MSSettingsSection`, `MSSettingsRow`, `MSSettingsNavRow`; a nav row opens its route with `MagicRoute.to`, or over the current page with `push: true`; a nav row and a tappable row draw an inset focus ring on keyboard or TV remote focus; a row takes `selected: true`; size and type are themed, see [Settings List Theme](#settings-list-theme)), `MSUpdateBanner`, `MSUpgradeDialog`, `MSUpgradeNudge` and `MSUsageMeter`.

<a name="semantic-token-layer"></a>
## Semantic Token Layer

<a name="magicstartertokens"></a>
### MagicStarterTokens

`MagicStarterTokens` is a `final` class with a `const` map, `defaultAliases`, and the helpers below. `defaultAliases` maps semantic class names to light and dark Wind className pairs. Each key is the full class it replaces (`bg-surface`, `text-fg`, `border-color-border`), not a bare role name, because Wind expands an alias only when a whole token matches a key:

```dart
final aliases = MagicStarterTokens.defaultAliases;
// {
//   'bg-surface':               'bg-white dark:bg-gray-950',
//   'text-fg':                  'text-gray-900 dark:text-gray-50',
//   'bg-primary':               'bg-primary-600 dark:bg-primary-500',
//   'border-color-border':      'border-gray-200 dark:border-gray-700',
//   'bg-destructive':           'bg-red-600 dark:bg-red-500',
//   ...
// }
```

| Helper | Returns |
|:-------|:--------|
| `MagicStarterTokens.role(theme, token)` | The token itself when the theme defines it (an alias key, or a backing colour in `WindThemeData.colors`); otherwise the default alias or a fallback pair, so a partly configured theme never renders an invisible surface. |
| `MagicStarterTokens.readableOn(context, fill:, role:)` | The on-colour class for a fill: the host's own role when it defines one, otherwise `text-white` or `text-gray-950`, whichever has the better contrast against the fill in the current brightness. |
| `MagicStarterTokens.focusRing(context, fill:)` | The `focus:` ring colour class for a control in the role of `bg-primary` or `bg-destructive`: the host's `ring-primary` or `ring-destructive` alias when it defines one, else `WindThemeData.ringColor` when it is not Wind's default, else the colour the fill paints in the current brightness (the first visible stop of a gradient). Pair it with `focus:ring-2`. |
| `MagicStarterTokens.stateBorder(context, fill:, state:)` | The border colour class for a control in the role of the fill, behind an optional state prefix (`'checked:'`): the host's `border-primary` or `border-destructive` alias when it defines one, otherwise the colour the fill paints in the current brightness (the first visible stop of a gradient). `ringColor` does not apply. Pair it with `border`. |

<a name="wiring-into-windthemedata"></a>
### Wiring into WindThemeData

Pass `MagicStarterTokens.defaultAliases` as the `aliases` argument of the `WindThemeData` you give `MagicApplication`, and hand the same theme to `MagicStarter.useWindTheme` so the navigation, modal, form, card, page header, layout, auth and dropdown themes are derived from it:

```dart
final windTheme = WindThemeData(
  colors: {'primary': myBrandColor},
  aliases: MagicStarterTokens.defaultAliases,
);

MagicApplication(
  title: 'Acme',
  windTheme: windTheme,
);

// In AppServiceProvider.boot():
MagicStarter.useWindTheme(windTheme);
```

Components that reference a semantic class (`bg-surface`, `text-fg`, `bg-primary`) resolve through this map at render time. Without the aliases wired in, those class names are silently skipped by Wind, so your brand colour and surface tokens do not apply. `useWindTheme` keeps the button, field, menu, device and settings themes you set, on either side of it; `useTheme` resets them, so call `MagicStarter.useButtonTheme`, `useFieldTheme`, `useMenuTheme`, `useDeviceTheme` and `useSettingsTheme` after that.

<a name="token-reference"></a>
### Token Reference

| Alias key | Semantic meaning | Maps to (default) |
|:----------|:-----------------|:------------------|
| `bg-surface` | Page/card background | `bg-white dark:bg-gray-950` |
| `bg-canvas` | Ground of `MSPageScaffold` alone; define it as `bg-transparent` when your layout paints a backdrop | none: `bg-surface` paints |
| `bg-skeleton` | Fill of `MSSkeleton` alone; make it translucent when your layout paints a backdrop | none: `bg-surface-container-high` paints |
| `bg-surface-container` | Subtle recessed area | `bg-gray-50 dark:bg-gray-900` |
| `bg-surface-container-high` | Elevated container | `bg-gray-100 dark:bg-gray-800` |
| `text-fg` | Primary text | `text-gray-900 dark:text-gray-50` |
| `text-fg-muted` | Secondary/supporting text | `text-gray-500 dark:text-gray-400` |
| `text-fg-disabled` | Disabled state text | `text-gray-300 dark:text-gray-600` |
| `bg-primary` | Brand primary fill | `bg-primary-600 dark:bg-primary-500` |
| `text-on-primary` | Text on primary fill | `text-white dark:text-white` |
| `bg-primary-container` | Tinted primary area | `bg-primary-100 dark:bg-primary-900` |
| `bg-accent` | Secondary brand fill | `bg-indigo-600 dark:bg-indigo-500` |
| `border-color-border` | Standard border colour | `border-gray-200 dark:border-gray-700` |
| `border-color-border-subtle` | Faint separator colour | `border-gray-100 dark:border-gray-800` |
| `bg-destructive` | Danger / delete fill | `bg-red-600 dark:bg-red-500` |
| `text-on-destructive` | Text on danger fill | `text-white dark:text-white` |
| `bg-destructive-container` | Tinted danger area | `bg-red-100 dark:bg-red-900` |
| `bg-success` | Positive / confirmed | `bg-green-600 dark:bg-green-500` |
| `bg-warning` | Caution / review | `bg-amber-600 dark:bg-amber-500` |
| `bg-ai-soft` | Soft container for AI-authored content (replies, summaries) | `bg-violet-100 dark:bg-violet-900` |
| `text-ai-soft-foreground` | Text or icon on top of `bg-ai-soft` | `text-violet-700 dark:text-violet-200` |
| `border-ai` | Accent edge of AI-authored content | `border-violet-500 dark:border-violet-400` |
| `bg-warning-soft` | Soft amber container for a quiet status pill | `bg-amber-100 dark:bg-amber-900` |
| `text-warning-soft-foreground` | Text or icon on top of `bg-warning-soft` | `text-amber-800 dark:text-amber-200` |
| `bg-success-soft` | Soft green container for a quiet status pill | `bg-green-100 dark:bg-green-900` |
| `text-success-soft-foreground` | Text or icon on top of `bg-success-soft` | `text-green-800 dark:text-green-200` |

`text-destructive`, `text-primary`, `text-on-success` and `text-on-warning` are not alias keys: `MagicStarterTokens.role` answers them with a fallback pair when the host theme does not define them. `text-primary` instead follows the colours of a host `bg-primary` alias, light and `dark:`, before it falls back to the bare token (see the [Wind theme adoption guide](../guides/wind-theme-adoption.md#the-semantic-roles)). The support screens use the AI pair and `border-ai` for the assistant's avatar, its bubble (a 2px left edge) and its chip, and the soft warning and success pairs for the "Team answering" and "Resolved" pills. A host theme that defines the same keys supplies its own map and wins.

To override individual roles, spread `defaultAliases` and replace specific keys:

```dart
WindThemeData(
  aliases: {
    ...MagicStarterTokens.defaultAliases,
    'bg-primary': 'bg-indigo-600 dark:bg-indigo-500',
    'text-on-primary': 'text-white dark:text-white',
  },
)
```

<a name="atomic-folder-shape"></a>
## Atomic Folder Shape

Every component lives in a 4-file atomic folder:

```
lib/src/ui/components/<name>/
  <name>.dart          # The widget class (StatelessWidget or StatefulWidget)
  <name>.recipe.dart   # Recipe: resolves className from theme tokens
  <name>.preview.dart  # Standalone preview widget for interactive inspection
  index.dart           # Barrel: re-exports the public API for this component
```

The `.recipe.dart` file holds the recipe: a top-level `WindRecipe` or slot recipe (`badgeRecipe`, `textareaRecipe`), or a function that builds a recipe or a slot-to-className map from a theme or state (`buildButtonRecipe`, `buildInputRecipe`, `buildCardRecipe`, `selectRecipe`). The widget delegates its className derivation to the recipe, so the visual contract is inspectable and testable in isolation.

<a name="component-families"></a>
## Component Families

<a name="form-controls"></a>
### Form Controls

| Component | Enums / Helpers | Notes |
|-----------|----------------|-------|
| `MSButton` | `ButtonIntent` (primary/secondary/ghost/destructive), `ButtonSize` (sm/md/lg), `buildButtonRecipe` | Use `ButtonIntent.destructive` for delete / danger actions; `fullWidth: true` fills the parent width (wraps in `SizedBox`, defaults `false`). Shape, the three sizes, the secondary border, the ghost intent, the classes of one intent at one size (`intentSizeClassNames`), the closed look of each intent (`disabledClassNames`, applied while `disabled` and not `isLoading`) and the focus ring (`focusRingClassName`, by default in the colour of the primary or destructive fill) come from `MagicStarterButtonTheme` (`MagicStarter.useButtonTheme`). Below `lg`, every size keeps its painted size but takes a 44x44 hit area, 48x48 on Android (the part outside the 44 px box needs a `MSTapScope` above, see [Views and Layouts](./views-and-layouts.md)). `focusNode` (owned by the caller, never disposed by the button) and `autofocus: true` reach the button's own focus stop, so a screen can focus its primary action on open without an outer `Focus` wrapper |
| `MSInput` | `InputState` (normal/error), `buildInputRecipe` | Pairs with `MSFormField` for label + error display; `fullWidth: true` fills the parent width (defaults `false`). A single-line field is 44px tall below `lg` and 40px from `lg` up (`py-3 lg:py-2.5` over a `leading-5` line); the padding and type of the text, placeholder and value come from `MagicStarterFieldTheme.inputSizeClassName` and the background from `fillClassName` (`MagicStarter.useFieldTheme`) |
| `MSTextarea` | `TextareaState` (normal/error), `textareaRecipe` | Multi-line input, same state model as `MSInput`; `fullWidth: true` fills the parent width (defaults `false`). The background comes from `MagicStarterFieldTheme.fillClassName`. On iOS a focused field carries a Done toolbar above the keyboard, since a multiline field's Return key inserts a newline and would otherwise leave the keyboard with no way out. One consequence for consumer TESTS: while that toolbar is up it schedules a frame callback every frame, so `pumpAndSettle` under `debugDefaultTargetPlatformOverride = TargetPlatform.iOS` never settles; pump explicitly instead |
| `MSCheckbox` | | Boolean toggle; Wind-only, no Material dependency |
| `MSSwitch` | | Toggle that wraps `WSwitch` with semantic colours; `MagicStarterFieldTheme.switchTrackClassName` and `switchThumbClassName` restyle the off track and the thumb. An optional `label` renders beside the track and is part of the tap target; below `lg` the hit area is at least 44 px tall. Shows a focus ring on keyboard focus |
| `MSRadio` | | Single-select option |
| `MSSelect` | `selectRecipe` | Dropdown single-select backed by an item list, whose popup and options read `MagicStarterMenuTheme`; the trigger is the same height as `MSInput` (44px below `lg`, 40px from `lg` up), and its padding, minimum height and type come from `MagicStarterFieldTheme.selectSizeClassName` and its background from `fillClassName` |
| `MSCombobox` | `comboboxRecipe` | Searchable single-select with filter input; the trigger is the same height as `MSInput` (44px below `lg`, 40px from `lg` up) and shares `MagicStarterFieldTheme.selectSizeClassName` and `fillClassName` with `MSSelect`. The search field's placeholder defaults to `trans('common.search_placeholder')`. `itemBuilder` builds each option row (an icon, a second line, a count) and `emptyBuilder` the no-match state from the search query; `null` takes `MagicStarterMenuTheme.optionBuilder` for the rows, where the host set one, and otherwise Wind's own rendering |
| `MSSwitchRow` | `switchRowRecipe` | An `MSSwitch` with its `label` beside it; the label doubles as the switch's accessibility name |
| `MSKeyValueEditor` | `MSKeyValueRow`, `keyValueEditorRecipe` | Controlled editor for an ordered list of key/value pairs (e.g. HTTP headers); every mutation emits a fresh list |
| `MSStringValueList` | `StringValueListTone`, `stringValueListRecipe` | Controlled editor for a short list of distinct strings rendered as chips; commits on Enter/IME-done, trims and de-duplicates |

<a name="display-and-feedback"></a>
### Display and Feedback

| Component | Enums / Helpers | Notes |
|-----------|----------------|-------|
| `MSBadge` | `BadgeTone` (neutral/primary/accent/success/warning/destructive/outline) | Inline label chip |
| `MSTypography` | `TypographyVariant` (h1/h2/h3/body/caption) | Semantic text wrapper |
| `MSSkeleton` | `SkeletonShape` (block/text/circle) | Placeholder loading block; its fill is `bg-surface-container-high`, or your `bg-skeleton` alias |
| `MSSpinner` | `SpinnerSize` (sm/md/lg: 16, 20 and 32 px), `spinnerRecipe` | Indeterminate spinner: a spinning `WIcon` in the host's `primary` (`text-primary-600 dark:text-primary-500`, or the colours of a `text-primary` or `bg-primary` alias of your own), so it follows a host's palette and dark mode where Material's `CircularProgressIndicator` does not. `className` is appended after the recipe, so `text-on-primary` colours one on a `bg-primary` surface. It animates forever, so a test that mounts one pumps frames instead of calling `pumpAndSettle` |
| `MSToast` | `ToastVariant` (info/success/warning/error) | Transient feedback banner (the message is `text-sm font-medium`; `messageClassName` is appended after it, so `text-[15px] leading-5 font-normal` sets another body type, with or without an action); presents nothing itself, so the host shows it (through its own `OverlayEntry`) and decides how long it stays. `Magic.toast(String)` cannot carry an action and its overlay ignores pointers, so an action needs the host's own overlay. `actionLabel` and `onAction` (both or neither) add a trailing text action such as Undo: a cell at least 44 px tall and wide at every width (it grows with the label at a large text size), named by `actionLabel` for assistive technology, with a ring inside the toast on keyboard focus. A long message wraps beside it and the action keeps its size; a one line toast is as tall with an action as without |
| `MSTooltip` | | Hover/long-press hint bubble |
| `MSEmptyState` | | Centred placeholder with optional icon, title, description and action |
| `MSErrorState` | | Same slots as `MSEmptyState` with a destructive tone; the retry is whatever `action` widget you pass |
| `MSDataTable` | `MSDataColumn`, `dataTable*ClassName` | Header plus rows, with the columns passed in. Two modes: the default renders `rows` eagerly (right for a short, complete list); `MSDataTable.paginated` hands the body to magic's `MagicPaginatedListView` inside a bounded box, so a long collection costs the viewport rather than the result and reaching the tail asks the paginator for its next page. The header stays outside the scrolling body. `bodyHeight` is what bounds it, since a `ListView` needs a bound and `shrinkWrap: true` would build every row anyway. Column labels and `loadingLabel` are ALREADY TRANSLATED strings, not keys: half the callers render a label that is not a key at all (a currency code, a region name) |

<a name="selection-and-navigation"></a>
### Selection and Navigation

| Component | Enums / Helpers | Notes |
|-----------|----------------|-------|
| `MSSegmentedControl` | `SegmentedControlSize`, `segmentedControlRecipe` | Inline tab switcher; below `lg` each segment is at least 44 px tall to tap, the painted pill unchanged. The pill's padding and type per size and the root's padding come from `MagicStarterFieldTheme` (`segmentedSmClassName`, `segmentedMdClassName`, `segmentedPaddingClassName`); the hit cell is not themed. In a horizontal scroller (the `overflow-x-auto` root override, or your own scroll view that holds nothing but the control) it scrolls the selected segment into view on mount and when `selectedIndex` changes; a page view, a vertical list or a strip with padding or other content around the control is left alone, and the page's vertical scroll never moves |
| `MSTabs` | `tabsRecipe` | Full tab bar with content panels |
| `MSAccordion` | `MSAccordionItem`, `accordionRecipe` | Collapsible section list. The chevron is a `WIcon` styled by the recipe's `icon` slot (`text-[18px] text-fg`), so `classNames: {'icon': ...}` recolours or resizes it in both modes |
| `MSNavbar` | | Horizontal top navigation bar |
| `MSDropdownMenu` | `MSDropdownMenuItem` | Contextual action menu. A panel sizes to its widest row unless its `className` pins a width (`w-64` or `max-w-64`; `min-w-*` has no effect on it); in a pinned panel a long label wraps onto the next line beside its `leading` instead of overflowing the row. `MagicStarterMenuTheme` styles every panel and row at once |

<a name="overlay"></a>
### Overlay

| Component | Notes |
|-----------|-------|
| `MSDialog` | Modal dialog shell; reads `MagicStarterModalTheme` tokens. `scrollable: false` hands a body that scrolls itself the bounded height, as on `MSBottomSheet`. `leading` and `trailing` are the header controls of [Header controls](#header-controls), in the dialog and in its sheet form. With the modal theme's `presentation: MagicStarterModalPresentation.sheet`, `MSDialog.show` opens the same content as a bottom sheet, and the widget draws the sheet panel inside a bottom sheet route |
| `MSBottomSheet` | Slide-up sheet; reads `MagicStarterModalTheme` tokens. `MSBottomSheet.show(..., dialogBreakpoint: 'lg')` presents an `MSDialog` from that Wind breakpoint up, with the same title, description, body, footer and `scrollable`, so one call serves a phone and a desktop; the width is read when the call is made. Null (the default) always presents a sheet, and so does the `sheet` presentation, which ignores the breakpoint; the `adaptive` presentation ignores it too and swaps at `MagicStarterModalTheme.dialogBreakpoint` for every call. Built in a dialog route (an overlay route under `adaptive`), the widget draws the dialog shell. `canDismiss` (a `ValueListenable<bool>`, read at the gesture) holds a sheet with unsaved input open: while false a drag down is off (the handle stays drawn), and a scrim tap or its semantics dismiss, Back and Escape leave it open and call `onDismissBlocked(sheetContext)`, where the app asks the person and, on a confirmed discard, closes it with `Navigator.of(sheetContext).pop()` (a `pop` skips the guard; the opener's context would pop the wrong navigator, since the sheet sits on the root one); the dialog from `dialogBreakpoint` is held the same way. `leading` and `trailing` put a control at either end of the header, see [Header controls](#header-controls) |

<a name="header-controls"></a>
#### Header controls

`leading` and `trailing` take a widget each, such as a round close button and a text button. With either, the header is a row: the `title` is cut to one line and centred on the sheet's full width, whatever the two widths, and the `description` sits centred under it. Either or both may be left out, and so may the `title`. A sheet with neither draws its header as before. Each control takes its own size, up to half the row, and the row mirrors in a right to left language.

```dart
await MSBottomSheet.show<void>(
  context,
  title: 'New entry',
  leading: Builder(
    builder: (sheetContext) => MSButton(
      onPressed: () => Navigator.of(sheetContext).pop(),
      child: const WText('Cancel'),
    ),
  ),
  trailing: MSButton(onPressed: save, child: const WText('Save')),
  body: form,
);
```

The sheet sits on the root navigator, so a control that pops it takes its context from a `Builder`, as above. The dialog that `dialogBreakpoint` or the `adaptive` presentation draws has the same row: `MSDialog` and `MSDialog.show` take the same `leading` and `trailing`.

The row stays above the scrolling body, in the sheet and in the dialog, while the whole header takes at most half of the scroll view. A taller one (a long `description` on a small phone with the keyboard up) scrolls away with the body, the controls included, so keep the `description` short where a control must stay in reach.

The wider control takes its width off both sides of the title. Keep both narrow: on a phone 320 wide, a control of 128 or more leaves the title no room.

<a name="placement"></a>
#### Placement

`placement: MSDialogPlacement.end` stands the dialog at the end edge (the right one in a left-to-right language) instead of the middle: as tall as the screen inside the safe areas less 16 px on each side, at most `maxWidth` wide, and sliding in with its route unless the platform asks for less motion. It suits a form that is filled in beside the page it belongs to.

```dart
MSBottomSheet(
  title: 'New item',
  placement: MSDialogPlacement.end,
  body: form,
);
```

`MSDialog`, `MSDialog.show`, `MSBottomSheet` and `MSBottomSheet.show` take it. A modal drawn as a bottom sheet ignores it, so the page of an overlay route is a sheet on a phone and the panel on a desktop under the `adaptive` presentation.

<a name="expandable-sheet"></a>
#### Expandable sheet

`MSBottomSheet.show(..., expandable: true)` opens the sheet at half of the usable height, whatever its content's height, and lets a drag take it to all of it. The usable height is the screen less the top safe area, less the larger of the keyboard and the bottom safe area. The default is `false`: a sheet as tall as its content, up to 85% of the room.

```dart
await MSBottomSheet.show<void>(
  context,
  title: 'Filters',
  expandable: true,
  body: const FilterList(),
  footerBuilder: (sheetContext) => MSButton(
    onPressed: () => Navigator.of(sheetContext).pop(),
    child: const Text('Apply'),
  ),
);
```

- **Two resting heights.** A release settles on the nearer one and a fling goes the way it was thrown. A drag down from full stops at half; from half it closes the sheet. While `canDismiss` is false a drag still moves the sheet between the two and never closes it.
- **One gesture with the body.** The handle, the header and the body all drag. With `scrollable: true`, dragging the body up grows the sheet before it scrolls, and pulling down at its top shrinks the sheet. With `scrollable: false` the body keeps its own drags and is laid out in the sheet's current height, so what it does not scroll has to fit in half of a small phone's screen.
- **A body that scrolls itself.** With `scrollable: false`, a vertical scroll view given `MSBottomSheet.scrollControllerOf(context)` shares the sheet's drag the way a `scrollable: true` body does, while what sits beside it stays put. A scroll view that is not given it keeps its own drags. The `context` has to be below the sheet, so ask from a widget of the body, such as a `Builder`:

  ```dart
  await MSBottomSheet.show<void>(
    context,
    scrollable: false,
    expandable: true,
    body: Column(
      children: [
        const FilterToolbar(),
        Expanded(
          child: Builder(
            builder: (context) => SingleChildScrollView(
              controller: MSBottomSheet.scrollControllerOf(context),
              child: const FilterList(),
            ),
          ),
        ),
      ],
    ),
  );
  ```

  A wind scroll container takes no controller of its own: it picks one up through `scrollPrimary: true` from a `PrimaryScrollController` around it.

  ```dart
  Builder(
    builder: (context) {
      const Widget list = WDiv(
        className: 'w-full overflow-y-auto',
        scrollPrimary: true,
        child: FilterList(),
      );
      final ScrollController? controller = MSBottomSheet.scrollControllerOf(context);

      return controller == null
          ? list
          : PrimaryScrollController(controller: controller, child: list);
    },
  )
  ```

  - The accessor answers null outside such a sheet, in a sheet that is not expandable or scrolls its body itself, and in a dialog, so the result passes straight to `controller`.
  - Give it to one scroll view at a time, and do not dispose it: the sheet owns it.
  - Page Down and the scroll arrow keys (plain on the web, with Ctrl, or Cmd on Apple platforms, elsewhere) scroll the view once focus is inside it, not right after the sheet opens. A `Scrollbar` around the view needs the same controller.
  - A horizontal view given it keeps its own drags, and so does a `reverse: true` one (a chat, a log): it scrolls on its own and the handle still drags the sheet.
  - A sheet with room for one height only (see below) still answers it: there a pull down at the top of the view closes the sheet, unless `canDismiss` refuses.
- **Too short for half.** Where half leaves less than 200 above the safe area (a phone in landscape, a small one with the keyboard up), the sheet rests at full only, a drag down closes it from there, and the handle is a mark instead of a button. That height holds a one-line header and a one-row footer, not a longer header.
- **Footer and keyboard.** The footer stays visible at both heights. When the keyboard opens for a field inside the sheet, the sheet grows to full and scrolls the field into view; it stays at full when the keyboard closes, and a drag can still bring it back to half.
- **Without dragging.** The handle is a button that toggles the two heights, by a tap, a screen reader or the keyboard, and reports whether the sheet is expanded. Its name is the `magic_starter.sheet.handle` key, with the English "Sheet handle" where the app's catalogue lacks it. It is 48 high on Android and 44 elsewhere.
- **Reduced motion.** The sheet moves to its height at once when the platform asks for less motion (Reduce Motion on iOS, Remove animations on Android). Every sheet the starter opens then opens and closes without its slide too.
- **As a dialog.** `expandable` has no effect on a call that `dialogBreakpoint` or the modal theme presents as a dialog.

<a name="composition-and-app-chrome"></a>
### Composition and App Chrome

| Component | Notes |
|-----------|-------|
| `MSFormField` | Label + input + hint + error layout wrapper |
| `MSCard` | Surface/inset/elevated variants |
| `MSPageHeader` | Full-width responsive header (title, subtitle, leading, actions). Stacked below `sm`, a row above it; `inlineActions` (or `MagicStarterPageHeaderTheme.inlineActions`) makes it a row at every width AND lets a long title shrink instead of overflowing. `size` picks `MSPageHeaderSize.regular`, `.large` (the theme's `largeTitleClassName`, display size on a phone and one step smaller from `lg`; it follows the text size up to `MagicStarterPageHeaderTheme.largeTitleMaxScale`, 1.5 by default, and shrinks rather than break inside a word) or `.compact` (a 44 pt bar below the top safe area: leading control, centred one-line title, actions, over a translucent fill and a backdrop blur that turn opaque under high contrast; its title follows the text size up to `MagicStarterPageHeaderTheme.compactTitleMaxScale`, 1.2 by default, and is cut with an ellipsis under the default class when it still does not fit). Null follows `MagicStarterPageHeaderTheme.largeTitle`. `popBack: true` makes the back control go back by the stack, with `backFallback` only when nothing is beneath. `className` is appended to the container after the theme's container class, for a page under a bar of its own (`pt-0` or `lg:pt-0` takes the header's top padding off); it styles the regular and the large header, and the compact bar ignores it. Under `MagicStarter.useHostPageChrome`, where the predicate answers true, it draws only its actions and reports its title, subtitle and back control to `MagicStarter.pageChrome` ([host-owned page chrome](../architecture/manager.md#host-page-chrome)) |
| `MSSocialDivider` | "Or continue with" separator for auth forms; `labelKey` names another translation key |
| `MSUserProfileDropdown` | Avatar menu with profile links, theme toggle and logout |
| `MSTeamSelector` | Current-team switcher; requires a registered team resolver |
| `MSPageContainer` | Shared page geometry: width cap, edge margins, vertical rhythm, horizontal safe area. Reads `MagicStarter.manager.pageContainerClassName` |
| `MSPageScaffold` | Full page treatment: page surface + own scroll + `MSPageContainer` + `MSPageHeader` + `gap-6` sections column. `footer` docks a widget below the scroll area, outside it, in the same width and edge margins; it clears the bottom safe area and rides above the on-screen keyboard (a chat composer is the use). `footerClassName` styles the area around it from edge to edge, the strip under the home indicator included (a surface, a top hairline); null draws nothing there. A docked layout needs a bounded height, as the app shell provides. `scrollController` hands the scroll area to the page, to keep a thread on its newest message. `containerClassName` is appended to the page container after the host's geometry, for a page under a bar of its own (`pt-4` replaces the host's top padding). `headerClassName` is handed to the regular and the large header the same way (`lg:pt-0` takes the header's own top padding off from `lg` up); the compact bar is built without it. `childrenClassName` is appended to the sections column's own `mt-6 gap-6` (`mt-1` brings the first section up to the header, `gap-4` sets the sections closer). `inlineActions` is handed to the header (null: the theme decides). `largeTitle: true` (or `MagicStarterPageHeaderTheme.largeTitle`, which also reaches the starter's own pages) renders a large header that collapses into the compact bar pinned over the page once it has passed under it (by a scroll, or by a change of layout such as content that gets shorter), fading in 200 ms (a swap under Reduce Motion). The large title follows the text size only up to `largeTitleMaxScale` and shrinks rather than break inside a word, and the bar's title only up to `compactTitleMaxScale` ([page header theme](../architecture/manager.md#page-header-theme)). `compactLeading` is the leading widget of that bar alone, for a page that floats its own control over the leading top corner: pass an empty box of its width, so the collapsed title is laid out beside it. Pass the control itself only when the page stops floating it once the title collapses, or it is drawn and announced twice. It takes the back control's place in the bar, and does nothing where no bar is built. Under host-owned page chrome it builds neither the large title nor the bar. `scrollable: false` (default `true`) builds no scroll view: the header stays put, the sections column fills the bounded height below it and the last section takes what the others leave, for a body that scrolls its own parts; `scrollController` then has nothing to drive and a large title stays large |
| `MSMasterDetail` | A list and its selected item side by side from `breakpoint` (`lg` by default): `master` in a fixed `w-96` column, `detail` (or `placeholder` while it is null) in the rest. Below the breakpoint it renders `detail ?? master`, which is push navigation when the selection lives in the route. Owns no page geometry, so it goes inside `MSPageScaffold`; `MSMasterDetail.isSplit(context)` gives a page the same answer for its header. Side by side each column is its own focus traversal group: Tab walks the whole list, then the detail. Inside the scaffold's scroll both columns scroll with the page. `scrollPanes: true` (default `false`, which adds no scroll, so a pane may be a `ListView`) lets the panes, which must then not be scroll views themselves, scroll apart in a bounded height, as `MSPageScaffold(scrollable: !MSMasterDetail.isSplit(context))` gives it from the breakpoint up: each column fills that height and scrolls on its own: the list keeps its offset across selections and a focused list row scrolls the list, not the page, while the detail opens at its top whenever its `key` changes (key it per item, `ProductDetail(key: ValueKey(id), ...)`; a detail with no key keeps its offset); below the breakpoint the one column shown scrolls itself |
| `MSFormActions` | Cancel/submit footer row for a form; `cancelLabel`/`onCancel` are optional (omitting both renders no cancel button) |
| `MSHeaderAction` | Page-header action that collapses to an icon-only glyph below `lg` and a labelled `MSButton` at `lg` and up; `label` becomes the icon form's accessibility label |

> [!NOTE]
> The bell-icon dropdown is not in this table. It moved to `magic_notifications` as `NotificationDropdown`; see [Notifications](notifications.md).

<a name="import-collisions"></a>
## Import Collisions

Every component class carries an `MS` prefix (`MSButton`, `MSDialog`, `MSSwitch`, ...), so the barrel's component exports do not collide with `package:material_ui/material_ui.dart` (`Switch`, `Dialog`, ...). Import both without a `hide` clause:

```dart
import 'package:material_ui/material_ui.dart';
import 'package:magic_starter/magic_starter.dart';

// No ambiguity: MSSwitch is the component, Switch is Material's.
```

<a name="designmdstub"></a>
## design.md.stub

`assets/stubs/design.md.stub` is a `DESIGN.md` template covering the colour roles, typography, rounded and spacing scales, and key component entries, with `{{ placeholder }}` tokens for the app name, brand colours and font family.

Copy it from the package source into your project root as `DESIGN.md` (a hosted dependency sits in the pub cache; `.dart_tool/package_config.json` lists its `rootUri`), fill in the brand hex values and fonts, then run the core commands:

```bash
# Validate your DESIGN.md against the schema
dart run magic:dowel design:lint

# Generate the Wind theme from your DESIGN.md
dart run magic:dowel design:sync
```

`design:sync` writes a Dart file (`lib/config/wind_theme.g.dart` by default, `--output` changes it) with an alias map for `WindThemeData(aliases: ...)` and a brand `primary` colour ramp. Pass that map where this page passes `MagicStarterTokens.defaultAliases`. See [Magic CLI](https://anilcancakir.com/magic/docs/packages/magic-cli) for the command reference.

<a name="component-previews"></a>
## Component Previews

`package:magic_starter/previews.dart` is a dev-only library, kept out of the runtime barrel. `starterComponentPreviews()` returns one `StarterComponentPreview` record per component: a `label`, a URL-safe `slug` (the component folder name) and a `WidgetBuilder` that renders the component's variants. Feed it to your own preview catalog behind a release guard, so a release build that never reaches the call tree-shakes every preview:

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:magic_starter/previews.dart';

List<StarterComponentPreview> catalogPreviews() {
  if (kReleaseMode) return const <StarterComponentPreview>[];

  return starterComponentPreviews();
}

Widget buildPreview(BuildContext context, String slug) {
  final StarterComponentPreview preview = catalogPreviews().firstWhere(
    (StarterComponentPreview entry) => entry.slug == slug,
  );

  return preview.builder(context);
}
```

`buildPreview` here throws a `StateError` when `slug` matches no entry. In a release build `catalogPreviews()` is empty, so every call throws; the release guard (a route, a menu entry or a flag that a release build never reaches) is what keeps release builds away from this call.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Adding a bare role such as `primary` to your `aliases` | Alias keys are full classes (`bg-primary`, `text-fg`, `border-color-border`); Wind expands only a whole token that matches a key. |
| Leaving `aliases` out of the `WindThemeData` | The semantic classes are silently skipped and the components lose their colours. Pass `MagicStarterTokens.defaultAliases` or a `design:sync` map. |
| Calling `useButtonTheme`, `useFieldTheme`, `useMenuTheme`, `useDeviceTheme` or `useSettingsTheme` before `useTheme` | `useTheme` resets all five, so call them after it. `useWindTheme` keeps a field you set. |
| Hardcoding `className: 'py-3 ...'` on an `MSButton` | A caller className is appended after the theme and wins, which breaks a host's button standard; set the shape and sizes through `MagicStarter.useButtonTheme`. |
| Calling `Magic.toast()` to show an `MSToast` with an action | `Magic.toast(String)` carries no action and its overlay ignores pointers; show the `MSToast` through your own `OverlayEntry`. |
| Putting `Icons.*` inline in a `build()` | Extract it to `static const _icon = Icons.xxx`; Flutter web cannot tree-shake an inline icon. |

<a name="settings-list-theme"></a>
## Settings List Theme

`MSSettingsSection`, `MSSettingsRow` and `MSSettingsNavRow` read `MagicStarter.settingsTheme` (`MagicStarterSettingsTheme`, set with `MagicStarter.useSettingsTheme`). Every field is a className that replaces its slot whole and has a default, so a host sets only what it wants to change. Put a `tv:` variant in the string for a television.

| Field | Slot | Default |
|:------|:-----|:--------|
| `sectionRadiusClassName` | The card's corner radius | `'rounded-lg'` |
| `sectionCaptionClassName` | The header caption | `'text-xs font-medium uppercase tracking-wide text-fg-muted px-1'` |
| `sectionFooterClassName` | The footer sentence | `'text-xs text-fg-muted px-1'` |
| `rowSizeClassName` | Minimum height and padding of both row kinds | `'min-h-12 px-5 py-4'` |
| `rowTitleClassName` | A row's title type; `MSSettingsRow` adds the tone colour and `MSSettingsNavRow` adds `text-fg` | `'text-base font-medium'` |
| `rowSubtitleClassName` | A row's subtitle | `'text-sm text-fg-muted'` |
| `rowSelectedClassName` | Added last, after the focus ring, to a row built with `selected: true` | `'bg-primary/10 dark:bg-primary/10'` |
| `navRowValueClassName` | The trailing value of `MSSettingsNavRow` | `'text-sm text-fg-muted'` |
| `sectionGapClassName` | The gap between a section's header, card and footer | `'gap-1.5'` |
| `sectionFooterGapClassName` | What the footer keeps above itself beyond that gap | `'pt-1.5'` |
| `rowIconTileClassName` | The tile behind a row's leading icon, of both row kinds | `'grid place-items-center size-10 rounded-lg bg-surface-container-high'` |
| `rowTextGapClassName` | The gap between a row's title and subtitle | `'gap-0.5'` |

```dart
MagicStarter.useSettingsTheme(
  const MagicStarterSettingsTheme(
    sectionRadiusClassName: 'rounded-lg tv:rounded-xl',
    sectionCaptionClassName: 'text-xs tv:text-lg font-medium uppercase text-fg-muted px-1',
    sectionFooterClassName: 'text-xs tv:text-lg text-fg-muted px-1',
    rowSizeClassName: 'min-h-14 px-5 py-3 tv:min-h-[68px] tv:px-7',
    rowTitleClassName: 'text-base tv:text-2xl font-medium',
    rowSelectedClassName: 'bg-primary-container',
  ),
);
```

`selected: true` on a row also tells assistive technology the row is selected; a row without it adds no semantics node. The rows round their focus ring on `focus:rounded-lg`, the default card radius, so a host that changes `sectionRadiusClassName` writes the matching `focus:rounded-*` into `MagicStarterNavigationTheme.settingsRowFocusClassName`. A `containerClassName` or `captionClassName` on a section is still appended after the themed string and wins.

<a name="related-documentation"></a>
## Related Documentation

- [Views and Layouts](./views-and-layouts.md): the screens these components compose into.
- [Manager](../architecture/manager.md): the sub-themes (`useTheme`, `useButtonTheme`, `useFieldTheme`, `useMenuTheme`, `useSettingsTheme`) and the page container.
- [Wind Theme Adoption](../guides/wind-theme-adoption.md): moving a host's palette onto the semantic aliases.
- [Notifications](./notifications.md): the bell dropdown that lives in `magic_notifications`.
