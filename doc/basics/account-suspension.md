# Account Suspension

The opt-in `suspensions` feature: one full-screen page the app stops at while the backend refuses the signed-in account, with the reason, the end and what the person can still do.

- [Basic Usage](#basic-usage)
- [What Closes the Gate](#what-closes-the-gate)
- [While the Gate Is Closed](#while-the-gate-is-closed)
    - [Paths That Stay Open](#paths-that-stay-open)
- [What Opens the Gate](#what-opens-the-gate)
- [The Page](#the-page)
    - [Replacing the Page](#replacing-the-page)
    - [Testing an App With the Gate](#testing-an-app-with-the-gate)
- [Translations](#translations)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="basic-usage"></a>
## Basic Usage

The feature needs `magic-starter-laravel` 1.10.0 with `Features::suspensions()`, or a backend that answers the same way. Turn it on in `lib/config/magic_starter.dart`:

```dart
'features': {
  'suspensions': true,
},
'routes': {
  'suspended': '/suspended',
},
'suspension': {'open_paths': null},
```

| Key | Default | Description |
|:----|:--------|:------------|
| `features.suspensions` | `false` | Off, there is no route, no listener and no interceptor. |
| `routes.suspended` | `'/suspended'` | Where a suspended account is stopped. Read it with `MagicStarterConfig.suspendedRoute()`. |
| `suspension.open_paths` | `null` | The paths that open over the page, see [Paths That Stay Open](#paths-that-stay-open). |

<a name="what-closes-the-gate"></a>
## What Closes the Gate

- **A refused request.** Any `403` whose body says `code: "account_suspended"`, from any request through `Http`. Another `403` does nothing, and the caller still gets its response.
- **A signed-in user that carries `suspension`**, after a sign-in, a restore or a refresh. A cached user whose `until` has already passed waits for the server.

Both carry the same facts:

```json
{
  "code": "account_suspended",
  "reason": "spam",
  "message": "Your account is suspended for sending spam.",
  "until": "2030-02-01T08:30:00Z",
  "appeal_url": "https://example.com/appeal"
}
```

A field that is missing or of another type reads as empty, and never as an error.

A suspension belongs to one session. A refusal counts only when the request carried the credential the app holds now, so one that arrives after a sign-out, a change of account or a guest claim changes nothing. A guard of your own that does not extend magic's `BaseGuard` keeps no token to compare, so there any refused request that carried a credential counts.

The app never signs the person out because of a suspension.

<a name="while-the-gate-is-closed"></a>
## While the Gate Is Closed

Every navigation leads to the suspended page: a push, a deep link, a tapped notification and the back button. The page that was open, or the last link that arrived meanwhile, is where the app continues once the gate opens; a link without a page leads home, unless the app has a not-found page.

The [required-update gate](./releases.md#required-update) wins while both are closed. The suspended page follows when the update gate opens.

A global route guard of your own that redirects has to let the page through, or the two send the app to each other for good:

```dart
if (MagicStarterConfig.isSuspendedRoute(location)) return null;
```

`EnsureAuthenticated`, `RedirectIfAuthenticated` and `EnsureEmailVerified` do that already.

<a name="paths-that-stay-open"></a>
### Paths That Stay Open

The backend still answers the routes an account needs to leave. The pages for them open over the suspended page, and back returns to it. With `open_paths` at `null` they are:

- the page that deletes the account: `routes.account_deletion`, or the profile page without one,
- the billing page, `routes.billing`.

A list replaces both. An app with a data export page adds it like this:

```dart
'suspension': {
  'open_paths': ['/settings/profile', '/teams/billing', '/settings/export'],
},
```

An empty list opens nothing. Paths are compared whole, so a page below an open one is closed. An account that still has to prove its address may open them too. Open a path only when the backend's `open_routes` answers what its page asks for.

<a name="what-opens-the-gate"></a>
## What Opens the Gate

- **A user from the server without `suspension`.** The gate reads the user again when the app resumes (at most once a minute), when `until` passes while the app is open, and on "Check again". After `until` it asks once a minute, because the clock of the device may be ahead. A failed read changes nothing.
- **A sign-out**, which leads to the login page.
- **Another account.**

There is no push from the server: a suspension staff lift early shows on the next of these reads.

<a name="the-page"></a>
## The Page

The view key is `account.suspended` and the default is `MagicStarterSuspendedView`. It shows the server's `message`, the end in the time zone of the device (or the one set with `MagicStarter.useTimeZone`) or a line that there is none, and these actions:

| Action | Shown when |
|:-------|:-----------|
| Appeal | The backend sent an `appeal_url`. |
| Check again | Always. A line says when the account is still suspended or the check failed. |
| Manage subscription | `features.billing` is on, and your app mounts `routes.billing` on an open path. |
| Delete Account | The account is no guest. It asks on the page itself, or opens `routes.account_deletion` when that page is mounted on an open path. |
| Logout | Always. |

<a name="replacing-the-page"></a>
### Replacing the Page

Register a view of your own, which receives a `MagicStarterSuspension`:

```dart
MagicStarter.view.registerFor<MagicStarterSuspension>(
  'account.suspended',
  (suspension) => MySuspendedPage(suspension: suspension),
);
```

| Member | Description |
|:-------|:------------|
| `reason` | The server's value, such as `spam`, for a sentence of your own. Empty when it sent none. |
| `message` | The server's sentence. Empty when it sent none. |
| `until` | The end as a UTC `DateTime`, or `null` without one. |
| `appealUrl` | Where to object, or `null`. |
| `openAppeal()` | Opens `appealUrl` and answers whether it opened. |
| `checkAgain()` | Reads the user again and answers a `MagicStarterSuspensionCheck`: `lifted`, `stillSuspended` or `failed`. Never throws. |

Open a page over yours with `MagicRoute.push(...)`, so back returns to it, and always offer `MagicStarter.signOut()`.

<a name="testing-an-app-with-the-gate"></a>
### Testing an App With the Gate

The gate holds a resume listener and, for a suspension with an end, a timer. A widget test that boots the starter with the feature on ends its body like this:

```dart
await tester.pumpWidget(const SizedBox());
MagicStarterSuspension.resetForTesting();
```

<a name="translations"></a>
## Translations

`starter:install` writes the English copy. An app that updates adds these keys to each of its language files:

| Key | English |
|:----|:--------|
| `magic_starter.suspended.title` | Account suspended |
| `magic_starter.suspended.description` | Your account is suspended. (shown without a server message) |
| `magic_starter.suspended.until` | Suspended until :date. |
| `magic_starter.suspended.no_end` | This suspension has no end date. |
| `magic_starter.suspended.appeal` | Appeal |
| `magic_starter.suspended.appeal_failed` | The appeal page could not be opened. Please try again. |
| `magic_starter.suspended.check` | Check again |
| `magic_starter.suspended.still_suspended` | Your account is still suspended. |
| `magic_starter.suspended.check_failed` | We could not check your account. Please try again. |
| `magic_starter.suspended.subscription` | Manage subscription |
| `magic_starter.titles.suspended` | Account Suspended |

The page also uses `magic_starter.profile.delete_account.button` and `auth.logout`.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Closing `GET auth/user` in the backend's `open_routes` | Magic's guard signs the person out when that route answers `403`, so they never see the page. Keep `magic-starter.auth.user` open. |
| Expecting the gate to stop a request | It only covers the interface. The backend refuses the account. |
| Reading a suspension through a driver built apart from `Http` | Its refusals are not seen. The next read of the user finds the suspension. |

<a name="related-documentation"></a>
## Related Documentation

- [Configuration](../getting-started/configuration.md): every feature toggle and route.
- [Middleware](./middleware.md): the guards that let the page through.
- [Releases](./releases.md): the required-update gate, which wins over this one.
- [View Registry](../architecture/view-registry.md): replacing a view that takes data.
