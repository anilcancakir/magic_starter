# Middleware

The route guards the starter ships, `EnsureAuthenticated`, `RedirectIfAuthenticated` and `EnsureEmailVerified`, and the `auth`, `guest` and `verified` aliases its route groups use.

- [Introduction](#introduction)
- [Registering the Aliases](#registering-the-aliases)
- [EnsureAuthenticated](#ensureauthenticated)
- [RedirectIfAuthenticated](#redirectifauthenticated)
- [EnsureEmailVerified](#ensureemailverified)
- [Which Routes Expect Which Alias](#which-routes-expect-which-alias)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

`EnsureAuthenticated` blocks a signed-out visitor from a protected route, and `RedirectIfAuthenticated` blocks a signed-in visitor from a guest-only page such as the login form. Both extend `MagicMiddleware` and override a redirect hook (`redirectTargetFor` for `EnsureAuthenticated`, which needs the query, and `redirectTarget` for `RedirectIfAuthenticated`), so the redirect resolves inside the router's `redirect` callback before any page builds; the destination view mounts exactly once instead of building the gated page and then remounting.

<a name="registering-the-aliases"></a>
## Registering the Aliases

Register them once in your app's `Kernel`, using the exact alias names `'auth'` and `'guest'` that the starter's own route groups reference:

```dart
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void registerMiddleware() {
  Kernel.registerAll({
    'auth': () => EnsureAuthenticated(),
    'guest': () => RedirectIfAuthenticated(),
  });
}
```

Call `registerMiddleware()` once from your bootstrap, before the router builds its routes. `starter:install` does this for you in `lib/app/kernel.dart`, with a subclass of each that it scaffolds into `lib/app/middleware/` for you to customise (see [Gotchas](#gotchas)).

<a name="ensureauthenticated"></a>
## EnsureAuthenticated

Redirects an unauthenticated visitor to `MagicStarterConfig.loginRoute()`. It leaves the login route itself alone so the redirect can never loop: `go_router` raises past five successive redirects.

A guest account passes every gated page but one: with `device_code` on, the device approval page sends it to the login route too, because the server answers a guest's approval with a 403. The link is recorded, so signing in to an account comes back to it; **Continue as guest** drops it and goes home.

Before it redirects, it records the link it bounced, query included, as the router's intended url (`MagicRouter.setIntendedUrl`), so a successful sign-in lands there through `navigateHome()`: a `?token=...` survives the sign-in, and so does the `?code=` of a device approval link. Nothing is recorded for the login route or for the guest-only auth pages (register, pending sign-up, forgot and reset password, two-factor challenge, OTP, and the device-code screen at `/auth/device` while `device_code` is on; with it off the path is recorded like any other, since a host may use it for its own page). Those are matched on the path alone, so a query does not change the answer. It needs `magic` 1.4.0, whose `redirectTargetFor` hands a guard the full uri.

```dart
MagicRoute.group(
  middleware: ['auth'],
  routes: () {
    // protected routes
  },
);
```

<a name="redirectifauthenticated"></a>
## RedirectIfAuthenticated

Redirects an already authenticated visitor to `MagicStarterConfig.homeRoute()`. It leaves the home route itself alone for the same reason: a signed-in visitor landing back on home must not be redirected to home again.

A guest session (`is_guest: true`) is exempt and stays on the auth pages, because login and registration are where a guest becomes an account.

```dart
MagicRoute.group(
  middleware: ['guest'],
  routes: () {
    // auth pages: login, register, forgot/reset password
  },
);
```

Both guards leave the required-update page alone while `features.required_update` is on, and the suspended page while `features.suspensions` is, so either can be registered globally. A global guard of your own that redirects needs the same exemptions, `MagicStarterConfig.isRequiredUpdateRoute(location)` and `MagicStarterConfig.isSuspendedRoute(location)`; see [Required Update](./releases.md#while-the-gate-is-closed) and [Account Suspension](./account-suspension.md#while-the-gate-is-closed).

<a name="ensureemailverified"></a>
## EnsureEmailVerified

Holds an account whose email address is not proven yet at the notice page, `MagicStarterConfig.verifyEmailNoticeRoute()` (`routes.verify_email_notice`, default `/auth/verify-email-notice`). The page asked for is kept as the intended url, and a proven account continues there.

The starter registers the alias `verified` itself, unless your app registered one under that name. Two ways to use it:

- `magic_starter.email_verification.gate_routes: true` (default `false`) puts it on the starter's own settings, team and notification pages.
- On a route of yours, the billing page included, name it after `auth`:

```dart
MagicRoute.group(
  middleware: ['auth', 'verified'],
  routes: () {
    // pages for proven accounts
  },
);
```

Both need `features.email_verification`. The server decides who is held: the guard reads `requires_email_verification` on the signed-in user, through `MagicStarter.requiresEmailVerification()`. `magic-starter-laravel` sends `true` for an account that has an address and has not proven it, and `false` for a guest and for an account without an address. A user without the field, from a server that does not send it yet, is not held.

An account that signed up before your server asked for a proof counts as unproven too, so it is held from the day you turn this on. To let those in, override `requiresEmailVerification()` on the server's user model.

Support, the starter's own sign-in pages, the mailed link and your own `routes.account_deletion` page stay open to a held account, so the guard can be registered globally too. While the account is suspended, the [paths that stay open](./account-suspension.md#paths-that-stay-open) do as well. A page of yours under the auth prefix is not among them, nor is one at the path of a sign-in page whose feature is off. It guards the screens only: refuse the requests on the server as well, where `RequireVerifiedEmail` of `magic-starter-laravel` answers on the same rule.

The notice page is the `auth.verify_email_notice` view (see [Authentication](./authentication.md#verify-email-notice)). `RedirectIfEmailVerified` sits on its route and sends an account with nothing to prove on to the page it asked for, else home, also when the proof arrived from another device.

<a name="which-routes-expect-which-alias"></a>
## Which Routes Expect Which Alias

The starter's own route groups assume these aliases are registered:

| Route group | Alias | File |
|:------------|:------|:-----|
| Auth (login, register, pending sign-up, forgot/reset password, two-factor challenge, OTP, device code `/auth/device`) | `guest` | `lib/src/routes/auth_routes.dart` |
| Device approval (`/auth/device/approve`) | `auth` | `lib/src/routes/auth_routes.dart` |
| Email notice (`/auth/verify-email-notice`) | `auth` | `lib/src/routes/auth_routes.dart` |
| Profile / settings | `auth`, and `verified` with `gate_routes` | `lib/src/routes/profile_routes.dart` |
| Teams | `auth`, and `verified` with `gate_routes` | `lib/src/routes/team_routes.dart` |
| Notifications | `auth`, and `verified` with `gate_routes` | `lib/src/routes/notification_routes.dart` |
| Support | `auth` | `lib/src/routes/support_routes.dart` |

The email verification and sign-in handoff routes sit outside both groups on purpose: a visitor may open those links signed in or signed out (see [Authentication](./authentication.md#verify-email)).

If a route names an alias that was never registered, the router throws a `StateError` naming the route and the alias when it builds, which surfaces from `Magic.init`.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Forgetting to register `auth` or `guest` | The router refuses to build with a `StateError` that names each route and the missing alias. Register both before the router builds. |
| Keeping the middleware files an earlier `starter:install` wrote | Up to 1.11.6 the installer wrote `handle`-based copies into `lib/app/middleware/`: they redirect after the build, record no intended url and do not exempt a guest session. `dart run magic:dowel starter:publish --tag=middleware --force` replaces them with subclasses of the package classes. |
| Using a different alias name | The starter's route groups look up `auth` and `guest` literally; any other name leaves them unregistered. |
| Overriding `redirectTarget` in a subclass of `EnsureAuthenticated` | The class overrides `redirectTargetFor`, which the router calls; a `redirectTarget` override there is never reached. Override `redirectTargetFor` and call `super`. |
| Putting the guest guard on the verify-email or handoff route | Those routes are deliberately outside `guest`: a signed-in reader would be sent home before the link was replayed. |

<a name="related-documentation"></a>
## Related Documentation

- [Authentication](./authentication.md): `Auth.check()`, login, logout and the routes these guards protect.
- [Session Scope](./session-scope.md): what resets when `Auth.stateNotifier` changes identity.
- [CLI Commands](./cli.md): what `starter:install` scaffolds and registers.
