# Theming

The screens, layouts and `MS` components read className strings from sub-themes on the manager at build time. Every setter lives on the `MagicStarter` facade and assigns its whole struct.

## Sub-themes

| Setter | Class | Drives |
|:-------|:------|:-------|
| `useNavigationTheme` | `MagicStarterNavigationTheme` | Active and hover nav items, brand (`brandClassName`, or `brandBuilder`, which wins; `compactBrandBuilder` for the icon rail), bottom bar, avatars, nav badge, focus rings (`focusItemClassName` for nav items, empty by default; `settingsRowFocusClassName` for settings rows, an inset primary ring by default: keep it `focus:ring-inset`) |
| `useModalTheme` | `MagicStarterModalTheme` | Dialog container, title, buttons, inputs; `maxWidth` (448), `presentation`, `dialogBreakpoint` (`'lg'`), `headlessBodyClassName` |
| `useFormTheme` | `MagicStarterFormTheme` | Form inputs (`inputClassName`, also the trigger of the starter's own `WFormSelect`s), labels, buttons, links, the auth screens' focus ring (`focusRingClassName` for the password eye, checkbox boxes, theme toggle and text links, `focus:` tokens only, a primary ring by default; `''` turns it off) |
| `useAuthTheme` | `MagicStarterAuthTheme` | Auth card, title, error banner, social divider, guest button; the register, forgot and reset screen hooks: theme toggle row (`themeToggleRowClassName`, `hidden` drops it), register field box (`registerFieldsClassName`, a `grid` puts the fields in columns; `tv:items-start` keeps each cell its own height, `items-stretch` evens a row), terms line (`legalClassName`, `legalTextClassName`, `legalLinkClassName`), link row (`linkRowClassName`, `linkRowContentClassName`; a wrapping content needs a `flex-col` row), submit (`submitButtonClassName`, null falls back to `formTheme.primaryButtonClassName`; `submitContainerClassName`'s `items-*` sets the width, so leave `w-full` out of a host button), success mark (`successMarkClassName`, `successMarkIconClassName`, `successMessageClassName`); the sign-in and register social block, drawn above the fields (`socialAboveFieldsClassName`, `'hidden'` by default) and under the submit (`socialBelowSubmitClassName`), whose classes pick the place per breakpoint (hide one wherever the other shows, or the buttons draw twice), with a divider key each (`socialAboveFieldsDividerLabelKey`, `socialBelowSubmitDividerLabelKey`, both `auth.or_continue_with`). Defaults are the classes the screens drew before; `useWindTheme()` derives none of the hooks. The forgot-password sent page adds `sentEmailClassName`, `sentNoteClassName` and `sentHintClassName` (derived from `text-fg` and `text-fg-muted`) and `resendButtonClassName` (on a ghost button), and its own layout hooks that `useWindTheme()` does not derive: mark (`sentMarkClassName`, `sentMarkIconClassName`, `sentMarkIcon` as an `IconData`, separate from the reset screen's `successMark*`), heading (`sentTitleClassName`, null falls back to `titleClassName`), body (`sentBodyClassName`), the box around the two buttons (`sentActionsClassName`, whose `items-*` sets their width, so `tv:flex-row tv:items-center` lays them side by side and the button strings leave out `w-full`) and the primary button (`sentPrimaryButtonClassName`, null falls back to `formTheme.primaryButtonClassName`) |
| `useCardTheme` | `MagicStarterCardTheme` | `MSCard` variants (`surface`, `inset`, `elevated`) |
| `usePageHeaderTheme` | `MagicStarterPageHeaderTheme` | `MSPageHeader` container, title, subtitle; `inlineActions`, `largeTitle` |
| `useLayoutTheme` | `MagicStarterLayoutTheme` | Sidebar, header, drawer, content; `sidebarWidth` (256), `navigationBreakpoint` (`'lg'`), `sidebarExpandedBreakpoint` (`'lg'`), `sidebarCompactWidth` (80) |
| `useDropdownTheme` | `MagicStarterDropdownTheme` | The team switcher and user menu panels; keep a border in `panelClassName` (`border border-transparent` at least), or Wind clips the shadow |
| `useButtonTheme` | `MagicStarterButtonTheme` | `MSButton` shape (`shapeClassName`), the `sm`, `md`, `lg` sizes, the secondary border, the ghost intent, per intent and size classes (`intentSizeClassNames`) |
| `useFieldTheme` | `MagicStarterFieldTheme` | The padding, minimum height and type of `MSInput`, `MSSelect`, `MSCombobox`, `MagicStarterTimezoneSelect` and `MSSegmentedControl` |

`useTheme(MagicStarterTheme(...))` sets all of them; `MagicStarterTheme` has `copyWith` for every sub-theme. `useWindTheme(WindThemeData)` is not a `useTheme` call: it derives a theme through `MagicStarterTheme.fromWind(theme)` and merges it onto the fields the host has not set (`manager.applyWindTheme`). A field is the host's when it differs from its sub-theme's default and from what the previous `useWindTheme()` derived; those are kept. The derivation reads the palette's semantic roles (`bg-surface`, `bg-surface-container`, `text-fg`, `text-fg-muted`, `bg-primary`, `text-on-primary`, `border-color-border`, `bg-destructive`, ...), keeps the shipped default for a role the palette does not define, and derives nothing for the button and field themes, so they keep what you set and otherwise stay at their defaults.

## Order

1. `useWindTheme()` or `useTheme()`.
2. Single setters, `useButtonTheme()` and `useFieldTheme()` among them: `useTheme()` resets both, so set them after it. `useWindTheme()` keeps, field by field, what a setter called before it set. A setter called after `useWindTheme()` assigns its whole struct, so build it from the active theme (`MagicStarter.useLayoutTheme(MagicStarter.layoutTheme.copyWith(...))`) or the derived colours it omits go back to their stock defaults. A field set to exactly its stock default, or to exactly what the previous `useWindTheme()` derived for it, reads as unset, and the next `useWindTheme()` replaces it; to keep such a value, set a different one, or set it again after `useWindTheme()` with `copyWith`.
3. One string at a time with `copyWith`: `MagicStarter.useFormTheme(MagicStarter.formTheme.copyWith(inputClassName: ...))`, `MagicStarter.useModalTheme(MagicStarter.modalTheme.copyWith(presentation: ...))`. Every sub-theme has `copyWith`; a new struct hands every omitted field back to its default.

Call them from a provider's `boot()`, before the shell first paints.

## Buttons and fields

- A `className` passed to an `MS` component is appended after the theme and wins on every family it names.
- 44 px comes from vertical padding around a fixed line height (`py-[11px] text-[17px] leading-[22px]`) or from `min-h-11`: the button recipe's `items-center` centres the label in a taller box either way.
- A text input paints its border inside its padding and a select trigger adds it, so one `py-*` cannot make both the same height. The auth, profile and settings forms use `WFormInput` on `formTheme.inputClassName`, outside the field theme.
- `secondaryBorderClassName: ''` drops the secondary border; `border-0` still paints a hairline.
- `ghostClassName` replaces the whole `ButtonIntent.ghost` intent (fill, label colour, edge, hover), so a frosted ghost is one theme field, not a className on every button.
- The size classes are shared by every intent and emitted after it, so a ghost or secondary string cannot change a size's padding or label. `intentSizeClassNames` (`Map<ButtonIntent, Map<ButtonSize, String>>`, `{}` by default) adds classes for one intent at one size after that size: with `mdClassName: 'px-6 py-[14px] ...'` and `secondaryBorderClassName: 'border-[1.5px] ...'`, `{ButtonIntent.secondary: {ButtonSize.md: 'py-[12.5px]'}}` gives the border back in the padding, `{ButtonIntent.ghost: {ButtonSize.md: 'px-4 py-3 text-[15px] leading-5 min-h-11'}}` gives the ghost its own size. Use `min-h-*`, not `h-*`, so a larger text scale still grows the button.
- The dialogs and the team invite button draw raw `WButton`s on the modal theme and ignore the button theme.

## Modal presentation

`MagicStarterModalPresentation.dialog` (default) is a centred dialog capped at `maxWidth`; `sheet` opens the starter's modals (`MSDialog.show`, `MSConfirmDialog.show`, the password confirm, step-up and two-factor dialogs) as a bottom sheet at every width; `adaptive` is the sheet below `dialogBreakpoint` and the dialog from it, and also applies to `MSBottomSheet.show` and to overlay routes through `MagicRoute.useOverlayPresentation`. `UpgradePrompt` opens through magic's `MagicFeedback.showCustomDialog` and stays a dialog. `MagicStarterBreakpoints.isAtLeast` throws `StateError` for a breakpoint name the Wind theme lacks.

## Tokens

`MagicStarterTokens.defaultAliases` is the semantic alias map the components resolve (`bg-surface`, `text-fg`, `text-fg-muted`, `bg-primary`, `text-on-primary`, `border-color-border`, `bg-destructive`, `bg-success`, `bg-warning`, ...). Pass it, or your own map with the same keys, as `WindThemeData(aliases: ...)`. Each alias carries its own `dark:` pair. An unknown alias is dropped silently: assert a resolved colour in a test, never the className string. `MagicStarterTokens.role(theme, 'text-destructive')` resolves a role the alias set does not ship with a fallback pair.
