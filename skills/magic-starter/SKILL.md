---
name: magic-starter
description: "Build with magic_starter: opt-in Magic screens for sign-in, settings, teams, billing and support, plus the view registry."
version: 2.14.1
when_to_use: "Use when code imports package:magic_starter or touches MagicStarter, a starter view key, an MS component or a starter:* command."
---

# magic_starter

Ready-made screens for a Magic app: login, registration, password reset, email verification, two-factor, social and phone sign-in, guest sessions and handoff; a settings hub with profile, security and preference pages; teams; the `magic_notifications` screens in the app shell; billing over `magic_payments`; a support desk. Each feature is a toggle in `lib/config/magic_starter.dart` that defaults to `false` (a new app's config turns `client_context_headers`, which shows nothing, on). `MagicStarterServiceProvider` wires it, `MagicStarter` is the facade (`bootstrap`, `view`, theme setters), `MagicStarterConfig` reads the toggles and routes, and every screen, layout and modal resolves through a string-keyed registry the host can override. The controllers call `magic-starter-laravel`'s `api/v1` routes one to one.

This skill covers `magic_starter` only. The Magic framework itself (container, facades, routing, `Auth`, `Http`, controllers) is the `magic-framework` skill; the className syntax and the W-widgets are `wind-ui`; the notification API (`Notify`) is `magic-notifications`, the billing contract is `magic-payments`, the social login bridge is `magic-social-auth`.

## Install

```bash
flutter pub add magic_starter
dart run magic:dowel plugin:install magic_starter --no-bootstrap
dart run magic:dowel starter:install --features=registration,teams,notifications
dart run magic:dowel starter:doctor
```

Requires Dart >=3.13, Flutter >=3.47 and `magic` >=1.18.0 <3.0.0, in an app already scaffolded with `dart run magic:dowel magic:install`. `plugin:install` registers `MagicStarterDowelProvider` and injects `MagicStarterServiceProvider` into `lib/config/app.dart`; pass `--no-bootstrap`, because the chained `starter:install` always gets `--non-interactive`, writes every feature `false`, and a later `starter:install --features=...` finds the config that exists by then, leaves it alone and exits 1 naming the features it would have changed (recover with `starter:configure`, a hand edit, or `--force`). Run `starter:install` yourself: without `--features` it asks one question per feature, every answer defaulting to no; with it, an unlisted key is written `false`. It writes `lib/config/magic_starter.dart`, the middleware, `User` (and `Team`), a dashboard, `lib/routes/app.dart`, the `MagicStarter.bootstrap(...)` call in `AppServiceProvider`, the `auth` and `guest` aliases in `lib/app/kernel.dart`, the route registrations and the English strings in `assets/lang/en.json`. The package has no executable: every command is `dart run magic:dowel starter:<command>`. Import only `package:magic_starter/magic_starter.dart` (or `package:magic_starter/cli.dart` from a pure Dart dispatcher).

## Boot rules

1. Register `MagicStarterServiceProvider` in `providers`, after `AuthServiceProvider` (and after `NotificationServiceProvider` when `notifications` is on): its `boot()` reads the session the auth provider restored and the push driver the notification provider attached. It is not auto-registered; without it `MagicStarter.manager` falls back to a default manager, prints one debug warning, and no auth listener, push identity or `starter.*` Gate ability exists.
2. Call `MagicStarter.bootstrap(userFactory:, onLogout:, locales:)` from `AppServiceProvider.boot()`. Pass the host's own `userFactory`: without one every screen reads `MagicStarterAuthUser`, and nothing fails to say so.
3. The team callbacks `currentTeam`, `allTeams`, `onSwitch` come as all three or none. A partial set throws `ArgumentError` before any setter runs; `teams` on without them throws `StateError`. Route `onSwitch` through `MagicStarter.switchTeam('$teamId')`: it switches on the backend, applies the answer's user and re-identifies the store billing rail, which a direct `MagicStarterTeamController.instance.switchTeam` call skips.
4. `onLogin` runs after a fresh sign-in (not a restore); `onGuestClaimed` gets the `GuestClaimOutcome` of a guest claim. Both are optional and also have setters (`useLogin`, `useGuestClaimed`). `MagicStarter.manager.onAnalyticsPreferenceChanged` gets the new value after the user changes the `analytics` switch (never on the boot or sign-in apply); re-apply `magic_analytics` identity there. The starter imports no analytics package: with `analytics` on, `applyAnalyticsOptOut` is how the account's choice reaches the host's own (boot, sign-in, the switch, sign-out), and `boot()` throws a `StateError` while it is unset. Pass it to `bootstrap()` (`applyAnalyticsOptOut: (optedOut) => Analytics.setOptOut(optedOut)`, with `magic_analytics` installed in the host through `flutter pub add` and `plugin:install`) and combine a host-level consent there. The starter calls the hook one change at a time, in order, so a hook that awaits is safe; it must not call `MagicStarterAnalyticsPreferenceController.updateAnalyticsPreference` or `applyOnDevice`, `applyCachedOnDevice` or `forgetOnDevice`, which would wait on the call it runs inside (a sign-out is fine).
5. Register work that needs the token at sign-out with `MagicStarter.beforeLogout(hook)`, before this provider boots: its own hooks release the push device and revoke the token with `POST /auth/logout`, and a hook registered after them runs on a dead token. Each hook is bounded to five seconds and a throw is logged. Sign a user out with `MagicStarter.signOut()`: it runs the hooks once, then the `onLogout` callback, which replaces the built-in sign-out, or the built-in one when none is set. A custom `onLogout` must await `Auth.logout()` itself and must not call `MagicStarterAuthController.instance.logout()` (that runs the hooks a second time). Read the guest flag with `MagicStarter.isGuest()`, never `Auth.user()?.get<bool>('is_guest')` inline. When storage refuses to delete the token, both paths still land on the login route, show `auth.logout_unfinished` and finish at the next start (`auth.logout_unfinished_no_retry` when the reminder could not be saved); never wrap them in a catch for that. At that start `AuthLogout` fires for a session the person already left, so a "session ended" listener returns when `await MagicStarter.hasUnfinishedSignOut()` is true. An error that left the session open, and any other error of an `onLogout`, reaches the caller.

## Feature rules

1. A toggle is read when the manager is first resolved: a feature that is off registers no route and no view key, so `MagicStarter.view.make(key)` throws `StateError`. Guard links and builds with `MagicStarterConfig.has<Feature>Features()`, never an inline `Config.get`.
2. `social_login` needs a bridge: `MagicStarter.useSocialAuth(MagicStarterSocialAuth)`. Without it the provider buttons and the Connected accounts hub row never render. `magic_social_auth` publishes the bridge; the starter never calls its `signOut()`, so the bridge signs its SDK out itself.
3. `billing` needs `billing.web_origin`, an absolute URL with no trailing slash. Unset or empty, the billing screen hides the web checkout button; a relative value makes Stripe refuse the return URL and the error is only logged, so the button does nothing. `billing.billable` is `'user'` or `'team'`, must equal the backend's, and any other value throws `StateError`.
4. `billing` registers the `teams.billing` view key and no route. The host registers a page at `MagicStarterConfig.billingRoute()` (`routes.billing`, default `/teams/billing`) and puts a `MagicStarterBillingController` in the container first (Recipes), since the view resolves its controller and cannot construct one.
5. `notifications` makes the provider declare `<notifications.external_id_prefix><user id>` as the push identity on every `Auth.stateNotifier` change and release it on any sign-out, account deletion included. The prefix defaults to `user_` and must equal the backend's `MAGIC_STARTER_EXTERNAL_ID_PREFIX`: a mismatch is accepted by OneSignal and delivered to nobody. A blank value resolves to `user_`.
6. `support` needs `registerMagicStarterSupportRoutes()` in the route provider; `starter:install` adds it only when `support` was chosen at install. Every `support_*` option needs `support`.
7. `guest_auth` adds no route: it shows "Continue as guest" on login, records the guest token and claims the guest's data at the next sign-in. `RedirectIfAuthenticated` lets a guest session through to the auth pages. `doLogin`, `doTwoFactorChallenge`, `doRegister` and `verifyOtp` post through `Http.withoutSession`: the app's own interceptors run, the open session's token is left out and a 401 leaves the session alone, so a refused attempt keeps a guest signed in. An interceptor of the app that attaches a session's credential has to skip a request whose `withoutSession` is true, and one that sends it again itself uses `Http.withoutSession`. A social bridge posts for itself, and a 401 it gets through a plain `Http` call still signs the guest out.
8. Stored and unread: `MagicStarterConfig.requestTimeoutSeconds()` and `maxRetries()`, and `useGuestAuthEntry()`. Do not build on them. `useNewsletterLabel()` is read by the register view alone (the checkbox label when `newsletter` is on), not by the profile newsletter page.

9. `email_verification` with `email_verification.gate_routes: true` (default `false`) holds an account at `/auth/verify-email-notice` instead of the settings, team and notification pages while the server sends `requires_email_verification: true`; a missing field holds nobody. Name the `verified` middleware after `auth` on your own routes, the billing page included; the provider registers the alias. Ask `MagicStarter.requiresEmailVerification()`, never `email_verified_at`.
10. `remote_config` fills `MagicStarterRemoteConfig.instance`, a `ChangeNotifier`: follow it with a `ListenableBuilder` and read `off(key)` (key and message, or `null`), `isOff(key)` and `announcements` in `build`; `dismiss(id)` hides a dismissible notice on the device until it ends. A resume reads at most once per `remote_config.interval_minutes`, a failed read again after one minute. Call `register(key, failsClosed:)` in a provider's `boot()` with the backend's own `failClosed`. It only hides an entry point: the server refuses the route. Titles and bodies are plain text. Open the sheet for a switch that is off with `MagicStarterSwitchedOffView.show(context, off)`, and place `const MagicStarterAnnouncementStrip()` above page content, inside the page's scroll view (one long notice at large text overflows a pinned one); it listens to the reader itself and draws nothing without a notice. Both views register only with the toggle on.
11. `client_context_headers` sends `X-Client-Platform` and `X-Client-Build` on every `Http` request. An absent key reads `false`: a new app's config has it `true`, an app that updates adds the line. A switch limited to a platform or a range of builds only reaches an app that sends them. A web build on another origin than an API whose `config/cors.php` lists its `allowed_headers` one by one needs both in that list, or every request fails in the browser.
12. `suspensions` stops an account the backend refuses with a 403 `account_suspended`, or whose user carries `suspension`, at `MagicStarterConfig.suspendedRoute()` and never signs it out. Only the paths of `suspension.open_paths` open over it, compared whole; a list replaces the default (the page that deletes the account and the billing page), so repeat both when you add one. Open them with `MagicRoute.push`. A host's own global redirect returns `null` when `MagicStarterConfig.isSuspendedRoute(location)`. An app with its own language files adds `magic_starter.suspended.*` and `magic_starter.titles.suspended`.
13. A backend with `pending-sign-up` on answers a registration with `202`: `doRegister` opens `/auth/pending-sign-up` and no session. The app merges `magic_starter.pending_sign_up.*` and `magic_starter.titles.pending_sign_up` and `verify_sign_up` into its language files and adds an app link for `/auth/verify-sign-up`. The mailed link proves the address anywhere and signs in only on the device the sign-up waits on, with its handle: never open the session its answer carries. The handle never goes in a URL, a log or a route argument.
14. `two_factor_challenge` alone gives the challenge page to an app whose users have no two-factor setting; unset or null it follows `two_factor`.
15. A backend with `social-link-confirmation` on refuses a social sign-in with `social_link_confirmation_required`: a bridge that passes `data: error.data` in its `MagicStarterSocialException` makes `doSocialSignIn` open `/auth/social-link`, any other shows the sentence. The app adds an app link for `/auth/confirm-social-link`, merges `magic_starter.social_link.*`, `magic_starter.titles.social_link` and `confirm_social_link` and the two `social.*` keys, and replaces `auth.social_link` or `auth.confirm_social_link` for its own look. The handle never goes in a URL, a log or a route argument, and no page of yours may say that the address has an account.

## Route and middleware rules

1. The route groups name the middleware `auth` and `guest`. Register them with `Kernel.registerAll({'auth': () => EnsureAuthenticated(), 'guest': () => RedirectIfAuthenticated()})`; `starter:install` writes this into `lib/app/kernel.dart`.
2. Call `registerMagicStarterAuthRoutes()` and `registerMagicStarterProfileRoutes()` always, and the team, notification and support functions freely: each returns early while its toggle is off. None takes an argument.
3. Paths come from config: `routes.auth_prefix` (`/auth`), `routes.profile_prefix` (`/settings`), `routes.teams_prefix` (`/teams`), `routes.notifications_prefix`, `routes.support_prefix` (`/support`; keep the backend's `support.client_thread_path` in step), `routes.login`, `routes.home`. Build links with `MagicStarterConfig.*Route()`, never a literal path.
4. `EnsureAuthenticated` sends a signed-out visitor, or a guest account opening the device approval page while `device_code` is on, to `routes.login` and records the link, query included, with `MagicRouter.setIntendedUrl` (through `redirectTargetFor`, magic 1.4.0); every sign-in lands there, or on `routes.home`. The login and register screens also honour `?next=<in-app path>`. `starter:install` registers subclasses from `lib/app/middleware/`; an app installed with 1.11.6 or earlier has `handle`-based copies there that record no intended URL and do not let a guest through.
5. `/invitations/:token/accept` has no `auth` middleware and renders in `layout.guest`: a guest, an unregistered invitee and a signed-in one all open it. The view loads the public preview, then offers Create account and Sign in (each with `next` back to the invitation), Join, or a mismatch choice (Join with this account, Use another account). `doAcceptInvitation` navigates home itself, so a host view of `teams.invitation_accept` must not. The copy is the `teams.invitation_*` keys of `assets/stubs/install/en.stub`, which an app installed earlier merges by hand, and it needs the `magic-starter-laravel` release with the preview endpoint.
6. Put a host page inside the starter's shell with `layout: (child) => MagicStarter.view.makeLayout('layout.app', child: child)` and `layoutId: MagicStarterLayoutIds.app`. A different `layoutId` is a separate shell, which rebuilds the layout on every move between them.

## View registry rules

1. Override with `MagicStarter.view.register(key, builder)`, `registerLayout('layout.app' | 'layout.guest', builder)` or `registerModal('modal.confirm' | 'modal.password_confirm' | 'modal.two_factor', builder)`, from any provider's `boot()`. Defaults register only when a key is free, so provider order does not matter. `app_update.banner`, `app_update.required`, `account.suspended`, `remote_config.switched_off` and `remote_config.announcements` hand over data: register them with `MagicStarter.view.registerFor<MagicStarterUpdateOffer>(key, (offer) => ...)`, `registerFor<MagicStarterRequiredUpdate>`, `registerFor<MagicStarterSuspension>`, `registerFor<MagicStarterSwitchedOff>` and `registerFor<List<MagicStarterAnnouncement>>`. Behind the required-update view no in-app route opens (account deletion, support and sign out included), and a host's own global redirect returns `null` when `MagicStarterConfig.isRequiredUpdateRoute(location)`.
2. The settings surface is `settings.hub` plus drill-down keys: `profile.profile`, `settings.appearance`, `settings.security.password` (always), `settings.language`, `settings.timezone`, `settings.newsletter`, `settings.changelog`, `settings.security.two_factor`, `settings.security.sessions`, `settings.security.connected_accounts` (behind their toggles). `profile.settings` is not a registered default key.
3. `notifications.list` and `notifications.preferences` live on `magic_notifications`' `Notify.view`. Registering them on `MagicStarter.view` mounts nothing.
4. A slot adds a widget inside a shipped view: `MagicStarter.view.slot(viewKey, slotName, builder)`, registered before the view builds. Only the names a view reads work (`header` and `footer` on the auth views, the hub, `profile.profile` and the team views; `formFooter` on login and register; `afterSection:members` on `teams.settings`); any other name is inert.
5. `makeLayout` hands your layout the child unchanged; under a route group it is go_router's shell navigator. Render it once inside the layout and never key it on the route path: under go_router 18 a path key freezes a page that reads `GoRouterState.of` in `build` when it is left.
6. `dart run magic:dowel starter:publish --tag=views:<key>` copies a view into `lib/resources/views/starter/`, rewrites its relative imports to `package:magic_starter/magic_starter.dart`, and registers it in `AppServiceProvider` under an `as published` import (the barrel exports the original under the same class name). The copy does not follow later releases; `starter:doctor` flags a published view nothing registers.

Every key with its condition and widget: `references/views-and-layouts.md`.

## Theming rules

1. `MagicStarter.useWindTheme(windTheme)` keeps, field by field, what a single setter called before it set. A setter called after it assigns its whole struct, so build that struct from the active theme (`MagicStarter.useLayoutTheme(MagicStarter.layoutTheme.copyWith(...))`) or every field it omits, the Wind-derived colours included, goes back to its stock default. A field set to exactly its stock default, or to exactly what the previous `useWindTheme()` derived for it, reads as unset, and the next `useWindTheme()` replaces it; to keep such a value, set a different one, or set it again after `useWindTheme()` with `copyWith`. `useTheme(MagicStarterTheme)` replaces every sub-theme, so `useButtonTheme()`, `useFieldTheme()`, `useMenuTheme()`, `useDeviceTheme()` and `useSettingsTheme()` come after it or the host's standard is lost without an error.
2. Every `use*Theme()` assigns the whole struct: a field you leave out goes back to its default. Change one string with `MagicStarter.formTheme.copyWith(...)`, `MagicStarter.modalTheme.copyWith(...)` or the `copyWith` of any other sub-theme.
3. Page geometry is the host's: set `MagicStarter.manager.pageContainerClassName` once from the string your own pages use (default `'max-w-7xl px-4 lg:px-8 pt-6 sm:pt-8 pb-16'`), and never put a `max-w-*` or page `px-*` on a starter page or component.
4. Style with the semantic aliases (`bg-surface`, `text-fg`, `bg-primary`, `border-color-border`, ...) from `MagicStarterTokens.defaultAliases`, passed as `WindThemeData(aliases: ...)`. Wind drops an alias the theme lacks silently, so the class paints nothing.
5. A `className` passed to an `MS` component is appended after the theme and wins on every family it names.

Sub-themes, the button and field arithmetic and the modal presentation: `references/theming.md`.

## Sign-in and identity rules

1. Every shipped sign-in (password, social, two-factor challenge, OTP, guest, handoff, device code) concludes in one internal step that reads a two-factor answer at the top level or under `data`, shows a cancelled deletion, logs in and lands on the intended URL. Drive a sign-in through the controllers (`doLogin`, `doSocialSignIn`, `doTwoFactorChallenge`, ...) rather than calling `Auth.login` with a token yourself, or those steps are skipped.
2. Gated profile calls take `proof:` (`Map<String, String>`): `doEnableTwoFactor`, `doDisableTwoFactor`, `getRecoveryCodes`, `doRegenerateRecoveryCodes`, `doRevokeSession`, `doRevokeOtherSessions`, `doDeleteAccount`, `doSetPassword`. A password account gives `{'password': ...}`, a password-less one `{'code': ...}` or `{'confirmation_token': ...}`, a guest `{}`. Get it with `confirmIdentity(context)` or run the action inside `confirmAndRun(context, controller, action: ...)`. `MagicStarter.useCodeSurface((child) => ...)` wraps every built-in surface that takes or shows a one-time or recovery code, the step-up dialog included, the television's device-code page not (`SecureScreen` of `magic_device`, to keep them out of the app switcher); a view of your own returns `MagicStarter.codeSurface(child)`.
3. Read a refusal by its `code`, never its message (`step_up_required`, `password_already_set`, `last_login_method`, `owns_shared_teams`, ...).
4. `doDeleteAccount(proof:)` schedules the deletion by default (a sign-in within the grace period cancels it); `immediately: true` skips the grace period. Either way the user is signed out without the before-logout hooks, and once the server accepted it answers `true` even if that sign-out throws.
    - `routes.account_deleted` (your own page, registered by you, reachable signed out, never behind `auth`) replaces the toast and the login route: the query carries `scheduled_at`, `immediate=true` and `message` when the server sent them. There is no purge date; the grace period is the server's setting. Show `message` as plain text only (anybody can craft the URL). Unstacked, no back control, a button to the login route: the router history still holds the ended session's screens.
    - `routes.deletion_cancelled` (your own page, never behind `guest`) replaces the toast and home when a sign-in cancelled a scheduled deletion; the intended URL is left in place, so the page's continue button reads `MagicRouter.instance.pullIntendedUrl()` and falls back to home.
    - `routes.account_deletion` (your own page, registered by you behind `auth`) is what every shipped deletion entry opens instead of the dialogs. On that page call `confirmAndDeleteAccount(context, controller)` or `doDeleteAccount`, never `openAccountDeletion`, which navigates to the page itself; any other screen that offers the deletion calls `openAccountDeletion`.
    - A page that calls `doDeleteAccount(proof:)` itself shows `controller.rxStatus.message` after a `false` and, when `controller.refusalAction` is set, offers it as a button (`label`, `run()`).
    - The three route keys take a plain path with no query of its own.
    - `account.allow_immediate_deletion: false` (default `true`) drops the "delete now" choice: straight to the proof, no `immediately` on the request, copy from `magic_starter.profile.delete_account.scheduled_description` (add it to your own language files). Interface only: the server refuses `immediately` only when its own `account_deletion.allow_immediate` is off (in a `magic-starter-laravel` release that has it). Set both together: with only the server's off, a person picks "delete now" and is refused after proving who they are.
5. Call `MagicStarterAuthController.instance.doSocialSignIn(provider)` straight from the tap, with no `await` before it, or a web popup is blocked.
6. A controller of yours that caches one user's or one team's data implements magic's `SessionScoped`; the provider declares the session identity as user plus team, and the host calls `SessionScope.attach()` last in its own provider.
7. Fields of your own at sign-up go in `extra:` of `doRegister`, `verifyOtp` and `doSocialSignIn`; a key the starter sends is never replaced. A social sign-in sends them only through a bridge that also implements `MagicStarterSocialSignInExtra`: the one `magic_social_auth` 2.1.0 or newer publishes does, an older published one needs the lines of that package's installation page (`social:doctor` points it out). In the browser flow the fields travel on the code exchange, after the backend created the account.
8. Draw a time with `MagicStarter.inTimeZone(at)`; `MagicStarter.useTimeZone(...)` sets the zone, for example the account's. A support view of your own reads `writeFailureFor(surface)`, `statusValue`, `sender` and `kindValue` instead of comparing sentences or strings.
9. `applyLocale()` switches after the current frame. A sentence that has to speak the new language waits for `MagicStarter.manager.pendingLocaleSwitch` (`null` when none is pending); `doUpdateProfile` does so for its own toast.

## Recipes

Bootstrap a team app. `User` and `Team` are the host's models. With `teams` on, `starter:install` writes a `Team` that ships `toMagicStarterTeam()` and a `User` with the `currentTeam` and `allTeams` getters. Write the conversion yourself (an extension returning `MagicStarterTeam(id:, name:, photoUrl:, isPersonalTeam:)`) only when a `team.dart` or `user.dart` already existed and `starter:install` skipped it because `--force` was not passed:

```dart
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

class AppServiceProvider extends ServiceProvider {
  AppServiceProvider(super.app);

  @override
  void register() {}

  @override
  Future<void> boot() async {
    MagicStarter.bootstrap(
      userFactory: (data) => User.fromMap(data),
      onLogout: () async {
        await Auth.logout();
        MagicRoute.to(MagicStarterConfig.loginRoute());
      },
      locales: {
        'en': 'English',
        'tr': 'Türkçe',
      },
      currentTeam: () => User.current.currentTeam?.toMagicStarterTeam(),
      allTeams: () => User.current.allTeams
          .map((team) => team.toMagicStarterTeam())
          .toList(),
      onSwitch: (teamId) => MagicStarter.switchTeam('$teamId'),
    );
  }
}
```

Register the routes and the middleware aliases:

```dart
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void registerStarterRoutes() {
  Kernel.registerAll({
    'auth': () => EnsureAuthenticated(),
    'guest': () => RedirectIfAuthenticated(),
  });

  registerMagicStarterAuthRoutes();
  registerMagicStarterProfileRoutes();
  registerMagicStarterTeamRoutes();
  registerMagicStarterNotificationRoutes();
  registerMagicStarterSupportRoutes();
}
```

Mount the billing view (`UsageStat` comes from `magic_payments`, a direct dependency once you name it):

```dart
import 'package:magic/magic.dart';
import 'package:magic_payments/magic_payments.dart';
import 'package:magic_starter/magic_starter.dart';

void registerBilling() {
  Magic.put(
    MagicStarterBillingController(
      usageCopy: (stats) => [
        for (final stat in stats)
          UsageStat(
            key: stat.key,
            used: stat.used,
            limit: stat.limit,
            label: trans('usage.${stat.key}'),
          ),
      ],
      formatNumber: (value) => '$value',
    ),
  );

  if (!MagicStarterConfig.hasBillingFeatures()) return;

  MagicRoute.group(
    middleware: ['auth'],
    layoutId: MagicStarterLayoutIds.app,
    layout: (child) => MagicStarter.view.makeLayout('layout.app', child: child),
    routes: () {
      MagicRoute.page(
        MagicStarterConfig.billingRoute(),
        () => MagicStarter.view.make('teams.billing'),
      );
    },
  );
}
```

Replace a screen and add a slot:

```dart
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

class BrandedLoginView extends StatelessWidget {
  const BrandedLoginView({super.key});

  @override
  Widget build(BuildContext context) => WText('Sign in', className: 'text-fg');
}

void customiseStarter() {
  MagicStarter.view.register('auth.login', () => const BrandedLoginView());

  MagicStarter.view.slot('settings.hub', 'footer', (context) {
    return WText('v1', className: 'text-sm text-fg-muted');
  });
}
```

Theme from the host palette, then the button and field standards:

```dart
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void themeStarter(WindThemeData windTheme) {
  const String standard = 'px-5 py-[11px] text-[17px] leading-[22px]';

  MagicStarter.useWindTheme(windTheme);
  MagicStarter.useButtonTheme(
    const MagicStarterButtonTheme(
      shapeClassName: 'rounded-full',
      smClassName: standard,
      mdClassName: standard,
      lgClassName: standard,
    ),
  );
  MagicStarter.useFormTheme(
    MagicStarter.formTheme.copyWith(
      inputClassName: 'w-full py-[10px] min-h-11 text-[17px] leading-[22px]',
    ),
  );
}
```

Run a gated action with step-up proof from a view of your own. A refusal the page does not draw is announced (a toast, or a dialog when it is long); `drawnFields` names the fields the page draws, and without it every field error counts as drawn:

```dart
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

Future<void> deleteAccount(BuildContext context) async {
  final MagicStarterProfileController controller =
      MagicStarterProfileController.instance;

  await confirmAndRun(
    context,
    controller,
    variant: ConfirmDialogVariant.danger,
    drawnFields: const <String>{}, // this page draws no field
    action: (proof) => controller.doDeleteAccount(proof: proof),
  );
}
```

Turn a plan-gated `403` into the upgrade prompt:

```dart
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

Future<void> analyse(String id) async {
  final MagicResponse response = await Http.post('/monitors/$id/analyze');
  if (response.successful) return;

  final PlanUpgradeRequirement? requirement =
      PlanUpgradeRequirement.fromResponse(response);
  if (requirement != null) {
    UpgradePrompt.show(requirement);
  }
}
```

## Testing

No mocking library. In `setUp()` call `MagicApp.reset()` and `Magic.flush()`, then `setUpMagicStarterForTests()` (or pass a configured `MagicStarterManager`), bind a contract fake for the network (`Magic.singleton('network', () => FakeDriver())`, a class that `implements NetworkDriver` and records the method, URL and payload) and set toggles with `Config.set('magic_starter.features.<key>', true)` before the manager is first resolved. Assert the request a controller sends and its state (`controller.isSuccess`, `hasErrors`), never a faked sign-in. `MagicStarter.resetFallbackManagerForTests()` clears the unbound fallback between tests. Dispose a controller's `ValueNotifier`s in `tearDown()`. A widget test that boots with `required_update` on ends its body with an unmount and `MagicStarterRequiredUpdate.resetForTesting()`, one that mounts the update banner with `MagicStarterAppUpdateBanner.resetForTesting()`; a `tearDown()` (and `addTearDown` before Flutter 3.50) is too late, the store check's cooldown already fails the test as a pending timer. A test that boots with `remote_config` on calls `MagicStarterRemoteConfig.resetForTesting()`, in a `tearDown()` too. One that boots with `suspensions` on ends its body with an unmount and `MagicStarterSuspension.resetForTesting()`.

## References

- `references/views-and-layouts.md`: every view, layout and modal key with its condition, the slots, the shell hooks (navigation, header, sidebar footer, page chrome, bottom nav), publishing.
- `references/controllers-and-routes.md`: the controllers and what each owns, every route with its path and middleware, sign-in completion and session scope.
- `references/theming.md`: the sub-themes, `useWindTheme`, the button and field standards, modal presentation.
- `references/backend-contract.md`: the `api/v1` endpoints each controller calls, the backend keys that must match, the refusal codes.
