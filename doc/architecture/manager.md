# MagicStarterManager

`MagicStarterManager` is the singleton behind the `MagicStarter` facade: it holds the host's user model, team resolver, navigation, callbacks, sub-themes and the view registry.

- [Introduction](#introduction)
- [Singleton Pattern](#singleton-pattern)
- [Unbound Fallback and Testing](#unbound-fallback-and-testing)
- [User Model Registration](#user-model-registration)
- [Team Resolver](#team-resolver)
- [Navigation Configuration](#navigation-configuration)
- [Navigation Theme](#navigation-theme)
- [Modal Theme](#modal-theme)
- [Sidebar Footer Builder](#sidebar-footer-builder)
- [Header Builder](#header-builder)
- [Logout Callback](#logout-callback)
- [Login Callback](#login-callback)
- [Guest Claim Callback](#guest-claim-callback)
- [Analytics Preference Callback](#analytics-preference-callback)
- [Locale Application](#locale-application)
- [Time Zone](#time-zone)
- [Unified Theme](#unified-theme)
- [Form Theme](#form-theme)
- [Auth Theme](#auth-theme)
- [Card Theme](#card-theme)
- [Page Header Theme](#page-header-theme)
    - [Host-owned page chrome](#host-page-chrome)
- [Layout Theme](#layout-theme)
- [Page Geometry](#page-geometry)
- [View Registry Integration](#view-registry-integration)
- [Default Views](#default-views)
- [MagicStarter Facade](#magicstarter-facade)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

The manager is the configuration hub where host apps register custom user models, team resolvers, navigation items, header builders, logout callbacks and view overrides. What a notification type looks like is not one of its seams: that lives on `magic_notifications`'s own `NotificationViewRegistry` (see [Notifications](../basics/notifications.md)).

The manager lives at `lib/src/magic_starter_manager.dart`. `MagicStarterServiceProvider` binds it as a container singleton in its register phase.

<a name="singleton-pattern"></a>
## Singleton Pattern

The manager is bound into the Magic IoC container under the key `'magic_starter'` by the service provider:

```dart
app.singleton('magic_starter', () => MagicStarterManager());
```

All access goes through the `MagicStarter` facade, which resolves the singleton from the container:

```dart
static MagicStarterManager get manager {
  if (Magic.bound('magic_starter')) {
    return Magic.make<MagicStarterManager>('magic_starter');
  }
  // Falls back to a shared default manager instead of throwing.
  return _fallbackManager ??= MagicStarterManager();
}
```

> [!NOTE]
> The constructor calls `registerDefaultViews()`, so the default views and layouts are available as soon as the manager is built.

<a name="unbound-fallback-and-testing"></a>
## Unbound Fallback and Testing

Every accessor on the `MagicStarter` facade delegates through `manager`, so any code that reads a theme (for example `MSCard` through `MagicStarter.cardTheme`) would fail when rendered without `MagicStarterServiceProvider` bound, in a standalone widget test or a preview catalogue entry.

`MagicStarter.manager` checks `Magic.bound('magic_starter')` first. When unbound it falls back to a shared, lazily created default `MagicStarterManager()`, whose sub-themes all hold `const` defaults, instead of throwing. The fallback also prints a one-time `kDebugMode` warning (`MagicStarterManager not bound; using defaults. Call MagicStarter... to configure.`), so a forgot-to-bind bug in a real app still surfaces during development. A manager bound in the container always wins over the fallback.

For tests that need a specific manager configuration (custom theme, team resolver, etc.), bind one explicitly with `setUpMagicStarterForTests()`:

```dart
import 'package:magic_starter/magic_starter.dart';

setUp(() {
  MagicApp.reset();
  Magic.flush();
  setUpMagicStarterForTests(); // binds a default MagicStarterManager()
});
```

Pass a pre-configured instance to bind it instead:

```dart
setUpMagicStarterForTests(
  manager: MagicStarterManager()
    ..cardTheme = const MagicStarterCardTheme(surfaceClassName: 'bg-white'),
);
```

`setUpMagicStarterForTests()` is `Magic.singleton('magic_starter', () => manager ?? MagicStarterManager())` in one call. A test that only relies on default theme values can skip binding altogether and use the fallback. In a test that exercises the fallback itself, call `MagicStarter.resetFallbackManagerForTests()` in `setUp`, because `Magic.flush()` does not clear it.

<a name="user-model-registration"></a>
## User Model Registration

By default the manager creates `MagicStarterAuthUser` instances from API data. Host apps override this to use their own `Authenticatable` subclass:

```dart
MagicStarter.useUserModel((data) => User.fromMap(data));
```

Internally the manager stores a `UserModelFactory`, a function that takes `Map<String, dynamic>` and returns `Authenticatable`:

```dart
UserModelFactory userFactory = (data) => MagicStarterAuthUser.fromMap(data);
```

The factory is invoked via `MagicStarter.createUser(data)` whenever the plugin needs to hydrate a user model from an API response.

> [!TIP]
> Register your user model factory in your `AppServiceProvider.boot()`, so all auth flows use the correct model from the start. `MagicStarter.bootstrap()` takes it as a required argument; see [Installation](../getting-started/installation.md#bootstrapping-the-starter).

<a name="team-resolver"></a>
## Team Resolver

The team resolver bridges the plugin's team UI with app-specific team models through three callbacks:

```dart
MagicStarter.useTeamResolver(
  currentTeam: () => User.current.currentTeam?.toMagicStarterTeam(),
  allTeams: () => User.current.allTeams
      .map((t) => t.toMagicStarterTeam())
      .toList(),
  onSwitch: (id) => MagicStarter.switchTeam('$id'),
);
```

The callbacks are wrapped in `MagicStarterTeamResolverConfig`:

| Callback | Signature | Purpose |
|:---------|:----------|:--------|
| `currentTeam` | `MagicStarterTeam? Function()` | Returns the active team (null if none) |
| `allTeams` | `List<MagicStarterTeam> Function()` | Returns all teams the user belongs to |
| `onSwitch` | `Future<void> Function(dynamic teamId)` | Handles team switching logic |

> [!NOTE]
> If the `magic_starter.features.teams` config flag is enabled but no team resolver is configured, the service provider logs a warning at boot time, `manager.isReady` returns `false` and `MagicStarter.bootstrap()` throws a `StateError`.

`MagicStarter.switchTeam(teamId)` asks the backend to switch and answers whether it accepted; on success it re-identifies the store rail as the paying subject, so a purchase after the switch is not attributed to the team that was left. A refused switch changes nothing. A failure of that re-identification is logged and does not turn the answer into `false`, because the switch already happened. `MagicStarter.currentTeamId()` answers the active team's id as a string, or `null` without a resolver or an active team.

<a name="navigation-configuration"></a>
## Navigation Configuration

Host apps register navigation items for the authenticated app layout (sidebar, bottom bar and profile dropdown):

```dart
MagicStarter.useNavigation(
  mainItems: [
    MagicStarterNavItem(
      icon: Icons.dashboard,
      labelKey: 'nav.dashboard',
      path: '/',
    ),
  ],
  systemItems: [
    MagicStarterNavItem(
      icon: Icons.people_outline,
      labelKey: 'nav.members',
      path: '/teams/members',
    ),
  ],
  bottomItems: [
    MagicStarterNavItem(
      icon: Icons.dashboard_outlined,
      labelKey: 'nav.dashboard',
      path: '/',
    ),
  ],
  profileMenuItems: [
    MagicStarterNavItem(
      icon: Icons.notifications_outlined,
      labelKey: 'nav.notifications',
      path: '/notifications',
    ),
  ],
);
```

The items are stored in `MagicStarterNavigationConfig`:

| Property | Required | Description |
|:---------|:---------|:------------|
| `mainItems` | Yes | Primary sidebar/drawer items (Dashboard, Monitors, etc.) |
| `systemItems` | No | Secondary items below the main group (Settings, Members) |
| `bottomItems` | No | Mobile bottom navigation bar items (subset of main) |
| `profileMenuItems` | No | Extra links in the profile dropdown, between "Profile Settings" and logout |

Each `MagicStarterNavItem` takes `icon`, `labelKey` and `path`, plus these optional fields:

| Property | Default | Description |
|:---------|:--------|:------------|
| `activeIcon` | `icon` | Icon drawn on the bottom bar while the item is active |
| `badgeCount` | `null` | A `ValueListenable<int?>` drawn as a count badge on the item; see [A live count on a destination](../basics/views-and-layouts.md#a-live-count-on-a-destination) |
| `badgeLabelKey` | `'nav.badge_count'` | Translation key of the sentence a screen reader gets for the badge |

<a name="navigation-theme"></a>
## Navigation Theme

`MagicStarterNavigationTheme` overrides the default `text-primary` tokens used for active nav items, the brand/logo, bottom navigation and user avatar colours, without requiring any view override.

```dart
MagicStarter.useNavigationTheme(
  MagicStarterNavigationTheme(
    activeItemClassName:
        'active:text-amber-500 active:bg-amber-500/10 dark:active:text-amber-400 dark:active:bg-amber-400/10',
    brandClassName:
        'text-lg font-bold text-amber-500 dark:text-amber-400',
    brandBuilder: (context) => Image.asset('assets/logo.png', height: 28),
    bottomNavActiveClassName: 'active:text-amber-500 dark:active:text-amber-400',
    avatarClassName: 'bg-amber-500/10 dark:bg-amber-400/10',
    avatarTextClassName: 'text-sm font-bold text-amber-600 dark:text-amber-400',
    dropdownAvatarClassName: 'bg-gradient-to-tr from-amber-500 to-amber-300',
    dropdownAvatarTextClassName: 'text-sm font-bold text-white',
  ),
);
```

All fields are optional; an omitted field keeps its default.

| Field | Default | Controls |
|:------|:--------|:--------|
| `activeItemClassName` | `active:text-primary active:bg-primary/10 dark:active:bg-primary/10` | Sidebar/drawer nav item while it is selected or held |
| `hoverItemClassName` | `hover:bg-gray-100 dark:hover:bg-gray-800` | Sidebar/drawer hover state |
| `brandClassName` | `text-lg font-bold text-primary` | Brand/logo text style (supports gradient tokens) |
| `brandBuilder` | `null` | Custom brand widget builder (image, SVG, etc.); overrides `brandClassName` when set |
| `compactBrandBuilder` | `null` | Brand builder for the compact, icon-only sidebar; falls back to `brandBuilder` when unset |
| `bottomNavActiveClassName` | `active:text-primary` | Bottom nav icon and label while the item is selected or held |
| `avatarClassName` | `bg-primary/10 dark:bg-primary/10` | Sidebar user menu avatar background |
| `avatarTextClassName` | `text-sm font-bold text-primary` | Sidebar user menu avatar initial and placeholder glyph colour |
| `dropdownAvatarClassName` | `bg-gradient-to-tr from-primary to-gray-200` | Profile dropdown trigger avatar gradient |
| `dropdownAvatarTextClassName` | `text-sm font-bold text-white` | Profile dropdown trigger avatar initial and placeholder glyph colour |

Both avatars draw the account's photo when `profile_photo_url` carries one, the first letter of the account's name when it does not, and a person glyph when there is no name to take a letter from: before the session is known, or for an account that never set one.

The theme is stored on `MagicStarterManager` as `navigationTheme` and reset to defaults by `manager.reset()`. The active theme is read at widget build time, so `useNavigationTheme()` can be called at any point before the layout is first painted.

> [!NOTE]
> When `brandBuilder` is set, `brandClassName` is ignored. The builder receives the current `BuildContext` and should return any widget: `Image.asset`, `SvgPicture.asset`, a styled `WText`, etc.

<a name="modal-theme"></a>
## Modal Theme

`MagicStarterModalTheme` overrides the default tokens used for every modal dialog: confirmation dialogs, password prompts and two-factor modals. Works the same way as `NavigationTheme`: register once, all modals pick up the tokens at build time.

```dart
MagicStarter.useModalTheme(
  MagicStarterModalTheme(
    containerClassName: 'rounded-2xl bg-white dark:bg-gray-900',
    titleClassName: 'text-lg font-semibold text-gray-900 dark:text-white',
    descriptionClassName: 'text-sm text-gray-500 dark:text-gray-400',
    primaryButtonClassName: 'bg-primary hover:bg-primary/90 text-white',
    dangerButtonClassName: 'bg-red-600 hover:bg-red-700 text-white',
    warningButtonClassName: 'bg-amber-500 hover:bg-amber-600 text-white',
    inputClassName: 'rounded-lg border border-gray-300 dark:border-gray-600',
    maxWidth: 480,
  ),
);
```

All fields are optional; an omitted field keeps its default.

| Field | Default | Controls |
|:------|:--------|:--------|
| `containerClassName` | Default dialog container | Background, border-radius and border of the dialog and the bottom sheet, unless one of the next two fields is set |
| `sheetContainerClassName` | `null` | The bottom sheet's box in place of `containerClassName`, its top corners included; `null` draws `containerClassName` with `rounded-t-2xl rounded-b-none` |
| `dialogContainerClassName` | `null` | The dialog's box in place of `containerClassName`; `null` draws `containerClassName` |
| `handleClassName` | `'w-9 h-1 bg-surface-container-high rounded-full mt-3 mb-1'` | The bottom sheet's drag handle |
| `headerClassName` | Default header | Dialog header section (sticky top) |
| `bodyClassName` | Default body | Scrollable body section |
| `footerClassName` | Default footer | Dialog footer section (sticky bottom) |
| `titleClassName` | Default title | Dialog title text style |
| `descriptionClassName` | Default description | Dialog description/subtitle text style |
| `primaryButtonClassName` | Default primary | Primary action button (confirm, save) |
| `secondaryButtonClassName` | Default secondary | Secondary action button (cancel, dismiss) |
| `dangerButtonClassName` | Default danger | Danger action button (delete, destroy) |
| `warningButtonClassName` | Default warning | Warning action button |
| `errorClassName` | Default error | Inline error message text style |
| `inputClassName` | Default input | Text input fields inside dialogs |
| `maxWidth` | `448.0` | Maximum dialog width in logical pixels (a dialog only) |
| `presentation` | `MagicStarterModalPresentation.dialog` | Whether the starter's modals open as a dialog, as a bottom sheet, or as a sheet below `dialogBreakpoint` and a dialog from it (`adaptive`) |
| `dialogBreakpoint` | `'lg'` | The `wind_kit` breakpoint `adaptive` swaps to a dialog from; read by `adaptive` only |
| `headlessBodyClassName` | `'pt-6'` | Top padding of the body of an `MSBottomSheet` drawn as a dialog with no title and no description (by `MSBottomSheet.show`, or in an overlay route under `adaptive`), where the sheet had its drag handle |

### Sheet and dialog drawn apart

`containerClassName` draws both forms. When the design gives them different corners, borders or shadows, set each box on its own:

```dart
MagicStarter.useModalTheme(
  MagicStarter.modalTheme.copyWith(
    sheetContainerClassName:
        'bg-white dark:bg-gray-900 rounded-t-3xl border border-transparent shadow-lg dark:shadow-none',
    handleClassName: 'w-9 h-1 rounded-full mt-3 mb-1 bg-[#6A655E] dark:bg-[#6E7177]',
    dialogContainerClassName:
        'bg-white dark:bg-gray-900 rounded-xl border border-gray-200 dark:border-gray-700',
  ),
);
```

- Each string replaces `containerClassName` whole for its form; the widget adds only `w-full overflow-hidden`.
- Keep a border and a rounded corner in a box with a shadow (`border border-transparent` at the least): without either, Wind clips an `overflow-hidden` box from the outside, which cuts the shadow off.
- Wind has no arbitrary radius (`rounded-t-[18px]` is dropped), and `rounded-t-*` takes only the built-in step names. For 18 px corners change a step in the Wind theme (`WindThemeData(borderRadius: {'3xl': 18})`) and write `rounded-t-3xl` for the sheet and `rounded-3xl` for the dialog. The step changes for the whole app, the support composer included.
- A shadow of your own is a step in the theme's `shadows` (`shadows: {'sheet': [BoxShadow(...)]}`, then `shadow-sheet`).

### Presentation

`presentation: MagicStarterModalPresentation.adaptive` opens every modal the starter opens, and every `MSBottomSheet.show`, as a bottom sheet below `dialogBreakpoint` and as a centred `MSDialog` (at most `maxWidth`) from it: a phone gets the sheet, a desktop window the dialog, from one setting. The screen width is read when a modal opens, so one that is already open keeps its form through a resize; `MSBottomSheet.show(dialogBreakpoint:)` is ignored, and a breakpoint the Wind theme does not carry throws a `StateError` naming `MagicStarterModalTheme.dialogBreakpoint`. Overlay routes (`RouteDefinition.overlay`) follow too: the provider installs a resolver on magic's router (`MagicRoute.useOverlayPresentation`), an `MSBottomSheet` built in a dialog route draws the dialog shell, and under `dialog` or `sheet` an overlay route stays the sheet it has always been.

`presentation: MagicStarterModalPresentation.sheet` opens the starter's modals as the same bottom sheet `MSBottomSheet` draws, at every width (the plan upgrade prompt, which opens through magic's `MagicFeedback.showCustomDialog`, stays a dialog): `MSDialog.show`, `MSConfirmDialog.show` (and its `MagicStarterConfirmDialog` alias), `MagicStarterPasswordConfirmDialog.show`, `MagicStarterStepUpDialog.show` and `MagicStarterTwoFactorModal.show`. `MSBottomSheet.show(dialogBreakpoint:)` then ignores its breakpoint and stays a sheet.

```dart
MagicStarter.useModalTheme(
  MagicStarter.modalTheme.copyWith(
    presentation: MagicStarterModalPresentation.sheet,
  ),
);
```

- Return values do not change: `true` or `false` from a confirm, the proof map or `null` from the step up.
- A sheet is full width on a phone. On a wide screen Flutter's Material 3 default caps it at 640 px; `maxWidth` applies to the dialog only.
- The setting is read when a modal opens. An `MSDialog` widget draws the sheet panel when it is built inside a bottom sheet route, and its dialog shell otherwise, so a dialog a host opens with its own `showDialog` keeps the shell.
- `useWindTheme()` keeps a modal field set before it, `presentation` included. After it, set the field with `MagicStarter.modalTheme.copyWith(...)`, since a fresh `MagicStarterModalTheme` puts the derived colours it omits back on their defaults. `useTheme()` resets the modal theme, so set it after that.

The theme is stored on `MagicStarterManager` as `modalTheme` and reset to defaults by `manager.reset()`. The active theme is read at widget build time, so `useModalTheme()` can be called at any point before a dialog is shown.

> [!TIP]
> Register your modal theme in `AppServiceProvider.boot()` alongside `useNavigationTheme()`. Both follow the same pattern: register once, and every widget reads the tokens at build time.

<a name="sidebar-footer-builder"></a>
## Sidebar Footer Builder

Add a custom widget between the navigation items and the user menu in both the desktop sidebar and mobile drawer:

```dart
MagicStarter.useSidebarFooter((context) {
  return MyVersionBadge();
});
```

The builder receives the current `BuildContext` and should return any widget: a version badge, environment indicator, support link, etc.

When `sidebarFooterBuilder` is `null` (the default), no extra content is rendered between navigation and the user menu.

<a name="header-builder"></a>
## Header Builder

Replace the default app layout header with a custom widget:

```dart
MagicStarter.useHeader((context, isDesktop) {
  return AppHeader(showMenuButton: !isDesktop);
});
```

The builder receives the current `BuildContext` and a `bool isDesktop` flag so the header can adapt between desktop sidebar and mobile drawer layouts.

When `headerBuilder` is `null`, the app layout renders its built-in header with the team selector, the notification bell and the user profile dropdown.

<a name="logout-callback"></a>
## Logout Callback

Override the default logout behaviour to add custom cleanup steps:

```dart
MagicStarter.useLogout(() async {
  await Notify.logoutPush();
  await SocialAuth.signOut();
  await Auth.logout();
  MagicRoute.to('/auth/login');
});
```

When set, `MagicStarter.signOut()` calls this callback instead of `MagicStarterAuthController.instance.logout()`; the profile dropdown's logout item and the handoff's Continue over an open session both sign out through it. This is useful for apps that need to unregister push tokens, sign out of social providers, or perform other cleanup before navigating to the login screen.

When the device's storage refuses to delete the token, `Auth.logout()` ends the session and throws a `MagicVaultException`. Let it through: the person still lands on the login route with a message, see [Logout](../basics/authentication.md#logout). Any other error your callback throws reaches the caller of `signOut()`.

Work that has to happen while the session token still works belongs in a before-logout hook, which runs ahead of both sign-out paths (`MagicStarter.signOut()`, ahead of a custom `onLogout`, and `MagicStarterAuthController.logout()`, ahead of `Auth.logout()`):

```dart
MagicStarter.beforeLogout(() => SocialAuth.signOut());
```

Hooks run in registration order, each isolated and bounded to five seconds (`MagicStarterManager.beforeLogoutTimeout`); one that throws or times out is logged and the next still runs, because a sign-out the user asked for has to happen whatever a hook's network does. The same hook is not added twice. `MagicStarterServiceProvider` registers its token-revoke hook in `boot()`, so a hook your own provider registers after that runs on a revoked token: list the provider whose hook needs the session token before `MagicStarterServiceProvider` in `providers`. A host with its own sign-out button awaits `MagicStarter.signOut()`, which follows the configured `onLogout` flow and its cleanup; a host that deliberately bypasses that flow calls `MagicStarter.manager.runBeforeLogoutHooks()` before its own `Auth.logout()`. A sign-out the app performs on its own, such as magic's `AuthInterceptor` after a failed token refresh, does not run them: the token is already dead. The provider registers two of its own, see [Before-Logout Hooks](service-provider.md#before-logout-hooks).

<a name="login-callback"></a>
## Login Callback

Run custom logic after a fresh sign-in:

```dart
MagicStarter.useLogin(() async {
  await Analytics.identify(Auth.user());
});
```

`MagicStarterServiceProvider` registers an internal listener on magic's `AuthLogin` event (dispatched at the end of `BaseGuard.startSession`) that calls this callback, unawaited, and logs rather than rethrows on failure. It fires for every fresh sign-in path this package ships (password, two-factor challenge, social, guest, and a one-time code by phone or email) and deliberately **not** for a cold-boot restore of a stored session or a team switch: both go through `Auth.restore()`, which dispatches `AuthRestored`, and only once an API sync confirms the user (never offline, never on a failed sync, never without a `userEndpoint` configured); neither path ever dispatches `AuthLogin`.

When `onLogin` is `null` (the default), nothing runs.

<a name="guest-claim-callback"></a>
## Guest Claim Callback

Run custom logic once a guest claim settles:

```dart
MagicStarter.useGuestClaimed((GuestClaimOutcome outcome) async {
  if (outcome == GuestClaimOutcome.claimed) await Library.refresh();
});
```

Also accepted as the `onGuestClaimed` argument of `MagicStarter.bootstrap()`. With the `guest_auth` feature on, the provider's `AuthLogin` and `AuthRestored` listeners claim a pending guest record for a non-guest user and call this callback with every outcome but `none` (`claimed`, `refused`, `promoted`), each of which marks the first sign-in to a real account after a guest session on this device. It runs unawaited and a failure is logged, not rethrown; a sign-in and a restore that share one claim call it once. See [Guest Claim](../basics/authentication.md#guest-claim) for the flow.

When `onGuestClaimed` is `null` (the default), nothing runs.

<a name="analytics-preference-callback"></a>
## Analytics Preference Callback

The starter imports no analytics package. With `features.analytics` on, `applyAnalyticsOptOut` is how the account's "Share usage data" choice reaches the host's own analytics, and `MagicStarterServiceProvider.boot()` throws a `StateError` while it is unset, so a missing hook fails on the first run instead of collecting data for an account that opted out. Install `magic_analytics` (`flutter pub add magic_analytics`, then `dart run magic:dowel plugin:install magic_analytics`, which registers its provider and config) or any analytics package, then set the hook from your `AppServiceProvider.boot()`, either as the `applyAnalyticsOptOut:` argument of `MagicStarter.bootstrap()` or on the manager:

```dart
MagicStarter.manager.applyAnalyticsOptOut = (bool accountOptedOut) {
  return Analytics.setOptOut(accountOptedOut);
};
```

The starter calls it everywhere it applies the account's choice: the cached choice on boot, the answer after a sign-in or restore, a saved switch, and the lift on sign-out (with `false`). It is awaited, and a failure is logged by the caller. The calls run one at a time, in the order the changes were made, so a hook that awaits (a consent lookup, say) never finishes an older change after a newer one; an answer that went stale while it waited, because the account signed out or a newer save was accepted, is dropped without calling the hook. For that reason the hook must not call `MagicStarterAnalyticsPreferenceController.updateAnalyticsPreference` or its device applies (`applyOnDevice`, `applyCachedOnDevice`, `forgetOnDevice`), which would wait on the call it runs inside. A sign-out is safe, including one that a request inside the hook causes through a failed token refresh: its lift joins the queue behind the hook and `Auth.logout()` does not wait for it. A save that arrives while a slow hook is running waits for that hook. A host with its own reason to stay opted out, such as a device-level consent refusal, combines the two there; otherwise the account's choice would overwrite the host's own opt-out:

```dart
MagicStarter.manager.applyAnalyticsOptOut = (bool accountOptedOut) async {
  await Analytics.setOptOut(accountOptedOut || await deviceRefusedConsent());
};
```

Run custom logic after the user changes the account's "Share usage data" choice:

```dart
MagicStarter.manager.onAnalyticsPreferenceChanged = (bool optedOut) async {
  if (optedOut) return;

  await Analytics.identify(Auth.user()!.get<String>('uuid')!);
};
```

With the `analytics` feature on, `MagicStarterAnalyticsPreferenceController.updateAnalyticsPreference` calls it once the backend accepted the change and the device applied it (the `applyAnalyticsOptOut` hook and the vault copy). `magic_analytics` drops `identify`, `setUserProperties` and `setDefaultParams` while opted out, so this is where a host re-applies them. It is not called when the starter applies the account's choice on boot or after a sign-in or restore, since nothing changed then. It is awaited, and a failure is logged rather than rethrown; the save still counts.

When `onAnalyticsPreferenceChanged` is `null` (the default), nothing runs.

<a name="locale-application"></a>
## Locale Application

`MagicStarterServiceProvider` also applies a signed-in user's saved `locale` attribute to the running app automatically, so a Turkish account does not land on an English shell until its next cold boot. Configured with `magic_starter.localization.apply_user_locale` (default `true`):

```dart
Map<String, dynamic> get magicStarterConfig => {
  'magic_starter': {
    'localization': {'apply_user_locale': false}, // opt out
    // ...
  },
};
```

A named static listener on `Auth.stateNotifier`, plus one immediate "once, now" read in `boot()` for the ordinary cold-boot case, reads `Auth.user()?.get<String>('locale')` and hands any non-empty value to `MagicStarterManager.applyLocale()`, the same method a [profile save](../basics/profile.md) calls once it changed the language. `applyLocale()` holds a single pending target: whichever call reaches it first for a given locale wins, and a same-frame second call for the same target is a no-op, so a profile save (which itself calls `Auth.restore()` and so wakes this listener too) still issues exactly one `Lang.setLocale()` call however long the catalogue load takes.

When `Auth.check()` is `false`, the user carries no `locale`, or the toggle is off, nothing happens.

`applyLocale()` returns before the switch happens. `pendingLocaleSwitch` is `null` when no switch is pending or running, and otherwise a future that completes once none is, for a sentence that has to be read from the catalogue the app ends up with:

```dart
MagicStarter.manager.applyLocale('tr');

final switching = MagicStarter.manager.pendingLocaleSwitch;
if (switching != null) await switching;

Magic.toast(trans('profile.updated'));
```

It waits for a switch asked for while another loads, completes without an error when a catalogue fails to load (the old language stays), and `reset()` completes it without switching. `Magic.reload()` has unmounted the views by then, so check `mounted` before touching a widget's state.

<a name="time-zone"></a>
## Time Zone

The starter shows a time in the device's zone. An app that keeps a zone per account gives its own:

```dart
MagicStarter.useTimeZone(
  (at) => Carbon.fromDateTime(at).setTimezone(accountZone).toDateTime,
);
```

The resolver is handed an instant in UTC and answers the date and clock reading to draw. It is read each time a time is drawn: support messages and threads, the changelog, the suspension page and the billing dates. A date without a time of day is not moved. Answer `at.toLocal()` where the account has no valid zone, since `setTimezone` leaves a time in UTC for a name it does not know. A view of your own draws an instant with `MagicStarter.inTimeZone(at)`, and a value that may be a bare date with `MagicStarter.dateInTimeZone(at)`. Without a resolver the billing dates stay as the billing service wrote them, and every other time is `toLocal()`.

The notification screens belong to `magic_notifications` and do not follow it.

<a name="unified-theme"></a>
## Unified Theme

`MagicStarterTheme` wraps every sub-theme object into a single configuration. Host apps can set the entire visual identity in one call, then selectively override individual sub-themes afterward:

```dart
MagicStarter.useTheme(
  MagicStarterTheme(
    navigation: MagicStarterNavigationTheme(
      activeItemClassName: 'active:text-amber-500 active:bg-amber-500/10',
    ),
    form: MagicStarterFormTheme(
      inputClassName: 'rounded-xl border-2 border-zinc-700',
    ),
    card: MagicStarterCardTheme(
      surfaceClassName: 'bg-zinc-50 dark:bg-zinc-900',
    ),
  ),
);

// Override just one sub-theme after unified set
MagicStarter.useAuthTheme(
  MagicStarterAuthTheme(cardClassName: 'rounded-3xl bg-zinc-900 p-8'),
);
```

The unified theme supports `copyWith()` for partial overrides:

```dart
final customTheme = MagicStarter.theme.copyWith(
  form: MagicStarterFormTheme(inputClassName: 'rounded-xl'),
);
MagicStarter.useTheme(customTheme);
```

The manager maintains bidirectional sync: the `theme` getter constructs a `MagicStarterTheme` from the individual fields, while the `theme` setter distributes each sub-theme to its respective field, so `useTheme()` and the individual `use*Theme()` methods work together. Call the unified one first: a later `use*Theme()` replaces only its own sub-theme.

| Sub-theme | Class | Facade getter/setter |
|:----------|:------|:--------------------|
| Navigation | `MagicStarterNavigationTheme` | `useNavigationTheme()` / `navigationTheme` |
| Modal | `MagicStarterModalTheme` | `useModalTheme()` / `modalTheme` |
| Form | `MagicStarterFormTheme` | `useFormTheme()` / `formTheme` |
| Auth | `MagicStarterAuthTheme` | `useAuthTheme()` / `authTheme` |
| Card | `MagicStarterCardTheme` | `useCardTheme()` / `cardTheme` |
| Page Header | `MagicStarterPageHeaderTheme` | `usePageHeaderTheme()` / `pageHeaderTheme` |
| Layout | `MagicStarterLayoutTheme` | `useLayoutTheme()` / `layoutTheme` |
| Dropdown | `MagicStarterDropdownTheme` | `useDropdownTheme()` / `dropdownTheme` |
| Button | `MagicStarterButtonTheme` | `useButtonTheme()` / `buttonTheme` |
| Field | `MagicStarterFieldTheme` | `useFieldTheme()` / `fieldTheme` |
| Menu | `MagicStarterMenuTheme` | `useMenuTheme()` / `menuTheme` |
| Device sign-in | `MagicStarterDeviceTheme` | `useDeviceTheme()` / `deviceTheme` |
| Settings list | `MagicStarterSettingsTheme` | `useSettingsTheme()` / `settingsTheme` |

All sub-theme classes live in `lib/src/configuration/magic_starter_theme.dart`.

<a name="form-theme"></a>
## Form Theme

`MagicStarterFormTheme` overrides the class names for form inputs, labels, placeholders, buttons, links, and checkboxes across all auth and profile forms.

```dart
MagicStarter.useFormTheme(
  MagicStarterFormTheme(
    inputClassName: 'w-full px-4 py-4 rounded-xl bg-zinc-900 border border-zinc-700 text-white',
    primaryButtonClassName: 'w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold',
  ),
);
```

`focusRingClassName` is the focus ring of the auth screens' small controls: the password eye, a checkbox box, the theme toggle and every inline text link. Each token carries the `focus:` prefix and lights while the control holds keyboard focus, without adding a Tab stop. Left out, it is a 2 px ring with `rounded-lg` corners in the colour of `bg-primary` (a `ring-primary` alias, or a `ringColor` of your own on the theme, overrides it), which the screens read through `focusRingOf(context)`; a string you set is drawn as written; a checkbox box keeps its own corner radius, and `''` turns the ring off.

`inputFocusClassName` is the focus class of the auth screens' text fields (sign in, register, forgot and reset password, one-time code, two-factor challenge). It is appended to `inputClassName` through `authInputClassName`, so a host whose input string has no `focus:` tokens sets the ring once here: `MagicStarter.useFormTheme(MagicStarter.formTheme.copyWith(inputFocusClassName: 'focus:ring-2 focus:ring-primary-500 dark:focus:ring-primary-400'))`. It defaults to `''`, which leaves a field as `inputClassName` draws it, and the profile, settings and team forms never read it.

`useFormTheme()` assigns the whole struct, so every field you leave out goes back to its default, including the ones `useWindTheme()` derived. To change one string and keep the rest, copy the active theme. Every sub-theme has the same `copyWith`:

```dart
MagicStarter.useFormTheme(
  MagicStarter.formTheme.copyWith(inputClassName: 'w-full py-[11px] ...'),
);
MagicStarter.useModalTheme(
  MagicStarter.modalTheme.copyWith(inputClassName: 'w-full py-[11px] ...'),
);
```

<a name="auth-theme"></a>
## Auth Theme

`MagicStarterAuthTheme` overrides the class names for the auth form card, title, subtitle, error banner, social divider, and link styles on login/register/forgot/reset pages.

The forgot-password sent page takes its heading from `titleClassName`, unless `sentTitleClassName` is set, and its own parts from four fields: `sentEmailClassName` (the masked address, `text-base font-semibold` in the shipped greys), `sentNoteClassName` (where the link went and how long it lasts, `text-sm` muted), `sentHintClassName` (the junk-folder hint, `text-xs` muted) and `resendButtonClassName` (`w-full`, on a `ButtonIntent.ghost` button whose fill is the button theme's). `copyWith` and `useWindTheme()` carry them like the other auth fields. The sent page's mark, body and buttons have the layout fields in the table below (`sentMark*`, `sentBodyClassName`, `sentActionsClassName`, `sentPrimaryButtonClassName`), separate from the reset password success mark.

```dart
MagicStarter.useAuthTheme(
  MagicStarterAuthTheme(
    cardClassName: 'rounded-3xl bg-zinc-900 border border-zinc-700 p-8',
    titleClassName: 'text-3xl font-black text-white text-center',
  ),
);
```

The remaining fields style the parts of the sign-in, register, forgot password and reset password screens a host lays out per device. Each default is the class the screen drew before the field existed, so a host that sets none of them sees no change.

| Field | Default | Styles |
|:------|:--------|:-------|
| `themeToggleRowClassName` | `'w-full flex flex-row justify-end mb-2'` | The row holding the theme toggle on every auth card; `hidden` removes the toggle and its focus stop |
| `registerFieldsClassName` | `'flex flex-col items-stretch gap-4'` | The box around the register fields, each field one child, so a `grid` lays them in columns |
| `legalClassName` | `'flex flex-row justify-center gap-1 wrap'` | The register terms line; its `justify-*` aligns the wrapped words |
| `legalTextClassName` | `'text-xs text-fg-muted'` | The lead sentence and the "and" of the terms line |
| `legalLinkClassName` | `'text-xs font-semibold text-primary dark:text-primary/80'` | The terms and privacy links |
| `linkRowClassName` | `'flex flex-col items-center'` | The text link row under the register form and the forgot password form |
| `linkRowContentClassName` | `'wrap justify-center gap-x-1'` | The two labels of the register link row, on two lines when they do not fit; the focus ring is appended |
| `submitButtonClassName` | `null` | The submit button of the sign-in, register, forgot password and reset password forms; null draws `formTheme.primaryButtonClassName` |
| `submitContainerClassName` | `'flex flex-col items-stretch'` | The box around that button on the sign-in, register, forgot password and reset password forms; its `items-*` sets the button's width |
| `loginSubmitButtonClassName` | `null` | The submit button of the sign-in form alone; null draws `submitButtonClassName`, then `formTheme.primaryButtonClassName` |
| `loginSubmitContainerClassName` | `null` | The box around the sign-in form's submit alone; null draws `submitContainerClassName` |
| `successMarkClassName` | `'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 flex items-center justify-center'` | The circle around the check on the reset password success state |
| `successMarkIconClassName` | `'text-[32px] text-green-600 dark:text-green-400'` | The check icon; its text size is the icon size |
| `successMessageClassName` | `'text-sm text-fg-muted text-center'` | The sentence under the mark of the reset password success state; the forgot password sent page styles its text with the `sent*ClassName` fields |
| `sentMarkClassName` | `'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 flex items-center justify-center'` | The circle at the top of the forgot password sent page; its size is the mark's size |
| `sentMarkIconClassName` | `'text-[32px] text-green-600 dark:text-green-400'` | The glyph inside the sent mark; its text size is the glyph's size |
| `sentMarkIcon` | `Icons.check_circle_outline` | The glyph itself, an `IconData`: pass `Icons.mail_outline` for an envelope |
| `sentTitleClassName` | `null` | The sent page's heading; null draws `titleClassName` |
| `sentBodyClassName` | `'flex flex-col items-center gap-3'` | The column around the sent page's mark, heading and sentences |
| `sentActionsClassName` | `'flex flex-col items-stretch gap-3'` | The box around the "Back to Sign In" and "Resend" buttons; its `items-*` sets their width, so leave `w-full` out of the button strings when it lays them in a row |
| `sentPrimaryButtonClassName` | `null` | The "Back to Sign In" button; null draws `formTheme.primaryButtonClassName` |

The `tv:` variant reaches a television, so one theme serves every device. This one hides the toggle on a phone and a television, puts the register fields in two columns there, and starts the terms line, the link rows and a button of its own width at the form edge:

```dart
MagicStarter.useAuthTheme(
  MagicStarter.authTheme.copyWith(
    themeToggleRowClassName:
        'hidden md:flex w-full flex-row justify-end mb-2 tv:hidden',
    registerFieldsClassName:
        'flex flex-col items-stretch gap-4 '
        'tv:grid tv:grid-cols-2 tv:items-start tv:gap-x-8',
    legalClassName: 'wrap justify-center tv:justify-start gap-1',
    linkRowClassName: 'flex flex-col items-center tv:items-start',
    linkRowContentClassName: 'wrap justify-center tv:justify-start gap-x-1',
    submitContainerClassName: 'flex flex-col items-stretch tv:items-start',
    submitButtonClassName:
        'tv:min-w-[360px] bg-primary hover:bg-primary/80 text-on-primary',
  ),
);
```

Leave `w-full` out of `submitButtonClassName`: the container already stretches the button, and Wind has no utility that undoes `w-full` on one device. A wrapping link row needs a column in `linkRowClassName`, because a `flex-row` row hands its content an unbounded width. Under a `grid` in `registerFieldsClassName`, `items-start` leaves each cell its own height, while `items-stretch` makes every cell of a row as tall as the tallest, so a field showing a validation error also lengthens the cell beside it. `useWindTheme()` derives none of these fields; it keeps the host's value or the default.

The forgot-password sent page follows the same rule. Each of its two buttons sits in a bare box, so `sentActionsClassName` sets their width: stacked and full width on a phone, side by side at their own width on a television. The 24 px between the sentences and the buttons is a fixed spacer, so the row needs no top margin of its own:

```dart
MagicStarter.useAuthTheme(
  MagicStarter.authTheme.copyWith(
    sentMarkIcon: Icons.mail_outline,
    sentMarkClassName:
        'w-16 h-16 tv:w-32 tv:h-32 rounded-full bg-primary/10 '
        'flex items-center justify-center',
    sentMarkIconClassName: 'text-[32px] tv:text-[52px] text-primary',
    sentTitleClassName: 'text-2xl tv:text-[40px] font-bold text-fg text-center',
    sentActionsClassName:
        'flex flex-col items-stretch gap-3 '
        'tv:flex-row tv:justify-center tv:items-center tv:gap-4',
    sentPrimaryButtonClassName: 'bg-primary text-on-primary tv:px-8',
    resendButtonClassName: 'tv:px-8',
  ),
);
```

The sign-in and register forms draw their social sign-in block (on while social login is on and a bridge is set) in one of two places: under the submit, a divider over the provider buttons, or above the fields, the buttons over a divider. Both boxes are in the tree and Wind's `hidden` removes either one, so their classes pick the place per breakpoint:

| Field | Default | Styles |
|:------|:--------|:-------|
| `socialAboveFieldsClassName` | `'hidden'` | The block above the fields |
| `socialBelowSubmitClassName` | `'flex flex-col items-stretch'` | The block under the submit |
| `socialAboveFieldsDividerLabelKey` | `'auth.or_continue_with'` | The translation key of the divider under the buttons above the fields |
| `socialBelowSubmitDividerLabelKey` | `'auth.or_continue_with'` | The translation key of the divider over the buttons under the submit |

This puts the buttons over the form on a phone, with a divider that reads as a lead into the email form, and under it from `md` up. Hide one block wherever the other shows, or the buttons are drawn twice; the key is the host's to define in its language files:

```dart
MagicStarter.useAuthTheme(
  MagicStarter.authTheme.copyWith(
    socialAboveFieldsClassName: 'flex flex-col items-stretch md:hidden',
    socialBelowSubmitClassName: 'hidden md:flex flex-col items-stretch',
    socialAboveFieldsDividerLabelKey: 'auth.or_with_email',
  ),
);
```

<a name="card-theme"></a>
## Card Theme

`MagicStarterCardTheme` overrides the class names for `MSCard` variant backgrounds, border radius, padding, and title styles.

```dart
MagicStarter.useCardTheme(
  MagicStarterCardTheme(
    surfaceClassName: 'bg-zinc-900 border border-zinc-700',
    borderRadius: 'rounded-xl',
  ),
);
```

<a name="page-header-theme"></a>
## Page Header Theme

`MagicStarterPageHeaderTheme` overrides the class names for the `MSPageHeader` container, title, subtitle, action container and compact bar, plus two layout switches.

```dart
MagicStarter.usePageHeaderTheme(
  MagicStarterPageHeaderTheme(
    titleClassName: 'text-3xl font-black text-white',
  ),
);
```

### `inlineActions`, and the one combination that overflows

The header stacks below `sm` and lays out as a row above it. An app that wants a
row at EVERY width, so a phone header keeps its action beside the title instead
of dropping it under the subtitle, overrides `containerClassName`:

```dart
MagicStarter.usePageHeaderTheme(
  const MagicStarterPageHeaderTheme(
    containerClassName: 'w-full flex flex-row items-start justify-between gap-3 ...',
    // Required with the override above, and easy to miss.
    inlineActions: true,
  ),
);
```

**Setting the container alone overflows.** `inlineActions` does two things: it
selects `containerInlineClassName`, and it gives the title row `flex-1 min-w-0`
instead of `sm:flex-1`. Without the second half the title column is
`flex-initial`, a loose fit, so a long title takes its intrinsic width and runs
past the actions rather than shrinking. `line-clamp-2` on the title does not
help, for the same reason `truncate` does not without a constrained box.

`MSPageHeader.inlineActions` is `bool?` and defaults to this field, so a single
screen can still opt in or out with the argument. `MSPageScaffold.inlineActions`
hands the same choice to the header it builds.

### Large title

`largeTitle: true` makes every `MSPageHeader` a large title and every
`MSPageScaffold` collapse it into a compact bar on scroll, the starter's own
pages included. A widget argument still wins (`size:` on the header,
`largeTitle:` on the scaffold).

```dart
MagicStarter.usePageHeaderTheme(
  const MagicStarterPageHeaderTheme(
    largeTitle: true,
    largeTitleClassName: 'text-4xl lg:text-3xl font-bold text-fg',
    compactBarClassName: 'px-2 bg-white/80 dark:bg-gray-900/80 border-b border-color-border',
    compactBarOpaqueClassName: 'px-2 bg-surface-container border-b border-color-border',
    compactTitleClassName: 'text-base font-semibold text-fg truncate',
    compactBarBlurSigma: 24,
  ),
);
```

The large title follows the reader's text size only up to `largeTitleMaxScale`
(`1.5` by default, `1` or more): it is big already, so it grows less than the
body text. A single word that is still wider than the title's room shrinks the
whole title until the word fits, below the unscaled size if it has to, so a
line never breaks inside a word. Words that fit wrap between words as the
title's class says, the two lines of `line-clamp-2` by default. A
`largeTitleClassName` that keeps the title on one line (`truncate`,
`line-clamp-1`) cuts it at its end instead, one with a width of its own
(`max-w-*`) or `selectable` can still break inside a word, and a percentage
padding belongs on `containerClassName`, or on `containerInlineClassName` with
`inlineActions`. The subtitle, the actions and the regular title scale as the
reader set them.

The compact bar title stops at `compactTitleMaxScale` (`1.2` by default, `1` or
more): the bar keeps its 44 pt height and one line, so a title that grew with
the reader's size would lose its end. One still too wide at that size is cut
with an ellipsis, as the default `compactTitleClassName` says (keep `truncate`
in your own), and a screen reader hears it whole.

The bar is glass: `compactBarClassName` should be translucent, and
`compactBarBlurSigma` blurs what scrolls under it (`0` adds no blur layer).
Under high contrast (`MediaQuery.highContrast`, iOS Increase Contrast) it paints
`compactBarOpaqueClassName` with no blur. A semantic alias carries no opacity
step, so `MagicStarterTheme.fromWind` sets both fills to the opaque
`bg-surface-container`; a host after glass passes its own translucent fill.

<a name="host-page-chrome"></a>
### Host-owned page chrome

`manager.pageChrome` is a `MagicStarterPageChrome`, a `ChangeNotifier` that lives
as long as the manager (`reset()` clears it, it does not replace it). A host that
draws the page title and back control in its own bar registers a predicate:

```dart
MagicStarter.useHostPageChrome((context) => MediaQuery.sizeOf(context).width < 768);
```

Wherever it answers true, `MSPageHeader` draws only its `actions` (right aligned,
nothing at all without them, no heading role) and reports a
`MagicStarterPageChromeEntry` (`title`, `subtitle`, `backLabel`, `backFallback`,
value equality) keyed by its own state; `MSPageScaffold` then builds neither the
large title nor the compact bar. The predicate gets a context inside the page and
is asked again when its dependencies (the `MediaQuery` it reads) or the header's
widget change. A header reports only while its `ModalRoute` is the current one:
it withdraws when a route is pushed over it and the moment its own route is
popped, before the exit transition ends, and reports again when the page above
is popped. So `current` names the top page, and is null when that page has no
`MSPageHeader`. A header under no route reports whenever the predicate answers
true.

Every starter page follows it, the two `magic_notifications` screens included:
the starter mounts the inbox and the preferences with a `headerBuilder` that
draws their header as an `MSPageHeader` (`lib/src/routes/notification_routes.dart`),
so the inbox reports its title and keeps its mark-all-as-read action, and the
preferences report the settings hub as their `backFallback`.

| Member | Contract |
|:-------|:---------|
| `hostOwns(context)` | The predicate's answer; `false` while none is registered |
| `current` | The entry of the owner whose first report is the most recent; an update keeps its place, so the older of two pages mounted together under an instant swap neither takes over nor clears the newer one when it withdraws |
| `report(owner, entry)` / `withdraw(owner)` | Called by the header from `didChangeDependencies`, `didUpdateWidget` and `dispose`, and `withdraw` also when its route is popped; it reports only while its route is current |
| listeners | Notified after the frame in which `current` changed, never during a build; a change undone within the frame notifies nobody |

The host's bar listens and goes back with the fallback the page reported:

```dart
ListenableBuilder(listenable: MagicStarter.pageChrome, builder: (context, _) {
  final MagicStarterPageChromeEntry? entry = MagicStarter.pageChrome.current;
  return TopBar(title: entry?.title, onBack: () => MagicRoute.back(fallback: entry?.backFallback));
});
```

<a name="layout-theme"></a>
## Layout Theme

`MagicStarterLayoutTheme` overrides `wind_kit` class names and dimensions for the app layout shell: sidebar, header, the content area and its background, drawer background, brand bar, and bottom navigation. It also carries the two breakpoints and the compact width that decide when the sidebar appears and when it renders as an icon rail.

```dart
MagicStarter.useLayoutTheme(
  MagicStarterLayoutTheme(
    sidebarWidth: 280,
    sidebarClassName: 'h-full flex flex-col bg-zinc-900 border-r border-zinc-700',
    contentBackgroundLightColor: 'zinc',
    contentBackgroundLightShade: 50,
  ),
);
```

<a name="page-geometry"></a>
## Page Geometry

`pageContainerClassName` is the `wind_kit` geometry every page in the app shares: the width cap, the horizontal edge margins, and the vertical rhythm. `MSPageContainer` reads it, and `MSPageScaffold` composes `MSPageContainer`, so every page in this package and every page in the host app resolve to the same numbers.

```dart
// In AppServiceProvider.boot()
MagicStarter.manager.pageContainerClassName =
    'max-w-6xl px-4 sm:px-5 lg:px-8 pt-6 sm:pt-8 pb-24';
```

The geometry belongs to the host, not to this package. Magic Starter's account pages render inside the host's own shell (see [Layout Theme](#layout-theme) and the `layout.app` view key), so a width chosen here is a guess about someone else's layout. Set one geometry and every page, starter-owned or host-owned, lines up by construction.

Carry the whole geometry in the one string. A cap that agrees while the padding does not still reads as two different pages.

It defaults to `MagicStarterManager.defaultPageContainerClassName` (`max-w-7xl px-4 lg:px-8 pt-6 sm:pt-8 pb-16`), so an app that configures nothing still gets a complete, capped, edge-padded page.

> [!NOTE]
> The vertical padding matters as much as the cap. The app layout's content region is a bare scroll view with no padding of its own, so a geometry with no `pt-*` glues the page header to the top edge of the viewport. If the host floats anything over its content region (a FAB, for instance), the bottom pad has to clear it.

`pageSectionsClassName` does the same for the sections column of `MSPageScaffold`, which stands 24 px under the header with 24 px between its sections (`mt-6 gap-6`). It is empty by default and is appended to those classes, before a page's own `childrenClassName`:

```dart
// In AppServiceProvider.boot(): every page starts 16 px under its header.
MagicStarter.manager.pageSectionsClassName = 'mt-4';
```

Per-page tuning goes through `MSPageContainer`'s `className`, which is appended after the shared geometry:

```dart
MSPageContainer(
  className: 'pb-0', // This page ends with its own footer bar.
  child: pageBody,
)
```

<a name="view-registry-integration"></a>
## View Registry Integration

The manager holds a private `MagicStarterViewRegistry` instance, exposed via the `view` getter:

```dart
final MagicStarterViewRegistry _viewRegistry = MagicStarterViewRegistry();

MagicStarterViewRegistry get view => _viewRegistry;
```

The facade provides a shortcut: `MagicStarter.view` delegates to `manager.view`. All view and layout registration, lookup, and building flows through this single registry instance.

> [!TIP]
> Register overrides in your `AppServiceProvider.boot()`. `register()` on the registry replaces a key, and `registerDefaultViews()` skips keys that already exist, so an override wins in either order. The registry API is in [View Registry](view-registry.md).

<a name="default-views"></a>
## Default Views

`registerDefaultViews()` runs in the constructor and fills the registry with the package's views, layouts and modals. It registers a key only when it is absent, so an override registered earlier is never replaced. A view whose feature is off is not registered:

| Key | View | Registered when |
|:----|:-----|:----------------|
| `auth.login`, `auth.register`, `auth.forgot_password`, `auth.reset_password` | `MagicStarterLoginView`, `MagicStarterRegisterView`, `MagicStarterForgotPasswordView`, `MagicStarterResetPasswordView` | Always |
| `auth.verify_email`, `auth.verify_email_notice` | `MagicStarterVerifyEmailView`, `MagicStarterVerifyEmailNoticeView` | `hasEmailVerificationFeatures()` |
| `auth.two_factor_challenge` | `MagicStarterTwoFactorChallengeView` | `hasTwoFactorChallengeFeatures()` |
| `auth.pending_sign_up`, `auth.verify_sign_up` | `MagicStarterPendingSignUpView`, `MagicStarterVerifySignUpView` | `hasRegistrationFeatures()` |
| `auth.social_link`, `auth.confirm_social_link` | `MagicStarterSocialLinkView`, `MagicStarterConfirmSocialLinkView` | `hasSocialLoginFeatures()` |
| `auth.handoff` | `MagicStarterHandoffView` | `hasHandoffFeatures()` |
| `auth.device_code`, `auth.device_approve` | `MagicStarterDeviceCodeView`, `MagicStarterDeviceApproveView` | `hasDeviceCodeFeatures()` |
| `auth.otp_verify` | `MagicStarterOtpVerifyView` | `hasPhoneOtpFeatures()` or `hasEmailOtpFeatures()` |
| `settings.hub`, `profile.profile`, `settings.appearance`, `settings.security.password` | `MagicStarterSettingsHubView`, `MagicStarterProfileSubPageView`, `MagicStarterAppearanceView`, `MagicStarterPasswordView` | Always |
| `settings.language` | `MagicStarterLanguageView` | `hasExtendedProfileFeatures()` |
| `settings.timezone` | `MagicStarterTimezoneView` | `hasTimezoneFeatures()` |
| `settings.newsletter` | `MagicStarterNewsletterView` (Email & privacy) | `hasNewsletterFeatures()` or `hasAnalyticsFeatures()` |
| `settings.changelog` | `MagicStarterChangelogView` | `hasReleasesFeatures()` |
| `app_update.required` | `MagicStarterRequiredUpdateView` | `hasRequiredUpdateFeatures()` |
| `account.suspended` | `MagicStarterSuspendedView` | `hasSuspensionFeatures()` |
| `remote_config.switched_off`, `remote_config.announcements` | `MagicStarterSwitchedOffView`, `MagicStarterAnnouncementsView` | `hasRemoteConfigFeatures()` |
| `settings.security.two_factor` | `MagicStarterTwoFactorView` | `hasTwoFactorFeatures()` |
| `settings.security.sessions` | `MagicStarterSessionsView` | `hasSessionsFeatures()` |
| `settings.security.connected_accounts` | `MagicStarterConnectedAccountsView` | `hasSocialLoginFeatures()` |
| `teams.create`, `teams.settings`, `teams.invitation_accept` | `MagicStarterTeamCreateView`, `MagicStarterTeamSettingsView`, `MagicStarterTeamInvitationAcceptView` | `hasTeamFeatures()` |
| `teams.billing` | `MagicStarterBillingView` | `hasBillingFeatures()` |
| `support.index`, `support.create`, `support.thread` | `MagicStarterSupportIndexView`, `MagicStarterSupportCreateView`, `MagicStarterSupportThreadView` | `hasSupportFeatures()` |
| `support.help`, `support.article` | `MagicStarterSupportHelpView`, `MagicStarterSupportArticleView` | `hasSupportFeatures()` |
| `support.feedback` | `MagicStarterFeedbackView` | `hasSupportFeatures()` and `hasSupportFeedbackFeatures()` |
| `support.chat`, `support.chat_panel` | `MagicStarterSupportChatLauncher`, `MagicStarterSupportChatPanel` | `hasSupportFeatures()` and `hasSupportChatFeatures()` |

`notifications.list` and `notifications.preferences` are not among them. Both screens live on `magic_notifications`'s own `Notify.view`, which `registerMagicStarterNotificationRoutes()` re-registers wrapped in this package's page geometry; see [Notifications](../basics/notifications.md). The default layout and modal keys are in [View Registry](view-registry.md).

<a name="magicstarter-facade"></a>
## MagicStarter Facade

`MagicStarter` is a static class (private constructor `MagicStarter._()`) that delegates every call to the manager singleton. It is the API host apps use:

| Facade method | Does |
|:--------------|:-----|
| `MagicStarter.bootstrap(...)` | Registers the identity contract (user factory, logout, locales, optional login and guest-claim callbacks, optional team trio) in one call |
| `MagicStarter.useUserModel(factory)` | `manager.userFactory = factory` |
| `MagicStarter.createUser(data)` | `manager.userFactory(data)` |
| `MagicStarter.useTeamResolver(...)` | `manager.teamResolver = config` |
| `MagicStarter.switchTeam(id)`, `MagicStarter.currentTeamId()` | Switch the active team, read its id |
| `MagicStarter.useNavigation(...)` | `manager.navigationConfig = config` |
| `MagicStarter.useTheme(theme)` | `manager.theme = theme` (sets every sub-theme) |
| `MagicStarter.useWindTheme(windTheme)` | `manager.applyWindTheme(windTheme)`: derives the colour-bearing sub-themes from a `WindThemeData` and keeps the fields the host set; see [wind_kit Theme Adoption](../guides/wind-theme-adoption.md) |
| `MagicStarter.useNavigationTheme(theme)` | `manager.navigationTheme = theme` |
| `MagicStarter.useModalTheme(theme)` | `manager.modalTheme = theme` |
| `MagicStarter.useFormTheme(theme)` | `manager.formTheme = theme` |
| `MagicStarter.useAuthTheme(theme)` | `manager.authTheme = theme` |
| `MagicStarter.useCardTheme(theme)` | `manager.cardTheme = theme` |
| `MagicStarter.usePageHeaderTheme(theme)` | `manager.pageHeaderTheme = theme` |
| `MagicStarter.useHostPageChrome(owns)` | `manager.pageChrome.ownsWhen = owns` |
| `MagicStarter.pageChrome` | `manager.pageChrome` |
| `MagicStarter.useLayoutTheme(theme)` | `manager.layoutTheme = theme` |
| `MagicStarter.useDropdownTheme(theme)` | `manager.dropdownTheme = theme` |
| `MagicStarter.useButtonTheme(theme)` | `manager.buttonTheme = theme` |
| `MagicStarter.useFieldTheme(theme)` | `manager.fieldTheme = theme` |
| `MagicStarter.useMenuTheme(theme)` | `manager.menuTheme = theme`: the panel and rows of `MSDropdownMenu`, the popup and options of the selects, see [Menu Theme](../guides/wind-theme-adoption.md#menu-theme) |
| `MagicStarter.useDeviceTheme(theme)` | `manager.deviceTheme = theme`: the classNames and layout of the device-code and approval screens (the QR centre mark, the status row, action intent and width, the text column, the signed-in avatar, the approver's identity, the warning banner, fact glyphs, the decision row, the code field, the two-column approval page and the two-line approval), see [Device-Code Sign-In](../basics/device-code-sign-in.md#theming-the-screens) |
| `MagicStarter.useSettingsTheme(theme)` | `manager.settingsTheme = theme`: the size, type and selected look of `MSSettingsRow` and `MSSettingsNavRow`, the radius and captions of `MSSettingsSection`, see [Components](../basics/components.md#settings-list-theme) |
| `MagicStarter.useSidebarFooter(builder)` | `manager.sidebarFooterBuilder = builder` |
| `MagicStarter.useHeader(builder)` | `manager.headerBuilder = builder` |
| `MagicStarter.useLogout(callback)` | `manager.onLogout = callback` |
| `MagicStarter.beforeLogout(hook)` | Adds a before-logout hook |
| `MagicStarter.signOut()` | `manager.signOut()`: the hooks once, then `onLogout` or `MagicStarterAuthController.instance.logout()` |
| `MagicStarter.hasUnfinishedSignOut()` | Whether a sign-out did not finish on this device and nobody signed in since, see [Logout](../basics/authentication.md#logout) |
| `MagicStarter.isGuest()` | `Auth.user()?.get<bool>('is_guest') ?? false` |
| `MagicStarter.requiresEmailVerification()` | The user's `requires_email_verification`, `false` without the field and while `email_verification` is off |
| `MagicStarter.useLogin(callback)` | `manager.onLogin = callback` |
| `MagicStarter.useGuestClaimed(callback)` | `manager.onGuestClaimed = callback` |
| `MagicStarter.useSocialAuth(socialAuth)` | `manager.socialAuth = socialAuth` |
| `MagicStarter.usePageContext(provider)` | `manager.pageContextProvider = provider`: what the customer is looking at, sent with each support message (see [Support](../basics/support.md)) |
| `MagicStarter.useLocaleOptions(locales)` | `manager.localeOptions = options` |
| `MagicStarter.useTimeZone(resolver)` | `manager.timeZoneResolver = resolver`, see [Time Zone](#time-zone) |
| `MagicStarter.inTimeZone(at)` | `manager.inTimeZone(at)`: `at` as a screen shows it |
| `MagicStarter.dateInTimeZone(at)` | `manager.dateInTimeZone(at)`: the same, leaving a date without a time of day as it is |
| `MagicStarter.useGuestAuthEntry(builder)` | `manager.guestAuthEntryBuilder = builder` (stored only: no starter screen reads it) |
| `MagicStarter.useCodeSurface(builder)` | `manager.codeSurfaceBuilder = builder`: the widget around every surface that takes or shows a one-time or a recovery code, except the device-code page of a television, see [Code Surfaces](../basics/authentication.md#code-surfaces) |
| `MagicStarter.codeSurface(child)` | `child` inside that wrapper, or as it is without one, for a view of your own |
| `MagicStarter.useNewsletterLabel(label)` | `manager.newsletterLabel = label` (read by the register view as its newsletter checkbox label, not by the profile newsletter page) |
| `MagicStarter.view` | `manager.view` |
| `MagicStarter.isReady` | `manager.isReady` |

The `reset()` method on the manager restores every property to its default, clears the view registry and registers the default views again. Tests call it in `setUp()` for isolation.

<a name="related-documentation"></a>
## Related Documentation

- [Service Provider](service-provider.md): binds the manager and registers the Gate abilities.
- [View Registry](view-registry.md): the string-keyed view factory the manager holds.
- [Installation](../getting-started/installation.md): `MagicStarter.bootstrap()` in the host's `AppServiceProvider`.
- [Views and Layouts](../basics/views-and-layouts.md): the app shell the layout theme styles.
- [Magic service container](https://anilcancakir.com/magic/docs/architecture/service-container): singleton and factory bindings.
