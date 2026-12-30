# Authentication

The feature-gated sign-in surface of the starter: login, registration, password reset, email verification, two-factor, social, one-time code, guest and handoff, and the controllers behind them.

- [Introduction](#introduction)
- [Login Flow](#login-flow)
    - [Cancelled Deletion](#cancelled-deletion)
- [Registration](#registration)
    - [Extra sign-up fields](#extra-sign-up-fields)
- [Pending Sign-Up](#pending-sign-up)
- [Forgot Password](#forgot-password)
- [Verify Email](#verify-email)
  - [The Notice Page](#verify-email-notice)
- [Landing After Sign-In](#next)
- [Sign-In Handoff](#handoff)
- [Device-Code Sign-In](#device-code)
- [Reset Password](#reset-password)
- [Two-Factor Authentication](#two-factor-authentication)
    - [Two-Factor Challenge](#two-factor-challenge)
    - [Enabling Two-Factor](#enabling-two-factor)
    - [Recovery Codes](#recovery-codes)
- [Social Login](#social-login)
    - [The MagicStarterSocialAuth Contract](#the-magicstartersocialauth-contract)
    - [Sign-up fields through a bridge](#social-sign-up-fields)
    - [Confirmation by mail](#social-link-confirmation)
- [OTP Flow](#otp-flow)
    - [Sending an OTP](#sending-an-otp)
    - [Resend countdown](#resend-countdown)
    - [Refusals](#refusals)
    - [Verifying an OTP](#verifying-an-otp)
- [Code Surfaces](#code-surfaces)
- [Guest Sessions](#guest-sessions)
- [Guest Claim](#guest-claim)
- [Logout](#logout)
    - [Before-Logout Hooks](#before-logout-hooks)
- [Onboarding Steps](#onboarding-steps)
- [Identity Modes](#identity-modes)
- [Feature Gates](#feature-gates)
- [Controllers](#controllers)
- [Views](#views)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

The authentication module is built on the Magic framework and driven by opt-in configuration flags. It covers login, registration, password reset, email verification, two-factor authentication, social login, one-time codes by phone or email, guest authentication and sign-in handoff.

These controllers split the responsibilities (the handoff controller is covered under [Sign-In Handoff](#handoff)):

| Controller | Scope |
|-----------|-------|
| `MagicStarterAuthController` | Login, register, forgot/reset password, email verification, social sign-in, two-factor challenge, logout |
| `MagicStarterGuestAuthController` | Device-ID-based guest login |
| `MagicStarterOtpController` | One-time code send and verify, by phone or email |

Every controller follows the Magic singleton pattern (`static T get instance => Magic.findOrPut(T.new)`) and mixes in `NavigatesRoutes` and `CompletesSignIn`; the auth, guest and OTP controllers add `MagicStateMixin` and `ValidatesRequests`.

> [!NOTE]
> All auth routes are registered under the configurable prefix `MagicStarterConfig.authPrefix()` (default `/auth`). Guest-facing routes use `GuestLayout`; post-login routes use `AppLayout`.

<a name="login-flow"></a>
## Login Flow

Call `MagicStarterAuthController.instance.doLogin()` with the user's credentials. The controller builds the identity payload based on the active [identity mode](#identity-modes), sends `POST /auth/login`, and handles the response:

```dart
await MagicStarterAuthController.instance.doLogin(
  email: form['email'],
  phone: form['phone'],
  password: form['password'],
  rememberMe: form.value<bool>('remember_me'),
);
```

`rememberMe` is sent as `remember_me`. `anilcancakir/magic-starter-laravel` reads it from 1.0.0; up to 0.0.64 (published as `fluttersdk/magic-starter-laravel`) ignores it, so the "remember me" checkbox changes nothing there. On 1.0.0 the checkbox changes the token lifetime only once the backend sets `MAGIC_STARTER_REMEMBER_ME_EXPIRATION` (`remember_me_expiration_minutes`, in minutes). That setting and `MAGIC_STARTER_TOKEN_EXPIRATION` both default to `null`: a remembered sign-in then gets the ordinary lifetime, and when both are `null` the token does not expire unless `sanctum.expiration` says so.

The login flow has three possible outcomes:

1. **Success**: the controller hands the body to `CompletesSignIn.completeSignIn()`, the one path every token takes (password, social, two-factor challenge, OTP and guest): it extracts `token` and `user` from the nested `data` key, calls `Auth.login()`, shows the `social.deletion_cancelled` toast when `data.deletion_cancelled` is `true` (a sign-in during the grace period of a scheduled account deletion cancels it; an app can show [its own page](#cancelled-deletion) instead), sets success state, and calls `navigateHome()`. That is the intended url a bounced deep link recorded, read once through `MagicRouter.pullIntendedUrl()`, and `MagicStarterConfig.homeRoute()` only as the fallback when nothing was recorded or the recorded value is not an in-app path. An intent belongs to the session that asked for it: `MagicStarterServiceProvider` listens to `Auth.stateNotifier` and discards it whenever the state goes to signed-out, so it never reaches the next person on the device. That covers the sign-out a user asks for, the account deletion, and the one the app performs on its own when a token refresh fails, since all three go through the same notifier. No host wiring is needed; the provider boots in every starter app.
2. **Two-factor required**: the controller detects the challenge flag and navigates to `MagicStarterConfig.twoFactorChallengeRoute()` with the encrypted token as a query parameter. No login occurs yet. An answer whose `two_factor_token` is missing, empty or not a string opens no challenge: it is an unusable answer (`server`), since the challenge cannot be submitted without it.
3. **Failure**: `lastLoginFailure` names the kind (see below), and `handleApiError()` sets the error state: the sentence the server wrote for the person on a 4xx or for a feature staff switched off, else one for the kind. That is `auth.login_failed` for `credentials` and `validation`, `errors.network_error` for `network`, `magic.too_many_requests` for `throttled` and `errors.unexpected` for `server`, so only an answer about the credentials mentions them.

> [!IMPORTANT]
> Two-factor detection checks **both** `response['two_factor']` and `response['data']['two_factor']`. Some backends nest the flag differently, and the controller handles both variants.

A `_isSubmitting` guard prevents double-submit: concurrent calls to `doLogin()` are silently discarded.

`doLogin`, `doTwoFactorChallenge`, `doRegister` and `verifyOtp` are public sign-ins and go out through `Http.withoutSession`, so a refused attempt does not end an open session, such as a guest's. Your app's own network interceptors run, the open session's token is left out, and a 401 neither refreshes it nor signs out. An interceptor of your app that attaches a session's credential has to skip a request whose `withoutSession` is true. One that sends the request again itself has to use `Http.withoutSession` for it. A network driver that does not implement `LeavesSessionOut` sends them as any other request; `DioNetworkDriver` and `Http.fake()` implement it. A [social sign-in](#social-login) is posted by your bridge, not by these methods: a 401 it receives through a plain `Http` call still ends the guest's session.

A host that overrides the `auth.login` view reads why a sign-in failed from `MagicStarterAuthController.lastLoginFailure`, a `MagicStarterLoginFailure?`. It is `null` until an attempt fails and is cleared when the next attempt starts, so a successful sign-in leaves it `null`; it is set before the error state notifies, so a listener that sees the error sees its kind. `doRegister`, `doForgotPassword`, `doResetPassword`, `doTwoFactorChallenge` and a social sign-in (`doSocialSignIn`) share that error state, so each clears the field as it starts and never leaves a password kind behind their error. The kind and the field errors left by a `doLogin` made while the provider is open are cleared the same way once the social flow ends in an error or a session; a cancelled flow keeps them, since that error is still on screen. A call dropped by the double-submit guard changes nothing.

For a throttled attempt, `lastLoginRetryAfter` is a `Duration?` read from the 429's `Retry-After` header, so a view can say how long to wait. It accepts whole seconds or an HTTP date (measured against the clock when the answer arrives, never negative), and is `null` when the header is missing or unreadable, or the number is negative. It is set and cleared with `lastLoginFailure` and does not count down, so a view that shows a countdown runs its own timer. The default sign-in view shows no countdown. A web client reads the header only when the API lists `Retry-After` in the CORS `exposed_headers`; otherwise the value is `null`.

| Value | When |
|:------|:-----|
| `credentials` | The server answered 401: the email or password did not match |
| `validation` | The server answered 422, or the password was empty, or neither an email nor a phone was given (both before any request) |
| `throttled` | The server answered 429 |
| `server` | Any other non-2xx status (5xx, 403, 404 ...), or a 2xx the client cannot sign in with |
| `timeout` | A `TimeoutException` was thrown; Magic's Dio driver reports its own timeouts as `network` |
| `network` | No answer reached the app: the driver answered status 0 (offline, connection refused, Dio timeout) or a `SocketException` was thrown |
| `unexpected` | Any other failure thrown before the answer was classified; a throw while reporting a classified answer (a malformed error body) keeps that class |

```dart
final controller = MagicStarterAuthController.instance;

await controller.doLogin(email: email, password: password);

switch (controller.lastLoginFailure) {
  case null:
    break;
  case MagicStarterLoginFailure.credentials:
    // The email or password did not match: say so under the password field.
    passwordError = trans('auth.login_failed');
  case MagicStarterLoginFailure.validation:
    // A 422 puts its messages on the fields; a local check (an empty
    // password, no email or phone) sets the state error, which an earlier
    // attempt's field errors must not hide.
    if (controller.isError) showBanner(controller.rxStatus.message);
  default:
    // A server, throttling or device failure says nothing about the password;
    // its sentence is the state error, not a field error.
    showBanner(controller.rxStatus.message);
}
```

The login, register, forgot-password and reset-password views hint their fields (`username`/`email`, `password`, `newPassword`, `telephoneNumber`) so a password manager or the OS keychain can fill them. The login, register and reset-password forms sit in an `AutofillGroup` that cancels on dispose, and the login and register forms stay mounted while the request is in flight; the context is committed (`TextInput.finishAutofillContext(shouldSave: true)`) only once the server has answered an email and password sign-in (`completeSignIn(saveCredentials: true)`) or a registration with a session, and before `Auth.login()` runs, because the guest redirect can remove the form while the session is still being stored. A refused attempt, a two-factor challenge, a provider or one-time-code sign-in, and a background guest session are never offered for saving; a session the device then fails to store still is, because the server accepted the password.

`Auth.login()` dispatches magic's `AuthLogin` event, which `MagicStarterServiceProvider` listens for to call the host's `MagicStarter.useLogin()` hook (see [Login Callback](../architecture/manager.md#login-callback)), unawaited and logged on failure. It fires for every sign-in path this package ships: password (above), [two-factor challenge](#two-factor-challenge), [social login](#social-login), guest login (`MagicStarterGuestAuthController.doGuestLogin()`) and [OTP verification](#verifying-an-otp), and never for a cold-boot restore of a stored session.

<a name="cancelled-deletion"></a>
### Cancelled Deletion

A sign-in during the grace period of a scheduled account deletion cancels it, and the answer carries `data.deletion_cancelled`. By default that is the `social.deletion_cancelled` toast, then home. To say it on a page of your own, set its path:

```dart
'routes': {
  'deletion_cancelled': '/account/welcome-back',
},
```

Such a sign-in (password, one-time code, social and every other one that goes through `completeSignIn`) then opens that page with no toast. The key takes a plain path with no query of its own. The starter registers no route and no view for the page: register it yourself, not behind the `guest` middleware, which would send the signed-in viewer home.

The intended URL is neither read nor cleared on the way there. Only a sign-in reads it, so give the page's continue button the same choice:

```dart
MagicRoute.to(
  MagicRouter.instance.pullIntendedUrl() ?? MagicStarterConfig.homeRoute(),
);
```

Two cases keep the toast and do not open the page: a sign-in that does not navigate (`completeSignIn(navigate: false)`), and one the viewer left before the session was opened (`stillWanted` answers `false` then). Leaving while the session is being stored still opens the page, so the `guest` redirect closing a sign-in screen at that moment does not lose it.

<a name="registration"></a>
## Registration

`doRegister()` collects `name`, `email`/`phone` (per identity mode), `password`, and `password_confirmation`:

```dart
await MagicStarterAuthController.instance.doRegister(
  name: form['name'],
  email: form['email'],
  phone: form['phone'],
  password: form['password'],
  passwordConfirmation: form['password_confirmation'],
  subscribeNewsletter: form.value<bool>('subscribe_newsletter'),
);
```

`name` is optional: an app whose sign-up asks for no name leaves it out, and the request then carries no `name` key. The backend refuses that by default: `magic-starter-laravel` accepts it once `MAGIC_STARTER_REGISTRATION_REQUIRES_NAME` is `false` (`registration.requires_name`), and answers a 422 otherwise. `MagicStarterRegisterView` asks for a name and sends it.

When the `newsletter` feature is active and `subscribeNewsletter` is `true`, the payload includes `subscribe_newsletter: true`.

<a name="extra-sign-up-fields"></a>
### Extra sign-up fields

A sign-up view of your own sends its own fields, such as a referral code, with `extra`. The backend has to accept them (its `RegisterRequest` and `CreatesUsers`).

```dart
await MagicStarterAuthController.instance.doRegister(
  email: email,
  password: password,
  passwordConfirmation: confirmation,
  extra: {'referral_code': code},
);
```

A null value is left out. A key the starter writes itself (`name`, `email`, `phone`, `password`, `password_confirmation`, `invitation`, `subscribe_newsletter`) fails an assert, and is dropped in a release build. The other ways an account is created take the same map:

| Call | What happens to `extra` |
|:-----|:------------------------|
| `MagicStarterOtpController.verifyOtp` | Sent with the code, unless the backend reports that a code cannot create an account (`features.otp_registration` of `GET settings`, known with [remote config](./remote-config.md) on). Its own keys are `phone`, `email`, `code` and `name`. |
| `MagicStarterAuthController.doSocialSignIn` | Handed to a bridge that implements [`MagicStarterSocialSignInExtra`](#social-sign-up-fields). |

An invitation link opens the register route with `next`, `email` and `invitation` in the query (see [Teams](./teams.md#accepting-invitations)). `MagicStarterRegisterView` fills the email field from `?email=` and passes `?invitation=` to `doRegister(invitation: ...)`, which sends it as `invitation` while the `teams` feature is on. When the invited address is the one registered, the server verifies it, joins the team and answers a top-level `joined_team`.

The response determines the post-registration flow:

- **Auto-login**: when the server returns `token` + `user` in `data`, the controller calls `Auth.login()` and navigates home. When an `invitation` was sent and the response carries a `joined_team` object, it first drops an intended url that points at that invitation (a spent link) and toasts `teams.invite_accepted`.
- **Email verification required**: when no credentials are returned, the controller navigates to the login page so the user can verify their email first.
- **Pending**: a `202` opens no session and leads to the waiting page, see [Pending Sign-Up](#pending-sign-up).

> [!TIP]
> Registration is gated by `MagicStarterConfig.hasRegistrationFeatures()`. When disabled, the registration route is not registered and the view is inaccessible.

<a name="pending-sign-up"></a>
## Pending Sign-Up

A backend with `Features::pendingSignUp()` on (`magic-starter-laravel` 1.15.0, off by default) opens no session until the address of a registration is proven. It answers `202` with a handle, and the status alone decides: a server with the feature off keeps answering `201`. The pages and routes follow `features.registration`.

| Page | Route | View key | What it does |
|:-----|:------|:---------|:-------------|
| Waiting | `/auth/pending-sign-up` (guest only) | `auth.pending_sign_up` | "I have verified", send again, change the address, back to sign-in. It asks once more when the app returns to the foreground and never polls. When there is nothing left to mail, send again asks for the session before it gives the wait up |
| Mailed link | `/auth/verify-sign-up` | `auth.verify_sign_up` | Replays the signed link, signs in where its sign-up waits, and elsewhere says that the address is confirmed or the link is dead |

A used address looks like a free one on both pages, as the server answers them alike.

The handle is a secret like a token. `MagicStarterPendingSignUpController` keeps it in the Vault and sends it in request bodies only, and drops it once it is swapped for a session, refused, expired, replaced or signed out. The waiting page opens again from it after a restart; the sign-in page links to it nowhere, so navigate to `MagicStarterConfig.pendingSignUpRoute()` where your app wants to offer it.

The link proves the address wherever it is opened, and signs in only on the device the sign-up waits on, with that device's handle. Anywhere else the page says that the address is confirmed and offers sign-in; the waiting page then signs in with "I have verified". A session of another account that is no guest is left alone.

To turn it on in an app:

1. Switch the feature on in the backend and point its `frontend_url` at your app.
2. Add an app link (universal link) for `/auth/verify-sign-up`; the web client needs none.
3. Merge the `magic_starter.pending_sign_up.*` keys and `magic_starter.titles.pending_sign_up` and `verify_sign_up` into your language files. The package ships English in `en.stub`; a Turkish app adds these:

```json
{
  "magic_starter": {
    "titles": {
      "pending_sign_up": "E-postanızı kontrol edin",
      "verify_sign_up": "E-postanızı doğrulayın"
    },
    "pending_sign_up": {
      "change": "Başka bir adres kullan",
      "change_failed": "Adresi değiştiremedik. Kontrol edip yeniden deneyin.",
      "change_submit": "E-postayı bu adrese gönder",
      "check": "Doğruladım",
      "check_failed": "Şu an kontrol edemedik. Lütfen yeniden deneyin.",
      "check_in": "Doğruladım · :time",
      "dead_link": "Bu bağlantı geçersiz ya da süresi dolmuş.",
      "gone": "Bu kayıt artık geçerli değil. Giriş yapın ya da yeniden kayıt olun.",
      "hint": "Kaydı tamamlamak için e-postadaki bağlantıyı açın. Birkaç dakika sürebilir; gereksiz posta klasörüne de bakın.",
      "link_failed": "Adresinizi şu an doğrulayamadık. Lütfen yeniden deneyin.",
      "not_yet": "Bu adres henüz doğrulanmadı. E-postadaki bağlantıyı açıp yeniden deneyin.",
      "proven": "Bu adres doğrulandı.",
      "proven_elsewhere": "Adres doğrulandı. O hesapla giriş yapmak için önce çıkış yapın.",
      "resend": "E-postayı yeniden gönder",
      "resend_in": "E-postayı yeniden gönder · :time",
      "retry": "Yeniden dene",
      "retry_in": "Yeniden dene · :time",
      "send_error": "E-postayı gönderemedik. Lütfen yeniden deneyin.",
      "sent": "Yeni bir e-posta gönderdik.",
      "sent_to": "Şu adrese e-posta gönderdik",
      "verifying": "Adresiniz doğrulanıyor..."
    }
  }
}
```

`starter:publish --tag=views:auth` copies both views for your own design, and `MagicStarter.view.register` replaces either one.

<a name="forgot-password"></a>
## Forgot Password

Sends a password reset link via `POST /auth/forgot-password`:

```dart
await MagicStarterAuthController.instance.doForgotPassword(
  email: form['email'],
);
```

On success the controller keeps the address as `resetLinkEmail`, starts `resendCountdown` (a `ValueListenable<int>` of seconds) and sets success state. No navigation occurs: `MagicStarterForgotPasswordView` turns into the sent page, which shows:

- `auth.reset_link_sent_title` in the auth theme's `sentTitleClassName`, or its `titleClassName` when that is null;
- `auth.reset_link_sent_to` and the address masked by `magicStarterMaskEmail` (`alice@example.com` reads `a***@example.com`: the first character, three stars whatever the length, the whole domain; a value without a local part or an `@` reads `***`);
- `auth.reset_link_expires` with `:minutes` from `magic_starter.password_reset.link_expires_minutes` (default `60`, Laravel's `auth.passwords.users.expire`);
- `auth.reset_link_junk_hint`;
- a primary "Back to Sign In" button (`auth.back_to_login`) to `routes.login`, which takes focus when the page shows so a TV remote has a stop;
- a ghost resend button reading `auth.resend_reset_link_in` with `:time` as `m:ss` (`h:mm:ss` from an hour up) while the countdown runs, and `auth.resend_reset_link` once it reaches zero.

The countdown starts from `magic_starter.password_reset.resend_seconds` (default `60`, Laravel's `auth.passwords.users.throttle`): inside that window the password broker sends no second link while `magic-starter-laravel` still answers 200, so a shorter wait would offer a resend that never arrives. A resend calls `doForgotPassword` again with the same address and restarts the countdown. A refused resend (the `429` of the `magic-starter-auth-password-reset` limiter, or a `422`) keeps the sent page and shows the message in the card's error banner, as the form does. The `footer` slot renders on both the form and the sent page. Leaving the page calls `forgetResetLink()`, which drops the address and stops the countdown, so the next visit opens on the form. The address is never logged.

The sent page reads these keys, with their English defaults in `assets/stubs/install/en.stub`:

| Key | English default |
|:----|:----------------|
| `auth.reset_link_sent_title` | `Check your email` |
| `auth.reset_link_sent_to` | `We sent a password reset link to` |
| `auth.reset_link_expires` | `The link is valid for :minutes minutes.` |
| `auth.reset_link_junk_hint` | `Not there? Check your junk folder.` |
| `auth.resend_reset_link` | `Resend link` |
| `auth.resend_reset_link_in` | `Resend link · :time` |

A fresh `starter:install` writes them to `assets/lang/en.json`; an existing app adds them, and its other locales, by hand. `auth.reset_link_sent` is no longer read.

The sent page is themed through `MagicStarterAuthTheme`, and every default is the look above:

- `sentMarkClassName`, `sentMarkIconClassName` and `sentMarkIcon` style the round mark and its glyph (a green check by default; pass `Icons.mail_outline` for an envelope). The reset password success state keeps its own `successMark*` fields.
- `sentTitleClassName` styles the heading; null falls back to `titleClassName`.
- `sentEmailClassName`, `sentNoteClassName` and `sentHintClassName` style the address, the two sentences and the junk-folder hint.
- `sentBodyClassName` is the column around the mark, heading and sentences.
- `sentActionsClassName` is the box around "Back to Sign In" and "Resend". Its `items-*` sets the buttons' width, so `'flex flex-col items-stretch gap-3 tv:flex-row tv:justify-center tv:items-center tv:gap-4'` stacks them full width on a phone and puts them side by side at their own width on a television, provided `sentPrimaryButtonClassName` and `resendButtonClassName` leave out `w-full`.
- `sentPrimaryButtonClassName` styles "Back to Sign In"; null falls back to `formTheme.primaryButtonClassName`.

See [Manager](../architecture/manager.md#auth-theme) for the defaults and a television example.

<a name="verify-email"></a>
## Verify Email

Registered with `magic_starter.features.email_verification`. The verification mail of `magic-starter-laravel` opens `/auth/verify-email?id=...&hash=...&expires=...&signature=...`. `MagicStarterVerifyEmailView` reads the four query parameters once in `didChangeDependencies` and calls `doVerifyEmail`, which replays them as `GET /email/verify/{id}/{hash}?expires=...&signature=...`; the API's `signed` middleware checks them against its own host. On success a signed-in user is restored so `email_verified_at` lands, and the page offers Continue (home) or Back to Sign In. Any refusal (a bad or expired signature, a changed address), and any link whose `id` is not key-shaped or whose `hash` is not a sha1, shows `magic_starter.email_verification.verify_failed`; the malformed link is never sent. A reader signed in as a different user sees `verify_success_other` instead of the second-person copy.

The route sits outside the `guest` group: the link is opened signed in as often as signed out, and `guest` would send a signed-in reader home before the link was replayed.

Proving an address can end the account's sessions on the server. The page then says that the address is confirmed and how to sign in again: with a mailed code while `features.email_otp` is on, or by resetting the password.

<a name="verify-email-notice"></a>
### The Notice Page

An account the server still wants a proven address from waits at `/auth/verify-email-notice` when it opens a page behind the `verified` middleware (see [Middleware](./middleware.md#ensureemailverified)). `MagicStarterVerifyEmailNoticeView` shows the address the link went to and offers a check, the mail again, another address, support while `features.support` is on, signing out and deleting the account. Replace it under `auth.verify_email_notice`; its slots are `header` and `footer`. It is driven by `MagicStarterAuthController`:

| Member | What it does |
|--------|--------------|
| `verificationEmail` | The address the last link went to. |
| `checkVerification()` | Reads the user from the server, puts it on `Auth` and answers whether nothing holds the account any more. A proven account goes on to the page it asked for. When the session is over the app goes to the login route and says `magic_starter.email_verification.notice_signed_out`: a proof given elsewhere can end a session and so can any other revocation, so it calls the address confirmed only if the link was opened. |
| `resendVerification()` | Sends the mail again and answers whether one went out. While `verificationResendCountdown` runs it asks for patience and sends nothing. |
| `isVerificationMailSent` | Whether the last call sent a mail, until the next call or another account. |
| `verificationResendCountdown` | Seconds until the next mail, started by a mail that went out and by a 429 (from its `Retry-After`, else `magic_starter.email_verification.resend_seconds`), by no other refusal. |
| `changeVerificationEmail(email)` | Saves another address (`PUT /user/profile` with `email`), which the server mails a link to. A refused address reads as `magic_starter.email_verification.notice_change_failed`; the page never shows the server's reason. A 429, a server that failed and no connection each show their own sentence. Check the format before you call it. |

The page shows a Back link while home is open to the account. With the `verified` middleware on the home route, or registered globally, there is no open page to go back to and the link is not drawn. The Gates `starter.verify-email` and `starter.update-email` hide the resend button and the change of address, as on the Profile page. A guard of your own that does not implement `RefreshesUser` may answer from its cache, so a check that still finds the account held says that it could not check, not that the address is unproven.

Sign out with `MagicStarter.signOut()`, which also drops the answer of a call still out.

<a name="next"></a>
## Landing After Sign-In (`?next=`)

`MagicStarterLoginView` and `MagicStarterRegisterView` read a `next` query once when they open. A valid in-app path becomes the router's intended url (`MagicRouter.setIntendedUrl`), so the sign-in or sign-up that follows from that screen (password, social, two-factor, OTP, registration) lands there through `navigateHome()`. Without `next`, or with one that is not valid, the screens record nothing and leave an intent `EnsureAuthenticated` recorded alone.

A valid `next` has exactly one leading `/` (`//host` is another origin), at most 512 characters, no backslash, no whitespace, separator or other `\p{C}` character (controls, format characters such as U+202E, private use, unassigned), the same rule as the backend's `SameAppPath`, no `..` path segment (percent-encoded included). Anything else is ignored silently.

<a name="handoff"></a>
## Sign-In Handoff

Registered with `magic_starter.features.handoff`. Another surface that has already authenticated the visitor (a landing page, a mail) asks `magic-starter-laravel` for a one-time code (`POST auth/handoff`, authenticated) and opens the app at `/auth/handoff?code=<code>&next=<path>`, on the web or through a Universal Link or App Link that resolves to the same route. No bearer token travels in a url.

`MagicStarterHandoffView` reads `code` and `next` once and calls `MagicStarterHandoffController.handOff`:

1. **With a code**, the controller posts it to `POST auth/handoff/exchange`. The answer is a login answer plus `data.next`, held in memory only.
   - The page asks "Sign in as <email or name>?" with Continue and Cancel before anything changes, with or without an open session. Without one the question is what stops a login CSRF: a link carrying an attacker's own code would otherwise sign the visitor in to the attacker's account. `handoff.confirm_without_session` (default `true`) is the one knob: an app may set it to `false` to skip that tap when no session is open; over an open session the page always asks.
   - Continue signs any open session out through `MagicStarterAuthController.logout()` (before-logout hooks included), records `data.next` (validated like `?next=`; the query `next` is ignored once a code is exchanged, since it is not bound to the code) as the intended url and concludes through `completeSignIn`, so a two-factor answer opens the challenge and its success lands on `next` too.
   - Cancel goes home with an open session untouched, or to the sign-in screen without one. The exchange already minted a token on the server (and cancelled a scheduled account deletion), so a declined answer, one dropped by leaving the page, and one that lands after the page closed are revoked with `POST auth/logout` presenting that token on the same bare driver: best effort, never logged, never touching the open session. A two-factor answer carries no token and revokes nothing.
   - A refused code (the backend's one 422 shape, `code: handoff_expired`), a transport failure or an answer that is neither a session nor a challenge (one with a non-empty string `two_factor_token`) changes nothing: home over a session, the sign-in screen without one, with one toast (`magic_starter.handoff.expired`) that never tells which of those it was.
2. **Without a code** but with a valid `next`: signed in, the visitor goes to `next`; signed out, to `handoff.signed_out_route` (default `routes.login`) carrying `?next=`, which the login and register screens honour.
3. **With neither**: home when signed in, the sign-in screen otherwise.

The route sits outside the `guest` group and carries no `auth` middleware: a visitor with an open session has to reach the confirmation. The exchange goes out on a bare `DioNetworkDriver` with the `Http` facade driver's origin, timeout, default headers and HTTP adapter but none of its interceptors, so magic's `AuthInterceptor` neither attaches the open session's bearer nor answers a 401 with its refresh-or-logout path, and no devtools recorder keeps the answer, which carries the new token. The code, the token and the handed email are never logged; the email (or name) appears only on the confirmation. An app overrides the page through the registry key `auth.handoff`.

The code stays in the browser history entry of `/auth/handoff?code=...`. It is single use, but removing it from history is the app's job; the starter does not rewrite the address bar. A web host should also send `<meta name="referrer" content="strict-origin">` so the code never rides a same-origin `Referer` into a server log.

The exchange mints its token before the visitor confirms. A visitor who closes the tab on "Sign in as ...?" leaves that token alive until it is revoked by hand, because the page can only revoke on Cancel or when it is left through the app.

<a name="device-code"></a>
## Device-Code Sign-In

Registered with `magic_starter.features.device_code`. A device that cannot type in (an Apple TV) shows a code and a QR code at `/auth/device`, and a signed-in phone approves it at `/auth/device/approve?code=`; the TV's poll then receives the session and concludes through `completeSignIn`. A link code approved from another network has to be typed from the TV, and an account with two-factor confirmed is asked for proof. The registry keys are `auth.device_code` and `auth.device_approve`. The page is [Device-Code Sign-In](./device-code-sign-in.md).

<a name="reset-password"></a>
## Reset Password

Completes the password reset using the token from the email link, `/auth/reset-password?token=...&email=...`. Both values are query parameters, not path segments. The view reads them once in `didChangeDependencies` through `MagicRouter.instance.queryParameterOf(context, ...)`, which answers for the page the view sits in; `initState` cannot read route state, and the static `queryParameter()` answers for whichever page was built last:

```dart
@override
void didChangeDependencies() {
  super.didChangeDependencies();
  if (_token != null) return;

  _token = MagicRouter.instance.queryParameterOf(context, 'token') ?? '';
  _email = MagicRouter.instance.queryParameterOf(context, 'email') ?? '';
}

await MagicStarterAuthController.instance.doResetPassword(
  token: _token!,
  email: _email!,
  password: form['password'],
  passwordConfirmation: form['password_confirmation'],
);
```

On success, the controller sets success state and the view turns into a confirmation: the success mark, the `auth.password_reset_success` message and a link back to login, without the form's title and subtitle. The link takes focus when the page shows, so a TV remote has a stop to press Select on.

A custom `auth.reset_password` view can ask whether the link still works before it shows the form. `checkResetToken` posts `{token, email}` to `POST /auth/reset-password/check`, which does not consume the token:

```dart
final bool? usable = await MagicStarterAuthController.instance.checkResetToken(
  token: _token!,
  email: _email!,
);
```

| Answer | When | What the page shows |
|:-------|:-----|:--------------------|
| `true` | 204 | The form |
| `false` | 422 | That the link no longer works |
| `null` | Anything else: the 404 of a backend without the route, a 429, a 5xx, no network | The form; the reset itself still validates the token |

The call leaves the controller's state, field errors and loading state alone, so the page keeps its own flag while it waits. The shipped view does not call it.

Call it once, when the page opens. The backend counts the link request, the check and the reset together, three a minute per IP and email, so a check on every rebuild leaves the reset itself with a 429.

<a name="two-factor-authentication"></a>
## Two-Factor Authentication

Two-factor authentication spans two contexts: **challenging** (during login) and **managing** (in profile settings).

<a name="two-factor-challenge"></a>
### Two-Factor Challenge

When `doLogin()` detects a two-factor requirement, it navigates to the challenge view with the encrypted `two_factor_token`. The user enters either a TOTP code from their authenticator app or a recovery code:

```dart
await MagicStarterAuthController.instance.doTwoFactorChallenge(
  twoFactorToken: token,
  code: form['code'],         // TOTP from authenticator
  // OR
  recoveryCode: form['recovery_code'],  // One-time recovery code
);
```

The challenge page follows `features.two_factor_challenge`, which follows `features.two_factor` while unset or null. An app whose staff use a second factor, and which does not offer it to its users, sets `two_factor_challenge` to `true` and leaves `two_factor` off: the page exists and no settings row does. With the switch off and no `auth.two_factor_challenge` route of your own, a sign-in answered by a challenge says the server's answer is invalid and stays on the sign-in page.

Exactly one of `code` or `recoveryCode` must be provided; the controller asserts this invariant in debug builds. On success, the flow completes the same as a normal login: `Auth.login()` followed by navigation to home.

<a name="enabling-two-factor"></a>
### Enabling Two-Factor

Enabling 2FA is a multi-step process managed by `MagicStarterProfileController`:

1. **Enable**: `doEnableTwoFactor(proof:)` calls `POST /two-factor-authentication`. Returns a map containing `secret`, `qr_url`, `qr_svg`, and `recovery_codes`.
2. **Confirm**: `doConfirmTwoFactor(code:)` calls `POST /two-factor-authentication/confirm` with the TOTP code from the authenticator app. In a view of your own, call `Auth.restore()` once `MagicStarterTwoFactorModal.show` has answered `true`, so the next confirmation knows two-factor is on; earlier, the refreshed user remounts the app and takes the recovery codes off the screen.
3. **Disable**: `doDisableTwoFactor(proof:)` uses Laravel method spoofing (`{'_method': 'DELETE'}`) via `Http.post()`, then restores the user.

> [!NOTE]
> The `isTwoFactorEnabled` getter reads `two_factor_enabled` from the authenticated user model. Use it to conditionally render the enable/disable UI.

<a name="recovery-codes"></a>
### Recovery Codes

Recovery codes can be viewed and regenerated via `MagicStarterProfileController`:

```dart
// View existing codes (requires a step-up proof)
final codes = await controller.getRecoveryCodes(proof: proof);

// Regenerate codes (requires a step-up proof)
final newCodes = await controller.doRegenerateRecoveryCodes(proof: proof);
```

Both methods call endpoints under `/two-factor-recovery-codes`. Like enabling and disabling 2FA, they take a `proof` map: `{'password': ...}` for an account with a password, `{'code': ...}` or `{'confirmation_token': ...}` for one without, `{}` for a guest. See [Confirming Identity](identity-confirmation.md) for how the starter produces one.

<a name="social-login"></a>
## Social Login

Social login is feature-gated via `magic_starter.features.social_login`. The starter owns the screens (the "Continue with" buttons on login and register, the [Connected accounts](connected-accounts.md) page, the identity-confirmation dialog) and what a sign-in concludes (a session, a two-factor challenge, a cancelled deletion). The provider SDKs and the backend calls belong to a **bridge** the app registers, so this package depends on no social login package.

```dart
MagicStarter.useSocialAuth(AppSocialAuth());
```

While a bridge is registered and the feature is on, login and register render one button per provider the bridge offers, and the Connected accounts page is reachable from the settings hub. Without a bridge the buttons and the hub row are absent: the feature flag alone renders nothing. The page's route is registered on the feature alone, since the bridge is set after the routes are.

`magic_social_auth` installs the bridge for you: `social:install` publishes `lib/app/providers/social_auth_starter_service_provider.dart`, which implements the contract below over `SocialAuth` and calls `MagicStarter.useSocialAuth`. See its [installation guide](https://anilcancakir.com/magic/docs/social_auth/getting-started/installation).

### The MagicStarterSocialAuth Contract

```dart
abstract class MagicStarterSocialAuth {
  List<String> providers();                       // in display order: google, apple, ...
  String label(String provider);                  // 'Google'
  Widget icon(String provider);

  Future<Map<String, dynamic>> signIn(String provider);

  Future<Future<Map<String, dynamic>> Function()> beginConnect(
    String provider,
    Map<String, String> proof,
  );

  Future<String> confirm(String provider);        // the confirmation token
  Future<void> signOut();
}
```

| Method | Contract |
|---|---|
| `signIn(provider)` | Answers the backend's body untouched: a session (`{data: {user, token}}`, plus `data.deletion_cancelled` when the sign-in cancelled a scheduled deletion) or a challenge (`{two_factor: true, two_factor_token}`). Called synchronously from the user's tap, with no `await` before it, so a web implementation can still open its popup. A newer call supersedes a pending one. |
| `beginConnect(provider, proof)` | Starts linking a provider to the signed-in account and answers the call that finishes it. `proof` is minted fresh for every call and empty for a guest. Whatever needs the network before the provider opens (a link ticket) happens here, so the returned call opens the provider before its first `await`: on the web the starter runs it from a fresh user tap, elsewhere at once. It answers `{data: {provider, email}}`. |
| `confirm(provider)` | Re-authenticates the signed-in user with a linked provider and answers the confirmation token the backend issued. |
| `signOut()` | Signs out of every provider SDK that keeps a session of its own. The starter does not call it; the bridge `social:install` publishes signs Google out itself whenever `Auth.stateNotifier` goes to signed-out, and a bridge of your own has to do the same. |

Every failure surfaces as a `MagicStarterSocialException(code:, message:, cancelled:, data:)`. `cancelled` marks the user backing out, which the starter shows nothing for. Otherwise the starter shows the `social.<code>` sentence (`social_email_taken`, `flow_expired`, `step_up_required`, ...) and falls back to `message`. `data` is the `data` of the backend's refusal, which [confirmation by mail](#social-link-confirmation) needs; `toString()` leaves it out.

<a name="social-sign-up-fields"></a>
### Sign-up fields through a bridge

The bridge posts the exchange, so it has to send the fields. A bridge that also implements `MagicStarterSocialSignInExtra` receives them:

```dart
class AppSocialAuth
    implements MagicStarterSocialAuth, MagicStarterSocialSignInExtra {
  @override
  Future<Map<String, dynamic>> signInWithExtra(
    String provider,
    Map<String, Object> extra,
  ) {
    // Sign in with the provider, then post {...extra, 'your': 'keys'}.
  }

  // ... the MagicStarterSocialAuth methods
}
```

`signInWithExtra` is called only when there is a value to send; otherwise `signIn` runs as before. The bridge writes its own keys over `extra`, and opens the provider before its first `await`. With a bridge that does not implement it, a non-empty `extra` fails an assert, and a release build logs a warning and signs in without the fields.

The bridge published by `magic_social_auth` 2.1.0 or newer sends the fields. One published earlier does not until you add the lines of that package's [installation page](https://anilcancakir.com/magic/docs/social_auth/getting-started/installation), and `social:doctor` points that out. In the browser flow the fields travel on the code exchange, after the backend has created the account.

### What a Social Sign-In Does

`MagicStarterAuthController.doSocialSignIn(provider)` calls the bridge before anything is awaited, then concludes through the same `completeSignIn` as every other sign-in: a two-factor answer opens the challenge, a session logs in and goes home, and `deletion_cancelled` shows the "Account deletion cancelled" toast or opens [your own page](#cancelled-deletion). A cancelled flow shows nothing; a pending flow does not block a new tap.

> [!IMPORTANT]
> Provider sign-out is the bridge's job. The Google SDK keeps its own session, so a bridge of your own has to sign it out on every transition to signed-out (listen to `Auth.stateNotifier`), or the next sign-in skips the account picker. The published bridge does this.

### Language Keys

The screens read a `social.*` group (`continue_with`, `connect`, `disconnect`, `connected_accounts`, `confirm_identity`, `confirm_with`, `step_up_required`, `deletion_cancelled`, `deletion_scheduled`, and one sentence per backend refusal code), `profile.set_password`, `profile.set_password_description`, `profile.password_set`, `profile.password_set_failed` and `magic_starter.titles.connected_accounts`. A fresh `starter:install` writes them to `assets/lang/en.json`; an existing app adds them from `assets/stubs/install/en.stub`.

<a name="social-link-confirmation"></a>
### Confirmation by Mail

A backend with `social-link-confirmation` on (`magic-starter-laravel` 1.17.0, off by default) no longer refuses a person who signed up with a password and then presses "Continue with Google": it mails the address a link and answers `social_link_confirmation_required`. The device that started gets the session once the link is confirmed. The pages and routes follow `features.social_login`.

| Page | Route | View key | What it does |
|:-----|:------|:---------|:-------------|
| Waiting | `/auth/social-link` (guest only) | `auth.social_link` | "I have confirmed", send again (held for the server's `retry_after`), back to sign-in. It asks once more when the app returns to the foreground and never polls. When there is nothing left to mail, it asks for the session before it gives the wait up |
| Mailed link | `/auth/confirm-social-link` | `auth.confirm_social_link` | Carries the backend's caution and confirms only on a press, since mail scanners open links. Signs in where its sign-in waits, also when the link is spent already, and elsewhere says that the session opens on the device that started |

The handle of the wait is a secret like a token. `MagicStarterSocialLinkController` keeps it in the Vault and sends it in request bodies only, and drops it once it is swapped for a session, refused, expired, replaced or signed out. The waiting page opens again from it after a restart; navigate to `MagicStarterConfig.socialLinkRoute()` where your app wants to offer it.

To turn it on in an app:

1. Switch the feature on in the backend and point its `frontend_url` at your app.
2. Pass the refusal's data on in your bridge: add `data: error.data` to the `MagicStarterSocialException` it throws for a backend refusal. That line compiles from `magic_social_auth` 2.2.0, the release that follows this one and adds `SocialAuthException.data`; the bridge it publishes has the line already, and a bridge published earlier is edited or published again. Without it the page does not open and the person reads `social.social_link_confirmation_required`.
3. Add an app link (universal link) for `/auth/confirm-social-link`; the web client needs none.
4. Merge the `magic_starter.social_link.*` keys, `magic_starter.titles.social_link` and `confirm_social_link`, and `social.social_link_confirmation_required` and `social.social_email_unverified` into your language files. A Turkish app adds these:

```json
{
  "magic_starter": {
    "titles": {
      "confirm_social_link": "Girişi onaylayın",
      "social_link": "E-postanızı kontrol edin"
    },
    "social_link": {
      "check": "Onayladım",
      "check_failed": "Şu an kontrol edemedik. Lütfen yeniden deneyin.",
      "check_in": "Onayladım · :time",
      "confirm": "Onayla",
      "confirm_hint": "Yalnızca az önce giriş yapmayı denediyseniz onaylayın. Denemediyseniz bu sayfayı kapatın, hiçbir şey olmaz. Oturum, girişi başlattığınız cihazda açılır.",
      "confirmed": "Onaylandı. Oturum, işleme başladığınız cihazda açılır.",
      "dead_link": "Bu bağlantı geçersiz ya da süresi dolmuş.",
      "gone": "Bu giriş artık geçerli değil. Yeniden giriş yapın.",
      "hint": "Devam etmek için bağlantıyı açın. Birkaç dakika sürebilir; gereksiz posta klasörüne de bakın.",
      "link_failed": "Şu an onaylayamadık. Lütfen yeniden deneyin.",
      "not_yet": "Bağlantı henüz onaylanmadı. E-postadan açıp yeniden deneyin.",
      "resend": "E-postayı yeniden gönder",
      "resend_in": "E-postayı yeniden gönder · :time",
      "retry": "Yeniden dene",
      "retry_in": "Yeniden dene · :time",
      "send_error": "E-postayı gönderemedik. Lütfen yeniden deneyin.",
      "sent": "Yeni bir e-posta gönderdik.",
      "sent_to": "Şu adrese bir bağlantı gönderdik",
      "verifying": "Onaylanıyor..."
    }
  },
  "social": {
    "social_email_unverified": "Sağlayıcınız bu e-posta adresini doğrulamamış. Orada doğrulayın ya da başka bir yolla giriş yapın.",
    "social_link_confirmation_required": "Sağlayıcı hesabınızın e-posta adresine bir bağlantı gönderdik. Bağlantıyı açın, sonra yeniden giriş yapın."
  }
}
```

`starter:publish --tag=views:auth` copies both views for your own design, and `MagicStarter.view.register` replaces either one.

<a name="otp-flow"></a>
## OTP Flow

The one-time code flow is a two-step process managed by `MagicStarterOtpController`: a code goes to a phone number or an email address, and the code signs the person in. Each channel has its own flag, `magic_starter.features.phone_otp` and `magic_starter.features.email_otp`, matching the backend features of the same names. The `/auth/otp` route and the `auth.otp_verify` registry key exist while either is on.

`MagicStarterOtpVerifyView` asks for the channel that is on. With both on it starts on the phone field and offers a text action that switches to the email field and back; switching drops what was typed and any error. The code step names the email address the code went to, and "Resend code" sends a new one from there: a refusal keeps the field, since the last code still works. A right code whose sign-in could not be completed (`notCompleted` below) is spent, so the screen empties the field and asks for a new one with `magic_starter.otp.not_completed`. Leaving the screen forgets the recipient. While `resendCountdown` runs, "Resend code" is closed and reads `magic_starter.otp.resend_link_in` with `:time` as `m:ss`.

<a name="sending-an-otp"></a>
### Sending an OTP

Step 1 sends the code via `POST /auth/otp/send` to exactly one recipient:

```dart
await MagicStarterOtpController.instance.sendOtp(
  phone: '+905301234567', // E.164 format
);

await MagicStarterOtpController.instance.sendOtp(email: 'ayse@example.com');
```

On success, the controller transitions from `OtpStep.phoneInput` to `OtpStep.codeInput` and remembers the recipient for step 2, readable as `phoneNumber` or `email`. `OtpStep.phoneInput` is the first step on both channels. The backend answers the same for a known and an unknown recipient. A refused send leaves the step and the recipient as they were.

`codeLifetime` is how long the code last sent works, as a `Duration`, for a sentence such as "The code works for 5 minutes". It is `null` when the backend does not say (`expires_in`, from `magic-starter-laravel` 1.8.0), and after `resetToPhoneInput()` and `forgetRecipient()`. A backend with its own `VerifiesOtpCodes` still sends the package's five minutes.

<a name="resend-countdown"></a>
### Resend countdown

The backend refuses a second send to one recipient inside its `magic-starter.otp.resend_seconds` with a 429. `resendCountdown` (a `ValueListenable<int>` of seconds, 0 when a send may go out) covers that wait:

- a sent code starts it from `magic_starter.otp.resend_seconds` (default `30`, keep it at least the backend's);
- a 429 starts it from its `Retry-After` when it names one, and no other refusal starts it;
- while it runs, `sendOtp` to the same recipient sends nothing and sets the "too many requests" message; another phone number or address goes out, since the backend limits each recipient on its own;
- `resetToPhoneInput()` and `forgetRecipient()` stop it;
- it reads the clock as well as its ticks, so time the app spent suspended counts.

Its ticks do not notify the controller's listeners, so a view of your own listens to it directly:

```dart
ValueListenableBuilder<int>(
  valueListenable: controller.resendCountdown,
  builder: (context, left, _) => MSButton(
    disabled: left > 0,
    onPressed: () => controller.sendOtp(email: controller.email),
    child: WText(trans('magic_starter.otp.resend_link')),
  ),
)
```

<a name="refusals"></a>
### Refusals

A host view reads why a call was refused from `lastFailure`, a `MagicStarterOtpFailure?`, instead of matching the server's sentence:

| Value | When | Read with it |
|:------|:-----|:-------------|
| `invalidCode` | A verify answered 401: the code is wrong or has expired. | `codeLifetime`, against the time since the send |
| `throttled` | A send or a verify answered 429, or `sendOtp` was held back by the countdown. | `lastRetryAfter` |
| `refused` | A verify answered 409: a right code, but this way in is refused for the account. | `lastRefusalCode` |
| `notCompleted` | A right code, but the sign-in could not be completed on this device: the answer held no session, or the session could not be stored. The code is spent, so ask for a new one. | |
| `unavailable` | Any other refusal: a 404, a 5xx, no connection, an answer that is not JSON. The code may be spent, so offer a new one when the same digits are refused next. | |

It is `null` after a success and after a 422, whose field errors say what is wrong. It is cleared when the next call starts and by `resetToPhoneInput()` and `forgetRecipient()`. A verify's 429 does not start the countdown: since `magic-starter-laravel` 1.3.0 the backend counts guesses per sent code, so asking for a new one lifts it (its limit of 30 guesses a minute per IP stays). On the web, `lastRetryAfter` needs `Retry-After` in the API's CORS `exposed_headers`.

<a name="verifying-an-otp"></a>
### Verifying an OTP

Step 2 verifies the 6-digit code via `POST /auth/otp/verify`:

```dart
await MagicStarterOtpController.instance.verifyOtp(
  code: form.get('code'),
  extra: {'referral_code': code}, // optional, see Extra sign-up fields
  name: 'Ayse', // optional, used only when the code creates an account
);
```

`phone:` or `email:` may be passed to name the recipient; without one, the remembered recipient is sent.

A session answer is logged in and navigates home. A `two_factor` answer opens the two-factor challenge, as after a password sign-in, so keep `two_factor` on when the backend has it. A refusal (401 wrong or expired code, 404 nobody holds the recipient and registration by code is off, 409 `email_unconfirmed`, 429 throttled) shows the server's message on the step it belongs to. The verify is a [public sign-in](#login-flow), so the 401 of a wrong code does not end a guest's session. Call `controller.resetToPhoneInput()` to restart the flow, or `controller.forgetRecipient()` to drop the recipient too, as the shipped screen does when it closes; either way the answer of a request still out is dropped, and a session it carries is revoked.

> [!NOTE]
> The `OtpStep` enum drives the view state. Check `controller.step` to determine which input (recipient or code) to display.

<a name="code-surfaces"></a>
## Code Surfaces

`MagicStarter.useCodeSurface` puts a widget of your app around every surface of the starter that takes or shows a one-time or a recovery code. With `SecureScreen` of `magic_device` it keeps them out of the app switcher:

```dart
// AppServiceProvider.boot()
MagicStarter.useCodeSurface((child) => SecureScreen(child: child));
```

It goes around the code page (`auth.otp_verify`), the two-factor challenge (`auth.two_factor_challenge`), the step-up dialog of `confirmIdentity`, the device approval page (`auth.device_approve`), the two-factor setup, and the recovery codes in the settings while they are on screen. The device-code page of a television (`auth.device_code`) stays bare, because its code is there to be read across the room. It leaves with the page or the dialog. The starter does not depend on `magic_device`; any widget will do.

> [!NOTE]
> The builder runs on every build: return the same kind of widget each time, and one that lays its child out as it would be without it. A view of your own, registered in place of one of these or published before 2.15.0, wraps itself: return `MagicStarter.codeSurface(child)` from its `build`.

<a name="guest-sessions"></a>
## Guest Sessions

`MagicStarterGuestAuthController` signs a visitor in as a guest with `POST /auth/guest`, sending a device id it keeps in `Vault` under `guest_device_id`, so the backend recognises a returning guest. Two entry points share the request:

- `doGuestLogin()` is the login screen's "Continue as guest": it opens the session, then goes home.
- `openGuestSession()` opens one in the background and leaves the viewer where they are, for a host that needs a session before anyone asks for one. It resolves `true` when a session exists afterwards and `false` when none could be opened (the reason is in the controller's error state); it never throws. A two-factor answer also resolves `false`, with no error: it opens the challenge page and no session yet.

```dart
final bool hasSession = await MagicStarterGuestAuthController.instance.openGuestSession();
```

A session already held is kept and no request goes out: a guest's, because a second `POST /auth/guest` revokes every token that guest holds, and an account's, signed in or only stored, because a guest never replaces an account. Concurrent callers share the request in flight and its result; once it settles, the next call tries again.

<a name="guest-claim"></a>
## Guest Claim

With `guest_auth` on, what a guest accumulated moves to the account they sign in to next. `MagicStarterGuestClaim` runs the flow, and `MagicStarterServiceProvider` wires it to magic's auth events:

1. **Guest sign-in** (`AuthLogin` for a user whose `is_guest` is `true`): the guest's bearer token and user id are written to `Vault` under `MagicStarterGuestClaim.tokenKey` (`guest_claim_token`) and `MagicStarterGuestClaim.userKey` (`guest_claim_user`). The write is local and awaited.
2. **Sign-in or restore of a real account** (`AuthLogin` for a non-guest, or `AuthRestored`): `claimIfPending()` runs unawaited, so it never holds up `Auth.login` or a cold-boot `Magic.init`. When the recorded id equals the signed-in id (the backend promoted the guest row in place), the record is dropped with no request. Otherwise it posts `POST /auth/guest/claim` with `{'guest_token': <guest token>}` and `Authorization: Bearer <signed-in token>`. A 2xx settles as `claimed`, a 404 (the backend has no claim route) or a 422 settles as `refused`, and either drops the record; anything else keeps it for the next sign-in or restore.
3. **Sign-out** (`AuthLogout`): `MagicStarterGuestClaim.forget()` deletes the record before `Auth.logout()` returns, so the next person to sign in on the device cannot claim the previous viewer's rows. It also ends the session a claim in flight belongs to: that claim's answer is dropped, it settles as `none`, it never touches a guest recorded after it, and the next sign-in starts its own claim. A record that cannot be deleted is overwritten, and the sign-in after a [sign-out that did not finish](#logout) claims nothing.

Every outcome but `GuestClaimOutcome.none` reaches `MagicStarter.useGuestClaimed()` (see [Guest Claim Callback](../architecture/manager.md#guest-claim-callback)).

An app that needs its own ordering after the claim (a refetch that must see the moved rows, say) calls it directly:

```dart
final GuestClaimOutcome outcome = await MagicStarterGuestClaim.instance.claimIfPending();
```

A claim already in flight hands every caller in the same session the same future, so this never posts the token twice.

The claim does not ride the `Http` facade. Its body is the guest's live bearer token, and the facade's driver is the one `magic_devtools` records request bodies from in debug and profile builds. It goes out on a bare `DioNetworkDriver` with the facade driver's address, timeout, headers and HTTP adapter (so a pinned certificate holds) and none of its interceptors.

<a name="logout"></a>
## Logout

There are two sign-out entry points. The controller's ends in `Auth.logout()`, and so does `MagicStarter.signOut()` when your `onLogout` callback calls `Auth.logout()`, which it must:

- `MagicStarterAuthController.instance.logout()`: runs the before-logout hooks, stops notification polling and the push identity (when the `notifications` feature is on), calls `Auth.logout()`, then navigates to `MagicStarterConfig.loginRoute()`.
- `MagicStarter.signOut()`: calls your `MagicStarter.useLogout()` callback when one is registered, after running the before-logout hooks, and the controller path above otherwise. The hooks run once either way. The profile dropdown's sign-out item and the handoff's Continue over an open session both go through it.

```dart
await MagicStarter.signOut();
```

A device's storage can refuse to delete the token. Both paths still end on the login route then: the error is logged by its type, a message (`auth.logout_unfinished`) says that the sign-out on this device did not finish, and `MagicStarterServiceProvider` finishes the sign-out at the next start. An accepted account deletion is finished the same way. The reminder for it is kept in the cache when one is bound and in `Vault` otherwise, and signing in drops it. When the reminder could not be saved either, the message is `auth.logout_unfinished_no_retry`, which asks the person to sign in and out again. List `CacheServiceProvider` before `MagicStarterServiceProvider`, or the reminder is not read at boot.

At that start `AuthLogout` fires for a session the person already left: from the starter that finishes the sign-out, or from the guard when the server refuses the revoked token first. An app that opens a "your session ended" page from a listener asks `MagicStarter.hasUnfinishedSignOut()` to skip it then:

```dart
class ShowSessionEnded extends MagicListener<AuthLogout> {
  @override
  Future<void> handle(AuthLogout event) async {
    if (_isOwnSignOut) return; // The app's own mark, see below.
    if (await MagicStarter.hasUnfinishedSignOut()) return;

    if (MagicRoute.isBuilt) {
      MagicRoute.to('/session-ended');
    } else {
      MagicRouter.instance.setInitialLocation('/session-ended');
    }
  }
}
```

An ordinary sign-out fires `AuthLogout` too and answers `false` here, so the app marks its own: set the mark in a `MagicStarter.beforeLogout` hook and clear it in a `finally` in the `onLogout` callback. A wrapper around the app's own `MagicStarter.signOut()` calls is not enough, because the profile dropdown and other pages of the starter sign out by themselves. Such an app signs out through `MagicStarter.signOut()` only: `MagicStarterAuthController.instance.logout()` runs the hooks but not `onLogout`, so the mark would stay and hide the next session the server really ends. `MagicRoute.isBuilt` needs `magic` 1.13.0.

List `CacheServiceProvider` before `AuthServiceProvider` as well, or the reminder cannot be read while the session is restored. After a restart the answer is `true` only when the reminder could be saved, so not after `auth.logout_unfinished_no_retry`.

An error that left the session open signed nobody out, so both paths hand it to their caller. For an `onLogout` the same goes for any error other than the `MagicVaultException` of `Auth.logout()`.

`MagicStarter.isGuest()` answers whether the signed-in user is a guest session (`is_guest` on `Auth.user()`, whichever model `useUserModel()` registered); it is `false` with nobody signed in.

<a name="before-logout-hooks"></a>
### Before-Logout Hooks

Some work needs the session token and has to happen before it is dropped: releasing this device's push registration on your backend, revoking a server-side session, signing out of a social SDK. Register it once, from a service provider `boot()`:

```dart
MagicStarter.beforeLogout(() => SocialAuth.signOut());
```

The contract:

- Hooks run in registration order, **before** a custom `useLogout()` callback and **before** `Auth.logout()`, on both paths above.
- Each hook is isolated: a throw is logged with `Log.error` and the next hook runs.
- Each hook is bounded to five seconds (`MagicStarterManager.beforeLogoutTimeout`); a dead network cannot trap somebody who asked to leave.
- Registering the same hook twice keeps one copy.
- A sign-out button of your own awaits `MagicStarter.signOut()`, which runs the hooks once and then your `onLogout` or the default sign-out. Only a host that deliberately bypasses that configured flow calls `await MagicStarter.manager.runBeforeLogoutHooks()` before its own `Auth.logout()`.

When the `magic_notifications` package is bound and its push-state reporting is configured (`notifications.push_state.report_path`), `MagicStarterServiceProvider` registers `Notify.pushState.release` as a default hook, so the backend stops treating this device as reachable for the person who just left it. Nothing to wire.

It also registers a hook that revokes the token on the server, `POST /auth/logout` with the still-valid bearer, so a sign-out ends the session on the backend rather than only forgetting the token on the device. It runs after the push release, sends nothing when no token is held, and logs a refused or failed request without holding up the sign-out. A hook you register after `MagicStarterServiceProvider` boots runs after the revoke, on a dead token.

> [!WARNING]
> Hooks do not run for a sign-out the app performs on its own. Magic's `AuthInterceptor` calls `Auth.logout()` when a token refresh fails, and by then the token is already dead: an authenticated hook could only answer `401`. Server-side state that must not outlive a session (a push-device row, for one) needs its own expiry on the backend.

<a name="onboarding-steps"></a>
## Onboarding Steps

`MagicStarterOnboarding` is a one-time gate for first-run steps (a locale confirmation, a feature tour, a welcome banner): each step is shown once per device and never again. Each step persists under its own `Vault` key (`onboarding_<step>_done`), and every loaded step is mirrored in memory so a synchronous `build` can read it.

Load the steps your app cares about once, after `Magic.init()`, then read and flip them from the screens that own them:

```dart
await MagicStarterOnboarding.load(['locale', 'tour']);

if (!MagicStarterOnboarding.isCompleted('tour')) {
  // Show the tour, then:
  await MagicStarterOnboarding.markCompleted('tour');
}
```

| Member | Purpose |
|--------|---------|
| `load(steps)` | Reads every step's flag from `Vault`. A missing key, or a `Vault` read that fails (logged as a warning), reads as not completed. |
| `isCompleted(step)` | Whether the step was resolved on this device. Synchronous. |
| `markCompleted(step)` | Flips the flag in memory at once and persists it. |
| `vaultKeyFor(step)` | The `Vault` key a step persists under. |

The flags are per device, not per account: they survive sign-out and a sign-in as someone else.

<a name="identity-modes"></a>
## Identity Modes

The starter supports three identity modes configured via `magic_starter.auth.email` and `magic_starter.auth.phone`:

| `auth.email` | `auth.phone` | Mode | Behaviour |
|:-------------|:-------------|:-----|:----------|
| `true` | `false` | Email-only (default) | Only `email` field is sent in the payload |
| `false` | `true` | Phone-only | Only `phone` field is sent in the payload |
| `true` | `true` | Both | Every non-empty field is sent |

The private `_applyIdentityToPayload()` helper centralises this logic across login and registration. In "both" mode, every non-empty identity field is included, so the backend receives whatever the form collected and decides which one identifies the account.

```dart
// Config for phone-only mode
Config.set('magic_starter.auth.email', false);
Config.set('magic_starter.auth.phone', true);
```

> [!IMPORTANT]
> `doLogin()` sets the `auth.login_failed` error and returns before any request when both `email` and `phone` are empty, and sets a `validation.required` error when `password` is empty. Registration has no such early return: with no identity in email-only mode it sends `email: ''` and leaves the refusal to the backend.

<a name="feature-gates"></a>
## Feature Gates

Authentication features are controlled by these configuration toggles. All default to `false`.

| Config Key | Gate Method | Affects |
|-----------|------------|---------|
| `magic_starter.features.registration` | `hasRegistrationFeatures()` | Register view and route |
| `magic_starter.features.social_login` | `hasSocialLoginFeatures()` | Social login buttons on login/register, the Connected accounts page and its settings row (all need a bridge from `MagicStarter.useSocialAuth`), and the "Confirm with a provider" option of the identity-confirmation dialog |
| `magic_starter.features.two_factor` | `hasTwoFactorFeatures()` | 2FA enable/disable in profile |
| `magic_starter.features.two_factor_challenge` | `hasTwoFactorChallengeFeatures()` | The challenge page and route; follows `two_factor` while unset |
| `magic_starter.features.guest_auth` | `hasGuestAuthFeatures()` | Guest login flow |
| `magic_starter.features.phone_otp` | `hasPhoneOtpFeatures()` | One-time code sign-in by phone |
| `magic_starter.features.email_otp` | `hasEmailOtpFeatures()` | One-time code sign-in by email |
| `magic_starter.features.newsletter` | `hasNewsletterFeatures()` | Newsletter checkbox on registration |
| `magic_starter.features.analytics` | `hasAnalyticsFeatures()` | The account's analytics opt-out applied on boot, sign-in and sign-out |
| `magic_starter.features.email_verification` | `hasEmailVerificationFeatures()` | Email verification flow |
| `magic_starter.features.handoff` | `hasHandoffFeatures()` | Sign-in handoff route and view |
| `magic_starter.features.device_code` | `hasDeviceCodeFeatures()` | Device-code sign-in: the TV screen and the signed-in approval screen |
| `magic_starter.features.device_code_signed_in` | `hasDeviceCodeSignedInFeatures()` | The TV screen's "Signed in as" state with **Continue**, before the session concludes |
| `magic_starter.auth.email` | `emailIdentity()` | Email field in login/register (default `true`) |
| `magic_starter.auth.phone` | `phoneIdentity()` | Phone field in login/register (default `false`) |

> [!TIP]
> A feature that is disabled registers no route, so navigating to its path hits the router's not-found handling: magic logs `Route not found` and nothing opens. A few view keys are registered only while their feature is on (`auth.verify_email`, `auth.two_factor_challenge`, `auth.handoff`, `auth.otp_verify`, `auth.device_code`, `auth.device_approve` and the settings pages that mirror a toggle), and `MagicStarter.view.make` throws a `StateError` for one of them when the feature is off. `auth.login`, `auth.register`, `auth.forgot_password` and `auth.reset_password` are always registered; only their routes follow the toggles. Check the config before navigating programmatically.

<a name="controllers"></a>
## Controllers

| Controller | Singleton | Key Methods |
|-----------|----------|-------------|
| `MagicStarterAuthController` | `.instance` | `doLogin()` (`lastLoginFailure`, `lastLoginRetryAfter`), `doRegister()`, `doForgotPassword()` (`resetLinkEmail`, `resendCountdown`, `forgetResetLink()`), `checkResetToken()`, `doResetPassword()`, `doTwoFactorChallenge()`, `logout()` |
| `MagicStarterPendingSignUpController` | `.instance` | `keep()`, `restore()`, `checkSession()`, `resend()`, `changeEmail()`, `verifyLink()`, `email`, `linkOutcome`, `forgetStored()` |
| `MagicStarterSocialLinkController` | `.instance` | `keep()`, `restore()`, `checkSession()`, `resend()`, `confirmLink()`, `email`, `linkOutcome`, `forgetStored()` |
| `MagicStarterGuestAuthController` | `.instance` | `doGuestLogin()`, `openGuestSession()`, `isGuestUser`, `getStoredDeviceId()` |
| `MagicStarterOtpController` | `.instance` | `sendOtp()`, `verifyOtp()`, `resetToPhoneInput()`, `forgetRecipient()`, `step`, `phoneNumber`, `email`, `codeLifetime`, `resendCountdown`, `lastFailure`, `lastRetryAfter`, `lastRefusalCode` |
| `MagicStarterHandoffController` | `.instance` | `handOff()`, `confirm()`, `cancel()`, `forget()`, `isConfirming`, `confirmingAs` |
| `MagicStarterDeviceCodeController` | `.instance` | `start()`, `cancel()`, `useEmail()`, `status`, `userCode`, `verificationUri`, `verificationUriComplete`, `secondsRemaining` |
| `MagicStarterDeviceApproveController` | `.instance` | `open()`, `openTyped()`, `lookup()`, `approve()`, `deny()`, `forget()`, `status`, `facts`, `mustType`, `canApprove` |

All controllers use the `NavigatesRoutes` mixin for safe navigation. Never call `context.go()` directly in a controller: the navigator context may not be mounted. The mixin checks `MagicRouter.instance.navigatorKey.currentContext` and no-ops when unavailable.

After successful login or registration, `Auth.login()` stores the token and user model. Call `Auth.restore()` when you need to refresh the user model from the backend (e.g., after profile updates).

<a name="views"></a>
## Views

All views extend `MagicStatefulView<ControllerType>` and are registered in the view registry with string keys:

| Registry Key | View | Layout |
|-------------|------|--------|
| `auth.login` | `MagicStarterLoginView` | `layout.guest` |
| `auth.register` | `MagicStarterRegisterView` | `layout.guest` |
| `auth.pending_sign_up` | `MagicStarterPendingSignUpView` | `layout.guest` |
| `auth.verify_sign_up` | `MagicStarterVerifySignUpView` | `layout.guest` |
| `auth.social_link` | `MagicStarterSocialLinkView` | `layout.guest` |
| `auth.confirm_social_link` | `MagicStarterConfirmSocialLinkView` | `layout.guest` |
| `auth.forgot_password` | `MagicStarterForgotPasswordView` | `layout.guest` |
| `auth.reset_password` | `MagicStarterResetPasswordView` | `layout.guest` |
| `auth.verify_email` | `MagicStarterVerifyEmailView` | `layout.guest` |
| `auth.verify_email_notice` | `MagicStarterVerifyEmailNoticeView` | `layout.guest` |
| `auth.two_factor_challenge` | `MagicStarterTwoFactorChallengeView` | `layout.guest` |
| `auth.otp_verify` | `MagicStarterOtpVerifyView` | `layout.guest` |
| `auth.handoff` | `MagicStarterHandoffView` | `layout.guest` |
| `auth.device_code` | `MagicStarterDeviceCodeView` | `layout.guest` |
| `auth.device_approve` | `MagicStarterDeviceApproveView` | `layout.guest` |

Views are instantiated through the registry (`MagicStarter.view.make('auth.login')`) and wrapped in the appropriate layout (`MagicStarter.view.makeLayout('layout.guest', child: view)`). The host app can override any view by registering a custom builder under the same key.

Views carry no business logic: async operations, state management and navigation decisions live in the controllers.

### Names for a screen reader

The icon-only controls on the auth screens read their names from the catalogue: `common.toggle_theme` for the theme toggle at the top of the auth card, and `auth.show_password` or `auth.hide_password` for the eye on a password field (the register, reset password and password settings screens and the password confirmation dialog carry it too). The eye names the action its next tap performs, so the label flips with the field. The install stub ships the three keys; an app installed before `auth.show_password` and `auth.hide_password` gets the English names (`Show password`, `Hide password`, `Toggle theme`) rather than the raw keys until it adds them to its own language files.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Passing `password:` to `doEnableTwoFactor`, `doDisableTwoFactor`, `getRecoveryCodes` or `doRegenerateRecoveryCodes` | They take `proof:` (`{password}`, `{code}`, `{confirmation_token}` or `{}` for a guest); the screens get one from [Confirming Identity](./identity-confirmation.md). |
| Concluding a sign-in by hand with `Auth.login()` | Every token (password, social, two-factor challenge, OTP, guest) goes through `CompletesSignIn.completeSignIn`, which also handles the two-factor answer and `deletion_cancelled`. |
| Enabling `social_login` and expecting buttons | The buttons and the Connected accounts page render only after `MagicStarter.useSocialAuth(bridge)`; the flag alone renders nothing. |
| Checking only `response['two_factor']` for a challenge | `completeSignIn` reads both `response['two_factor']` and `response['data']['two_factor']`; a controller of your own has to do the same. |
| Calling `context.go()` from a controller | Use `navigateTo(path)` from the `NavigatesRoutes` mixin; the navigator may not be mounted. |
| Expecting an authenticated before-logout hook to run after a failed token refresh | Hooks run on the two sign-out paths of the starter only. When `AuthInterceptor` signs out after a refresh failure the token is already dead; give server-side state its own expiry. |

<a name="related-documentation"></a>
## Related Documentation

- [Identity Confirmation](./identity-confirmation.md): the step-up proof the two-factor and session calls take.
- [Connected Accounts](./connected-accounts.md): linking and unlinking providers.
- [Profile](./profile.md): two-factor management, sessions and account deletion.
- [Teams](./teams.md): team switching after sign-in.
- [Configuration](../getting-started/configuration.md): the feature flags and identity keys.
- [Manager](../architecture/manager.md): `useLogin`, `useLogout` and `beforeLogout` callbacks.
- [Middleware](./middleware.md): the `auth` and `guest` route guards.
