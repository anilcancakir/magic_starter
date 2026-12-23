# Controllers and routes

## Controllers

Each is a `MagicController` reached through `.instance` (`Magic.findOrPut`), except billing, which the host registers with `Magic.put`. All but six mix in `MagicStateMixin`: support, feedback, handoff, the two device-code controllers and billing do not. A view resolves its controller; it never constructs one.

| Controller | Owns |
|:-----------|:-----|
| `MagicStarterAuthController` | `doLogin` (a failed attempt leaves a `MagicStarterLoginFailure` in `lastLoginFailure`: `credentials` 401, `validation` 422 or a local check, `throttled` 429, `server` any other status or an unusable 2xx, `timeout` a thrown `TimeoutException`, `network` status 0 (offline or a Dio timeout) or a `SocketException`, `unexpected`; `null` after a success and once `doSocialSignIn`, `doRegister`, `doForgotPassword`, `doResetPassword` or `doTwoFactorChallenge` starts, which share the error state; a custom `auth.login` view branches on it instead of reading the message; `lastLoginRetryAfter` is the `Duration?` of a 429's `Retry-After`, seconds or an HTTP date, `null` without a readable one, and on the web only when the API lists it in the CORS `exposed_headers`), `doRegister` (`invitation:` from the register link; a null `name` sends no `name` key), `doSocialSignIn`, `doForgotPassword` (keeps `resetLinkEmail`, starts `resendCountdown`; `forgetResetLink()` drops both), `checkResetToken` (`token:`, `email:`; `true` 204, `false` 422, `null` for anything else, and it touches no controller state), `doResetPassword`, `doVerifyEmail`, `doTwoFactorChallenge`, `logout` |
| `MagicStarterGuestAuthController` | `doGuestLogin` (navigates home), `openGuestSession()` (answers whether a session exists, navigates nowhere, keeps a session already held) |
| `MagicStarterOtpController` | Send and verify a one-time code: `sendOtp` takes `phone:` or `email:` (exactly one), `verifyOtp` takes `code:`, an optional `name:`, and falls back to the remembered recipient; a refused send keeps the step and the recipient, and `forgetRecipient` (called as the screen closes) drops them |
| `MagicStarterHandoffController` | Trading a handoff code for a session |
| `MagicStarterDeviceCodeController` | The TV side of the device-code sign-in: `start()` issues a code and polls, `cancel()` stops it (and revokes a session still held on a bare driver, never one a `continueSignIn()` is logging in, then resets the status to `issuing`), `useEmail()`; an approval that answers after `cancel()` or a new `start()`, and one whose sign-in fails before the session exists, revokes its token too; with the config feature `device_code_signed_in` (`MagicStarterConfig.hasDeviceCodeSignedInFeatures()`) an approval holds the session in the `signedIn` status (`signedInName`, `signedInEmail`, `signedInPhotoUrl`, each `null` when the answer carries none) until `continueSignIn()` concludes it |
| `MagicStarterDeviceApproveController` | The signed-in side: `open(code:)`, `lookup()`, `approve(proof:)` (answers a `MagicStarterDeviceApproveOutcome`), `deny()`, `forget()` |
| `MagicStarterProfileController` | `doUpdateProfile`, `doUpdatePassword`, `doSetPassword`, photo upload and removal, two-factor, recovery codes, sessions, `beginSocialConnect`, `doConnectSocialAccount`, `doDisconnectSocialAccount`, `doDeleteAccount` |
| `MagicStarterTeamController` | `doCreate`, `doUpdate`, `deleteTeam` (applies the server's user afterwards, since the server moved the current team), `doInvite`, members, invitations, `switchTeam`, `fetchInvitationPreview`, `doAcceptInvitation({token, confirmEmailMismatch})` (navigates home itself on success), `useAnotherAccount`, and the state `invitationPreview`, `invitationIssue`, `invitationMaskedEmail`; implements `SessionScoped` |
| `MagicStarterNewsletterController` | The newsletter subscription |
| `MagicStarterAnalyticsPreferenceController` | The account's "Share usage data" choice; an accepted save applies the vault copy, the host's `applyAnalyticsOptOut` hook and `onAnalyticsPreferenceChanged`; every device apply (`applyOnDevice(optedOut, {isCurrent})`, `applyCachedOnDevice()`, `forgetOnDevice()`) runs one at a time in a queue that includes the hook, so a hook must not call them or `updateAnalyticsPreference` |
| `MagicStarterSupportController` | Conversations, threads, replies, ratings, attachments, seen receipts |
| `MagicStarterFeedbackController` | The 0 to 10 feedback card |
| `MagicStarterReleasesController` | The release feed; `readFeed()` is the stateless read the update banner uses. `MagicStarterReleaseFeed` carries `latestIosBuild`/`latestAndroidBuild` and `minimumIosBuild`/`minimumAndroidBuild` (from `meta.minimum_build`; `null` for no minimum or an older backend, enforced by `features.required_update`) |
| `MagicStarterBillingController` | Plans, usage, both billing rails. Constructed by the host with `usageCopy` and `formatNumber` (required) and put with `Magic.put(...)` before the billing page is reached; implements `SessionScoped`. A page of your own that draws `plans` reads `plansState` beside it (`loading`, `ready`, `failed`): empty and `ready` means nothing is sold, `failed` keeps the last known plans, and `loadPlans()` is the retry |

Methods answer `bool` (or a map) so a caller branches without reading state; errors land in the controller's state through `handleApiError`. The gated profile methods take `proof:` (see `SKILL.md`, Sign-in and identity rules).

A controller of your own follows the same shape: [State Management](https://anilcancakir.com/magic/docs/starter/guides/state-management).

## Routes

| Function | Group | Paths (defaults) |
|:---------|:------|:-----------------|
| `registerMagicStarterAuthRoutes()` | `guest` middleware, `layout.guest`, prefix `routes.auth_prefix` | `/auth/login`, `/auth/forgot-password`, `/auth/reset-password`; `/auth/register` (`registration`), `/auth/two-factor-challenge` (`two_factor`), `/auth/otp` (`phone_otp` or `email_otp`), `/auth/device` (`device_code`) |
| (same function, own groups) | outside `guest` | `/auth/verify-email` (`email_verification`), `/auth/handoff` (`handoff`) |
| (same function, own group) | `auth`, `layout.guest` | `/auth/device/approve?code=` (`device_code`) |
| `registerMagicStarterProfileRoutes()` | `auth`, `layout.app` | `/settings` (hub), `/settings/profile`, `/settings/appearance`, `/settings/security/password`; `/settings/language`, `/settings/timezone`, `/settings/newsletter`, `/settings/changelog`, `/settings/security/two-factor`, `/settings/security/sessions`, `/settings/security/connected-accounts` behind their toggles |
| `registerMagicStarterTeamRoutes()` | `auth`, `layout.app`; no-op without `teams` | `/teams/create`, `/teams/settings` |
| (same function, own group) | no middleware, `layout.guest` | `/invitations/:token/accept` (public: a guest, an unregistered invitee and a signed-in one all open it) |
| `registerMagicStarterNotificationRoutes()` | `auth`, `layout.app`; no-op without `notifications` | `routes.notifications_prefix` (`/notifications`), `/settings/notifications` |
| `registerMagicStarterSupportRoutes()` | `auth`, `layout.app`; no-op without `support` | `/support`, `/support/new`, `/support/:id`, `/support/feedback` (`support_feedback`) |

Build a link with the matching `MagicStarterConfig.*Route()` (`settingsHubRoute()`, `profileRoute()`, `settingsPasswordRoute()`, `teamCreateRoute()`, `notificationsRoute()`, `supportRoute()`, `handoffRoute()`, `deviceCodeRoute()`, `billingRoute()`, ...); a changed prefix moves every path built from it. The settings sub-pages, team create and settings, the notification pages and the support create, thread and feedback pages are `.stacked()`, so they push and pop; the hub, the auth pages and the invitation page replace. A stacked route names no transition, so it follows `MagicRouter.defaultTransition`.

## Middleware

- `EnsureAuthenticated` (`auth`): a signed-out visitor, or a guest account opening the device approval page while `device_code` is on, goes to `routes.login`, and the link, query included, is recorded with `MagicRouter.setIntendedUrl` (not for the guest-only auth routes themselves). The redirect runs before the page builds.
- `RedirectIfAuthenticated` (`guest`): a signed-in account goes to `routes.home`; a guest session (`is_guest`) is let through, since the auth pages are where it becomes an account.
- `starter:install` registers a subclass of each from `lib/app/middleware/`. An app installed with 1.11.6 or earlier has `handle`-based copies there, which redirect after the build, record no intended URL and do not let a guest through.

## What the provider wires

`MagicStarterServiceProvider.register()` binds the manager under `'magic_starter'`, registers the `AuthRestored` reload (only when the restore changed the user) and the `onLogin` call on `AuthLogin`, the guest record and claim listeners when `guest_auth` is on, the analytics preference listeners when `analytics` is on (apply the account's choice on sign-in and restore, drop the device copy on sign-out), registers the required-update route and its global middleware when `required_update` is on, and declares the session identity (user plus team) and the store billable. `boot()` warns when `teams` is on without a resolver, defines the `starter.*` Gate abilities (each denies a guest; redefine one after this provider to change it), installs the modal theme's overlay presentation on magic's router, primes the web build info for `releases` and `app_update`, starts the required-update check when `required_update` is on, and attaches the auth-state listeners: forget the intended URL on sign-out, declare or release the push identity, apply the user's saved locale (`localization.apply_user_locale`), and the before-logout hooks that release the push device and revoke the token. With `analytics` on, `boot()` first throws a `StateError` when `applyAnalyticsOptOut` is unset, and last applies an opt-out cached on the device.
