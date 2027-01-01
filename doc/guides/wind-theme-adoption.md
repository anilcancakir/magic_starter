# wind_kit Theme Adoption

`MagicStarter.useWindTheme(WindThemeData)` aligns every built-in starter surface to a `wind_kit` semantic palette in a single call.

- [The one-call adoption path](#the-one-call-adoption-path)
- [How derivation works](#how-derivation-works)
- [The semantic roles](#the-semantic-roles)
- [Alias-to-property mapping](#alias-to-property-mapping)
    - [Navigation](#navigation)
    - [Modal](#modal)
    - [Form](#form)
    - [Card](#card)
    - [Page header](#page-header)
    - [Layout](#layout)
    - [Dropdown](#dropdown)
    - [Button](#button)
    - [Field](#field)
    - [Menu](#menu-theme)
    - [Auth](#auth)
- [Install the same WindThemeData as the ambient theme](#install-the-same-windthemedata-as-the-ambient-theme)
- [Related Documentation](#related-documentation)

Instead of constructing the sub-theme structs by hand, you pass the same `WindThemeData` your app already installs at its root and the starter derives the colour-bearing sub-themes (navigation, modal, form, card, page header, layout, auth, dropdown) from its semantic alias roles. The button theme and the field theme have nothing to derive, as their colours are semantic aliases already, and are set by hand; see [Button](#button) and [Field](#field).

<a name="the-one-call-adoption-path"></a>
## The one-call adoption path

```dart
import 'package:magic_starter/magic_starter.dart';

// In your service provider boot(), before any UI is painted:
MagicStarter.useWindTheme(
  WindThemeData(
    colors: {'primary': myBrandColor},
    aliases: MagicStarterTokens.defaultAliases, // or a design:sync-generated map
  ),
);
```

`useWindTheme` builds a `MagicStarterTheme` via `MagicStarterTheme.fromWind(...)`
and applies it to every field you have not set yourself. A setter called before
it is kept field by field; a setter called after it assigns its whole struct,
so build that struct from the active theme with `copyWith`, or every field it
omits, the derived colours included, goes back to its stock default:

- A field counts as yours when its current value differs both from its
  sub-theme's default constructor value and from what the previous
  `useWindTheme` call derived for it. Yours are kept; every other field takes
  the derived value, so a second call with another palette re-skins what the
  first derived.
- A field set to exactly its stock default, or to exactly what the previous
  `useWindTheme()` derived for it, reads as unset, and the next
  `useWindTheme()` replaces it; to keep such a value, set a different one, or
  set it again after `useWindTheme()` with `copyWith`.
- Every individual `use*Theme()` setter (`useCardTheme`, `useFormTheme`, ...)
  still assigns its whole struct, so fine-tune one field of the derived theme
  with `copyWith`:
  `MagicStarter.useLayoutTheme(MagicStarter.layoutTheme.copyWith(navigationBreakpoint: 'sm'))`.
- `MagicStarter.useTheme(MagicStarterTheme)` still replaces every sub-theme
  whole.

<a name="how-derivation-works"></a>
## How derivation works

Every colour-bearing className fragment in the sub-theme defaults is rebuilt from
the semantic roles. Because each alias carries its own `dark:` counterpart
(for example `bg-surface` expands to `bg-white dark:bg-gray-950`), a single
semantic token replaces every hand-written `bg-white dark:bg-gray-800` pair. No
manual `dark:` palette utility is emitted.

A role is emitted as a semantic token only when the passed `WindThemeData`
defines it, either as a key in its `aliases` map or as the backing colour key in
its `colors` map (`bg-primary` is backed by the `primary` colour). When the theme
does not define a role, the property keeps the shipped default palette pair for
that role, so a partially-configured theme never produces a silent no-op
(invisible) surface. Pair `useWindTheme` with a full alias map to re-skin every
surface.

<a name="the-semantic-roles"></a>
## The semantic roles

The role tokens match the `MagicStarterTokens.defaultAliases` contract. Generate a full alias map from a `DESIGN.md` with `dart run magic:dowel design:sync`, documented in the [Magic CLI](https://anilcancakir.com/magic/docs/packages/magic-cli).

| Role token | Purpose |
|:-----------|:--------|
| `bg-surface` | Page and base backgrounds |
| `bg-surface-container` | Cards, panels, dialog containers |
| `bg-surface-container-high` | Input backgrounds, nested panels, hover fills |
| `text-fg` | Primary text |
| `text-fg-muted` | Secondary and muted text |
| `text-fg-disabled` | Placeholder and disabled text |
| `bg-primary` / `text-primary` | Brand action background and brand text (without a `text-primary` alias, the text follows the host's `bg-primary`) |
| `text-on-primary` | Text and icons on the primary surface |
| `border-color-border` | Dividers and card borders |
| `border-color-border-subtle` | Hairline borders (brand bar) |
| `bg-destructive` / `text-on-destructive` | Danger action surface and its text |
| `bg-destructive-container` | Tinted danger surface (error banners) |
| `text-destructive` | Inline error text (falls back to red when undefined) |
| `bg-warning` | Warning action surface |
| `ring-primary` / `ring-destructive` | Focus ring of every starter control that draws one and whose own ring string the host has not set, except the action of a toned `MSToast`, whose ring takes its label colour (when undefined, a `ringColor` of your own on the `WindThemeData`, else the colour of `bg-primary` / `bg-destructive`; the second is a destructive button, or an `MSInput` or `MSTextarea` in error) |
| `border-primary` / `border-destructive` | Border of a checked checkbox, a hovered radio and a chosen or focused feedback score / of an `MSInput` or `MSTextarea` in error (when undefined, the colour of `bg-primary` / `bg-destructive`) |
| `text-on-success` / `text-on-warning` | Text and icons on `bg-success` / `bg-warning` (when undefined, `MSToast` picks white or near-black by measured contrast against the fill) |

`text-primary` is not a key of the alias contract. A host that defines it as an alias keeps its own. Without one, and with a `bg-primary` alias of its own, the brand as text takes the colour classes of that fill, prefixes and `dark:` included: `bg-[#1D4ED8] dark:bg-[#93B4FF]` gives `text-[#1D4ED8] dark:text-[#93B4FF]`. With the shipped `bg-primary` alias, or with only a `primary` colour, it reads that colour at 500 in both modes. The answer can be several classes, so a variant goes on through `MagicStarterTokens.withVariant('hover', role)`.

Define `text-primary` yourself when your fill does not read as text on your surfaces: a `bg-primary` that is dark in dark mode (`dark:bg-primary-700` under a white label), or a pale or translucent tint. The strings of the starter's theme, such as `linkClassName`, follow the fill once you call `useWindTheme`.

A host that defines `text-destructive` (as an alias, or through a `destructive` colour) re-skins the outlined danger buttons, the destructive `MSSettingsRow` title and the inline error text; without it they fall back to the red pair. `MagicStarterTokens.role(theme, token)` is the lookup they share.

A ring in the fill colour is only as visible as that fill is on the page. A dark brand colour used unchanged in dark mode can fall under the 3:1 contrast a focus ring needs on `bg-surface`; there, define the alias with a lighter dark half: `'ring-primary': 'ring-primary-500 dark:ring-primary-300'`.

`MSToast` is the one place that reads `text-on-success` and `text-on-warning`: its success and warning variants paint the message, the action label and the focus ring in them (the error variant reads `text-on-destructive`). The alias contract ships the fills and not these two roles, so a host that defines its own `bg-success` and `bg-warning` defines them beside the fills, and a host whose dark fills are light (a pale green on a dark surface) writes dark text for the dark half. A role the host does not define is not assumed to suit the stock fills: the toast resolves the fill it paints in the current mode and takes the better of white and near-black by WCAG contrast, so the stock green and amber get near-black and a mid-dark green gets white. A role the host defines is used as written, poor contrast included.

<a name="alias-to-property-mapping"></a>
## Alias-to-property mapping

Each sub-theme property below is rebuilt from the listed semantic roles. Layout,
spacing, radius, and dimension tokens are preserved as-is.

<a name="navigation"></a>
### Navigation

| Property | Roles used |
|:---------|:-----------|
| `activeItemClassName` | `text-primary` (+ `bg-primary/10`) |
| `hoverItemClassName` | `bg-surface-container-high` |
| `brandClassName` | `text-primary` |
| `bottomNavActiveClassName` | `text-primary` |
| `avatarTextClassName` | `text-primary` |

<a name="modal"></a>
### Modal

| Property | Roles used |
|:---------|:----------|
| `containerClassName` | `bg-surface-container` |
| `titleClassName` | `text-fg` |
| `descriptionClassName` | `text-fg-muted` |
| `footerClassName` | `bg-surface-container-high` |
| `primaryButtonClassName` | `bg-primary`, `text-on-primary` |
| `secondaryButtonClassName` | `bg-surface-container`, `border-color-border`, `bg-surface-container-high`, `text-fg` |
| `dangerButtonClassName` | `bg-destructive`, `text-on-destructive` |
| `warningButtonClassName` | `bg-warning` |
| `errorClassName` | `text-destructive` |
| `inputClassName` | `bg-surface-container-high`, `border-color-border`, `text-fg` |

<a name="form"></a>
### Form

| Property | Roles used |
|:---------|:----------|
| `inputClassName` | `bg-surface-container-high`, `border-color-border`, `text-fg` |
| `labelClassName` | `text-fg` |
| `errorClassName` | `text-destructive` |
| `placeholderClassName` | `text-fg-disabled` |
| `primaryButtonClassName` | `bg-primary`, `text-on-primary` |
| `secondaryButtonClassName` | `text-fg-muted`, `bg-surface-container` (hover); the border is the button theme's |
| `linkClassName` | `text-primary` |
| `checkboxLabelClassName` | `text-fg-muted`, `text-fg` |

<a name="card"></a>
### Card

| Property | Roles used |
|:---------|:----------|
| `surfaceClassName` | `bg-surface`, `border-color-border` |
| `insetClassName` | `bg-surface-container`, `border-color-border` |
| `elevatedClassName` | `bg-surface` (+ `shadow-md`) |
| `titleClassName` | `text-fg` |

<a name="page-header"></a>
### Page header

| Property | Roles used |
|:---------|:----------|
| `containerClassName` / `containerInlineClassName` | `border-color-border` |
| `titleClassName` | `text-fg` |
| `subtitleClassName` | `text-fg-muted` |
| `backControlClassName` | `text-fg-muted`, `text-fg` |

<a name="layout"></a>
### Layout

| Property | Roles used |
|:---------|:----------|
| `sidebarClassName` | `bg-surface`, `border-color-border` |
| `headerClassName` | `bg-surface`, `border-color-border` |
| `brandBarClassName` | `border-color-border-subtle` |
| `contentBackground*` and `drawerBackground*` | `bg-surface` |

The content and drawer backgrounds are `wColor()` colour keys rather than
classNames, so each half of the `bg-surface` role is read down to a colour name
(or a `#hex`) and a shade: `bg-ink-50 dark:bg-[#0E0F11]` gives a light
`ink`/`50` and a dark `#0E0F11`. Where the role names two backgrounds for one
brightness, the last one is read, as Wind paints it. A role with no `dark:`
utility uses its light one in both modes. A host that sets a colour or its shade
keeps both halves of that pair. A half that does not resolve (an opacity step, a colour the
theme does not carry), or a theme that does not define `bg-surface`, keeps the
stock key. Numeric dimensions (`sidebarWidth`, `headerHeight`) keep their
defaults.

<a name="dropdown"></a>
### Dropdown

The panels of `MSTeamSelector` and `MSUserProfileDropdown`. This is its own
sub-theme, not more fields on `navigation`, because a host that sets a new
`MagicStarterNavigationTheme` after `useWindTheme()` replaces the navigation
theme whole and would hand any field it omitted back to the stock grey
(`MagicStarter.navigationTheme.copyWith(...)` avoids that).

| Property | Roles used |
|:---------|:----------|
| `panelClassName` | `bg-surface-container`, `border-color-border` |
| `dividerClassName` | `border-color-border` |
| `itemClassName` | `bg-surface-container-high` (hover) |
| `tileClassName` | `bg-surface` |
| `textClassName` | `text-fg` |
| `mutedTextClassName` | `text-fg-muted` |
| `dangerTextClassName` | `text-destructive` (danger state) |
| `dangerTileClassName` | `bg-destructive-container` (danger state) |

The tile takes `bg-surface` rather than `bg-surface-container-high` because the
hovered row is already `bg-surface-container-high`; a tile with that fill would
disappear into it. Geometry, including the `overflow-hidden` that keeps a hovered
row inside the panel's rounded corners, stays in the widgets.

Keep a border in `panelClassName`, even an invisible one
(`border border-transparent`), for the panel's shadow to survive: Wind clips a
bordered box inside the border, while a borderless one gets a `ClipRRect` around
the decorated container, which cuts the box shadow off.

<a name="button"></a>
### Button

Nothing is derived. `MSButton`'s recipe already writes the semantic aliases
(`bg-primary`, `text-on-primary`, `border-color-border`, ...) itself, so an alias
map re-skins every button, and `MagicStarterButtonTheme` carries only what an
alias cannot: the corner radius, the padding, minimum height and label type of
each size, the secondary border, the whole ghost intent, for a design whose
low-emphasis button is a tinted surface rather than bare text, the classes of
one intent at one size, the closed look of each intent, and the focus ring.
`useWindTheme()`
keeps a button theme you
set on either side of it; `useTheme()` resets it to its defaults, so set it
after that.

| Property | Default |
|:---------|:--------|
| `shapeClassName` | `rounded-lg` |
| `smClassName` | `px-3 py-1.5 text-sm` |
| `mdClassName` | `px-4 py-2 text-sm` |
| `lgClassName` | `px-5 py-3 text-base` |
| `secondaryBorderClassName` | `border border-color-border` |
| `ghostClassName` | `bg-transparent text-fg hover:bg-surface-container-high` |
| `intentSizeClassNames` | `{}` |
| `disabledClassNames` | `{}`: a closed button fades to half opacity |
| `focusRingClassName` | `null`: `focus:ring-2 focus:ring-offset-1` in the colour of `bg-primary`, or of `bg-destructive` on a destructive button. A string replaces the ring of every intent, width and offset included; `''` draws none |

One 44 px capsule for every intent and size:

```dart
const standard = 'px-5 py-[11px] text-[17px] leading-[22px] font-semibold';

MagicStarter.useButtonTheme(
  MagicStarterButtonTheme(
    shapeClassName: 'rounded-full',
    smClassName: standard,
    mdClassName: standard,
    lgClassName: standard,
    secondaryBorderClassName: '',
  ),
);
```

Four things to know:

- **Vertical padding around a fixed line height and `min-h-11` both centre the
  label.** `py-[11px]` around `leading-[22px]` is 44 px and still grows with the
  platform text size. A `min-h-11` box taller than its label centres it too: the
  recipe's `items-center` places the label on the cross axis without stretching
  the button to fill its parent.
- **Drop the secondary border in a fixed-height design.** A border adds its width
  to the box, so a secondary that keeps it is 2 px taller than the rest.
  `''` removes it; `border-0` would leave a hairline.
  `buttonDangerOutlineClassName` only recolours that border. To keep it, give
  its width back in the secondary padding through `intentSizeClassNames`.
- **The sizes are shared by every intent, and come after it.** So
  `ghostClassName` and `secondaryBorderClassName` cannot change a size's padding
  or label. `intentSizeClassNames` adds classes for one intent at one size, after
  that size, so they win:

  ```dart
  MagicStarter.useButtonTheme(MagicStarter.buttonTheme.copyWith(
    mdClassName: 'px-6 py-[14px] text-[17px] leading-[22px]',
    secondaryBorderClassName: 'border-[1.5px] border-color-border',
    intentSizeClassNames: {
      // 1.5 px of border on each edge, given back in the padding: 50 px, as primary.
      ButtonIntent.secondary: {ButtonSize.md: 'py-[12.5px]'},
      // A smaller ghost button with its own type, 44 px at the default text scale.
      ButtonIntent.ghost: {
        ButtonSize.md: 'px-4 py-3 text-[15px] leading-5 min-h-11',
      },
    },
  ));
  ```

  Use `min-h-*`, not `h-*`, so a larger text scale still grows the button.
- **A `className` on a button wins, so two things never follow the theme.** The
  `className` is appended after it. The auth screens pass the form theme's
  `primaryButtonClassName` to an `lg` button, and the social and step-up
  buttons its `secondaryButtonClassName` and the guest button the auth theme's
  `guestButtonClassName` to a `secondary` `md` one. Those strings, stock and as
  `useWindTheme()` derives them, carry no `rounded-*`, `py-*`, `text-<size>` or
  border token, only the full width, the colours, the label weight of the
  primary and the hover opacity of the secondary ones, so the auth screens
  follow the button theme. The first exception is a host's OWN strings: a
  `useFormTheme()` or `useAuthTheme()` call whose button strings name a shape, a
  padding or a label size keeps it, because the string wins. Leave those out,
  and change one string through `copyWith` rather than a new
  `MagicStarterFormTheme`, which would hand every other field back to its
  default:
  `MagicStarter.useFormTheme(MagicStarter.formTheme.copyWith(primaryButtonClassName: ...))`.
  The second is the dialogs, and the invite button of
  the team settings page: they draw raw `WButton`s on the strings of
  `MagicStarterModalTheme` and do not read the button theme at all.

A closed button is the intent's own fill at half opacity. A design that draws it
as a surface of its own says so once, per intent:

```dart
MagicStarter.useButtonTheme(MagicStarter.buttonTheme.copyWith(
  disabledClassNames: {
    ButtonIntent.primary: 'bg-surface-container text-fg-disabled',
    ButtonIntent.secondary: 'bg-surface-container text-fg-disabled',
    ButtonIntent.destructive: 'bg-surface-container text-fg-disabled',
    ButtonIntent.ghost: 'text-fg-disabled',
  },
));
```

- The classes carry no `disabled:` prefix. They are added after the size classes
  and `intentSizeClassNames`, before a caller `className`, only while the button
  is `disabled` and not `isLoading`. A submit button that passes one flag to both
  keeps its intent colours and the spinner while it saves, and stays inert.
- A named intent loses the half-opacity fade, while loading too; an empty string
  only removes the fade. An intent you leave out keeps it, disabled or loading.
- A button that only lacks an `onPressed` is not closed: it neither fades nor
  takes these classes. Inside a disabled popover trigger or anchor, pass it
  `disabled` too, or a named intent stays in its open colours there.
- The secondary edge is part of its closed look. Change its colour
  (`border-color-...`), not its width, and the button keeps its size.

Below `lg` every `MSButton` sits in a 44 x 44 hit area. A size the theme makes 44
px tall or more is not widened by it, so there is no extra layout and no extra
reach.

<a name="field"></a>
### Field

Nothing is derived either. The recipes of `MSInput`, `MSSelect`, `MSCombobox`
and `MSSegmentedControl` write their colours, borders and radius as semantic
aliases, and `MagicStarterFieldTheme` carries the height and the type, one string
per control, each the run of padding, minimum height and text size the recipe used
to spell out, and one fill for the inputs, text areas and triggers.
`useWindTheme()` keeps a field theme you set on either side of it; `useTheme()`
resets it to its defaults, so set it after that.

| Property | Control | Default |
|:---------|:--------|:--------|
| `inputSizeClassName` | `MSInput`: text, placeholder and typed value | `py-3 lg:py-2.5 text-sm leading-5` (44 px, 40 px from `lg`) |
| `selectSizeClassName` | trigger of `MSSelect`, `MSCombobox` and the timezone select | `py-[9px] min-h-11 lg:min-h-0` (44 px, 40 px from `lg`) |
| `segmentedSmClassName` | `MSSegmentedControl` `sm` pill | `px-2 py-1 text-sm` (28 px) |
| `segmentedMdClassName` | `MSSegmentedControl` `md` pill | `px-3 py-1.5 text-sm` |
| `segmentedPaddingClassName` | `MSSegmentedControl` root | `p-1` |
| `fillClassName` | background of `MSInput`, `MSTextarea` and the trigger of `MSSelect`, `MSCombobox` and the timezone select | `bg-surface-container-high` |
| `switchTrackClassName` | appended to the track of an `MSSwitch` that is off | nothing (`bg-surface-container-high` stays) |
| `switchThumbClassName` | appended to the thumb of `MSSwitch` | nothing (`bg-surface` stays) |

`fillClassName` is apart from the alias because `bg-surface-container-high` also
paints surfaces that have to stay opaque, the tooltip among them. A host whose
page has a backdrop of its own makes the fields translucent with it, for example
`fillClassName: 'bg-black/10 dark:bg-white/20'`; an empty string paints no fill.

One 44 px standard with 17 on 22 type for every control:

```dart
MagicStarter.useFieldTheme(
  MagicStarterFieldTheme(
    inputSizeClassName: 'py-[11px] text-[17px] leading-[22px]',
    selectSizeClassName: 'py-2.5 text-[17px] leading-[22px]',
    segmentedSmClassName: 'py-[7px] text-[17px] leading-[22px]',
    segmentedMdClassName: 'py-[7px] text-[17px] leading-[22px]',
    segmentedPaddingClassName: 'px-1 py-0 lg:py-1',
  ),
);
```

Four things to know:

- **The string replaces the run, so state all of it.** The default input string
  is `py-3 lg:py-2.5 text-sm leading-5`; a host string that names `py-[11px]` only
  would leave `text-sm` and `leading-5` out of the box, not inherit them. The
  side padding (`px-3`), the colours and the border stay in the recipe.
- **Each control needs its own padding for 44 px.** A text input paints its
  border inside its padding, so it adds no height: `py-[11px]` around
  `leading-[22px]` is 44, and `py-2.5` is 42. A select or combobox trigger is a
  Wind box whose border adds to its size, so `py-2.5` around the same line plus
  the two border pixels is 44. Reach both with vertical padding around a fixed
  `leading-*`, which also centres the text, rather than with `min-h-11` alone.
- **The placeholder follows the input.** It inherits the field's text size and
  line height, so `inputSizeClassName` sets the placeholder and the typed value
  together and there is no placeholder field.
- **The segmented root needs `segmentedPaddingClassName` for 44 px at every
  width.** Below `lg` each segment sits in a 44 px hit cell, so a control with
  the default `p-1` root is 52 px tall on a phone whatever the pill size. A 36 px
  pill (`py-[7px]` around the line) in a root of `px-1 py-0 lg:py-1` is 44 px
  everywhere: the hit cell supplies the 4 px above and below the pill on a phone,
  and the root does from `lg` up.

A `className` (or the `classNames` of a slot) handed to a control is appended
after the theme and wins on any family it names. The size and type of
`MSTextarea` are outside the field theme, and the menus the selects open read the
[menu theme](#menu-theme).

The auth, profile and settings forms are outside it too. They draw `WFormInput`s
on `MagicStarterFormTheme.inputClassName`, whose default carries `py-3`, and the
starter's own `WFormSelect`s read the same string for their trigger: the role
select of the team settings page (`magic_starter_team_settings_view.dart`), the
language select of the profile settings view
(`magic_starter_profile_settings_view.dart`) and the language preference view
(`magic_starter_language_view.dart`). A host sets that one string with
`MagicStarter.useFormTheme(MagicStarter.formTheme.copyWith(inputClassName: ...))`,
and one string has to serve an input and a select, which reach 44 px differently:
an input paints its border inside its padding and a select trigger adds it. With
17 on 22 type:

| `inputClassName` size run | `WFormInput` | `WFormSelect` |
|:--------------------------|:-------------|:--------------|
| `py-[11px] text-[17px] leading-[22px]` | 44 | 46 |
| `py-2.5 text-[17px] leading-[22px]` | 42 | 44 |
| `py-[10px] min-h-11 text-[17px] leading-[22px]` | 44 | 44 |

The third is the one string that gives both 44 px: the select is 10 + 22 + 10 + 2
and the minimum height lifts the input from 42 to 44, where it centres its single
line (the line box measures dead centre in the test font; a real font's glyphs can
sit a pixel off the middle of a taller box). The heights are line boxes measured
in a widget test (`test/configuration/magic_starter_form_theme_input_test.dart`),
which pins all three rows of the table, and the 22 px line centred in the 44 px
box at 390 and 1440 in light and dark. A `WInput` and a `WFormSelect` trigger
centre their one line, as a button centres its label, so for them the minimum
height is safe. The two agree at the default
text size only: once a larger text setting lifts the line past the minimum
height, the select trigger is 2 px taller than the input, because its border adds
to the padding where the input's sits inside it.

<a name="menu-theme"></a>
### Menu

Nothing is derived: `MagicStarterMenuTheme` is empty by default, and what it holds
is appended to the stock classes of every list that opens from a control, before
the caller's own `className`.

| Property | What it reaches |
|:---------|:----------------|
| `panelClassName` | the panel of `MSDropdownMenu` and the popup of `MSSelect`, `MSCombobox`, the timezone select and the starter's language and role selects; a select popup ignores its padding, and a `w-*` or `max-h-*` sizes it too |
| `itemClassName` | the rows of `MSDropdownMenu`, a disabled one too |
| `optionBuilder` | the options of the selects; `null` keeps Wind's own row, and an `MSCombobox.itemBuilder` wins |

Translucent menus with 44 px rows:

```dart
MagicStarter.useMenuTheme(
  const MagicStarterMenuTheme(
    panelClassName: 'bg-white/85 dark:bg-gray-800/85 backdrop-blur-lg rounded-3xl px-1.5 py-1.5',
    itemClassName: 'min-h-11 rounded-2xl',
  ),
);
```

`useWindTheme()` keeps it on either side; `useTheme()` resets it, so set it after
that. The team switcher and the user menu read `MagicStarterDropdownTheme`.

<a name="auth"></a>
### Auth

| Property | Roles used |
|:---------|:----------|
| `cardClassName` | `bg-surface-container`, `border-color-border` |
| `titleClassName` | `text-fg` |
| `subtitleClassName` | `text-fg-muted` |
| `errorBannerClassName` | `bg-destructive-container`, `text-destructive` |
| `themeToggleClassName` | `bg-surface-container-high` (hover) |
| `themeToggleIconClassName` | `text-fg-muted` |
| `socialDividerTextClassName` | `text-fg-muted` |
| `guestButtonClassName` | `text-fg-muted`, `bg-surface-container` (hover); the border is the button theme's |
| `registrationLinkClassName` | `text-fg-muted` |
| `registrationLinkTextClassName` | `text-primary` |
| `sentEmailClassName` | `text-fg` |
| `sentNoteClassName` | `text-fg-muted` |
| `sentHintClassName` | `text-fg-muted` |

The screen hooks (`registerFieldsClassName`, `legalClassName`, `linkRowClassName`, `submitButtonClassName`, `successMarkClassName`, `sentMarkClassName`, `sentActionsClassName` and the rest, listed in [Manager](../architecture/manager.md#auth-theme)) take no role: `useWindTheme` keeps the host's value or the stock default. The stock success mark is a raw green pair, since the semantic roles have no success container.

<a name="install-the-same-windthemedata-as-the-ambient-theme"></a>
## Install the same WindThemeData as the ambient theme

`useWindTheme` derives className strings that reference semantic alias tokens
(`bg-surface`, `text-fg`, `bg-primary`, ...). Those tokens only resolve to your
palette when the SAME `WindThemeData` is installed as the ambient `WindTheme`
that renders the app. `useWindTheme` maps the roles onto the component
properties; the ambient `WindTheme` is what expands the tokens at paint time.
For any role the passed theme does not define, the derivation falls back to the
shipped default palette pair (so an omitted role never produces an invisible
surface), but a defined role that is missing from the ambient `WindTheme` will
render its bare token unresolved.

<a name="related-documentation"></a>
## Related Documentation

- [Manager](../architecture/manager.md): `useTheme()`, the sub-theme setters and their defaults.
- [Components](../basics/components.md): the semantic token layer the `MS` components write.
- [Views and Layouts](../basics/views-and-layouts.md): Wind UI conventions in the starter's views.
- [Magic CLI](https://anilcancakir.com/magic/docs/packages/magic-cli): `design:sync`, which generates an alias map.
