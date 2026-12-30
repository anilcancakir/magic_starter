# The backend contract

The controllers call `magic-starter-laravel`'s routes through magic's `Http` facade. The paths below are relative to `network.drivers.api.base_url`, which carries the backend's `route_prefix` (`api/v1` by default). The route table is `src/routes/api.php` (plus `support.php`) in that repository; a route the backend has not switched on in `config/magic-starter.php` (`features`) answers 404. Change one side, change the other.

## Endpoints by caller

| Caller | Requests |
|:-------|:---------|
| `MagicStarterAuthController` | `POST /auth/login`, `POST /auth/register` (with `invitation` when the register screen was opened from an invitation link; a top-level `joined_team` in the answer means the server already joined the team), `POST /auth/forgot-password`, `POST /auth/reset-password/check` with `{token, email}` (204 a usable link, 422 not; consumes nothing), `POST /auth/reset-password`, `POST /auth/two-factor-challenge`, `GET /email/verify/{id}/{hash}` (the mailed signed query replayed) |
| `MagicStarterPendingSignUpController` | With `pending-sign-up` on, `POST /auth/register` answers `202` `{handle, email, expires_at}`; then `POST /auth/pending-sign-up/session` and `/resend`, `PUT /auth/pending-sign-up` (each with `handle` in the body), `GET /auth/pending-sign-up/verify/{id}/{hash}` (the mailed signed query replayed). `409 pending_sign_up_unverified`, `422 pending_sign_up_invalid`, `422 pending_sign_up_link_invalid` |
| `MagicStarterSocialLinkController` | With `social-link-confirmation` on, a social sign-in answers `409 social_link_confirmation_required` with `data {handle, email, expires_at, retry_after}`; then `POST /auth/social-link/session` and `/resend` (each with `handle` in the body), `POST /auth/social-link/confirm/{id}/{hash}?expires&signature` (the mailed signed query, on a press). `409 social_link_unconfirmed`, `422 social_link_handle_invalid`, `429 social_link_resend_too_soon` with `data.retry_after`, `422 social_link_invalid`, `409 social_account_taken`, `403 account_suspended` |
| `MagicStarterOtpController` | `POST /auth/otp/send`, `POST /auth/otp/verify` |
| `MagicStarterStepUpDialog` | `POST /auth/otp/send` with the user's own `email` or `phone`, `POST /user/confirm-identity` with `code` (answers `data.confirmation_token`), both only when the user resource names an `identity_code_channel` |
| `MagicStarterGuestAuthController` | `POST /auth/guest` |
| `MagicStarterGuestClaim` | `POST /auth/guest/claim` with `guest_token`, on a bare driver with the facade's address, headers and HTTP adapter but none of its interceptors |
| `MagicStarterHandoffController` | `POST /auth/handoff/exchange` |
| `MagicStarterDeviceCodeController` | `POST /auth/device/code`, then `POST /auth/device/token` every `interval` seconds (HTTP 400 `error`: `authorization_pending`, `slow_down`, `access_denied`, `expired_token`; a session answers `data.token`, `data.user`) |
| `MagicStarterDeviceApproveController` | `GET /auth/device/{user_code}`, `POST /auth/device/{user_code}/approve` with `entry` (`typed` or `link`) and any step-up proof, `POST /auth/device/{user_code}/deny`; a 404 `invalid_code` is the one answer for a wrong, expired or decided code, a 422 `code_must_be_typed` refuses a link code from another network, a 423 `step_up_required` asks for proof |
| `MagicStarterServiceProvider` | `POST /auth/logout` before sign-out while a token is held |
| `MagicStarterProfileController` | `PUT /user/profile`, `PUT /user/password`, `POST /user/password/set`, `POST /user` with `_method: DELETE` (account deletion), `POST` and `DELETE /user/profile-photo`, `DELETE /user/social-accounts/{provider}`, `POST /two-factor-authentication` (enable; disable with `_method: DELETE`), `POST /two-factor-authentication/confirm`, `POST /two-factor-recovery-codes/show`, `POST /two-factor-recovery-codes`, `GET /sessions`, `POST /sessions/{token}` and `POST /sessions/other` with `_method: DELETE`, `POST /email/verification-notification` |
| `MagicStarterTeamController` | `POST /teams`, `PUT /teams/{team}`, `GET /teams/{team}/members`, `DELETE /teams/{team}/members/{user}`, `GET` and `POST /teams/{team}/invitations`, `DELETE /teams/{team}/invitations/{invitation}`, `GET /invitations/{token}` (the public preview, no session), `POST /invitations/{token}/accept` (with `confirm_email_mismatch: true` once the user agrees to join under another address; answers `409 email_mismatch` with `masked_email`, `403 wrong_email`, `410`, `404`), `PUT /user/current-team` |
| `MagicStarterNewsletterController` | `GET` and `PUT /user/newsletter` |
| `MagicStarterAnalyticsPreferenceController`, `MagicStarterServiceProvider` | `GET` and `PUT /user/analytics` with `{"opted_out": bool}`; the provider reads it after every sign-in and confirmed restore |
| `MagicStarterTimezoneSelect` | `GET /timezones?search=&per_page=&page=` |
| `MagicStarterSupportController` | `GET` and `POST /support/conversations`, `GET /support/conversations/{id}`, `POST /support/conversations/{id}/messages`, `POST /support/conversations/{id}/seen`, `POST /support/conversations/{id}/rating`, `GET /support/articles`, `GET /support/article-sections`, `GET /support/articles/{slug}`, `POST /support/conversations/{id}/attachments/{attachment}/link` |
| `MagicStarterFeedbackController` | `GET` and `POST /support/feedback` |
| `MagicStarterReleasesController` | `GET /releases` |
| `MagicStarterRemoteConfig` | `GET /settings` (`switches`: `[{key, message}]`, the ones off for this client; `features.announcements`), then `GET /announcements?platform=` while that feature is on (`data`: `[{id, severity, title, body, dismissible, ends_at}]`, chosen per person). Both since `magic-starter-laravel` 1.5.0 |
| `MagicStarterBillingController` | `GET /billing/campaign` itself; plans, checkout, swap, portal and store purchases through `magic_payments` |

The notification list, preferences and push-state requests are `magic_notifications`' own. Every gated write spreads the step-up proof into its body.

## Values both sides must agree on

| Flutter key | Backend | Failure when they differ |
|:------------|:--------|:-------------------------|
| `magic_starter.notifications.external_id_prefix` (default `user_`) | `MAGIC_STARTER_EXTERNAL_ID_PREFIX` (`onesignal.external_id_prefix`, default `user_`) | OneSignal accepts the id and delivers to nobody |
| `magic_starter.billing.billable` (`'user'` or `'team'`) | `billable` in `config/magic-starter.php` | The app and the backend disagree on what a store purchase is billed to; a Flutter value other than the two throws `StateError` |
| `magic_starter.billing.web_origin` (absolute, no trailing slash) | Stripe return URLs | Unset or empty, the web checkout button is hidden; a relative value makes Stripe refuse it and the error is only logged |
| A feature toggle | The matching backend feature in `features` (names below) | The screens call routes that answer 404 |
| `requires_email_verification` on the signed-in user, read by the `verified` middleware | The same boolean in every user payload: `true` for an account with an address it has not proven, `false` for a guest and without an address | Missing, nobody is held |

The backend names most features with hyphens and a few differently: `two_factor` is `two-factor-authentication`, `newsletter` is `newsletter-subscription`, `handoff` is `sign-in-handoff`, `device_code` is `device-code`, `analytics` is `analytics-preference`. `two_factor_challenge` is client-only, and `pending-sign-up` has no client toggle: the `202` decides. The rest keep their name with `-` for `_`: `teams`, `profile_photos` (`profile-photos`), `sessions`, `social_login`, `extended_profile`, `notifications`, `email_verification`, `guest_auth`, `phone_otp`, `email_otp` (whether a code may create an account is the backend's `otp.registration` config, `MAGIC_STARTER_OTP_REGISTRATION`, reported by `GET settings` as `features.otp_registration`; it is no feature entry and has no client toggle), `timezones`, `billing`, `support`, `support_csat`, `support_feedback`, `support_attachments`, `support_client_context` and `releases`. `registration` has no backend feature (`POST auth/register` is always routed), and `store_review` and `support_chat` are client-only toggles with no backend counterpart. `app_update` and `required_update` have none of their own either, but the store banner and the required-update gate read `GET releases`, so they need the backend `releases` feature (`Features::releases()`) switched on too, or the banner stays silent. `client_context_headers` has none, and `remote_config` reads what `remote-switches` and `announcements` serve; check `src/Features.php` in `magic-starter-laravel` when a name is in doubt.

The shape of a device code is config on both sides and has to agree: `magic_starter.device_code` (`alphabet`, `length`, `group`) here, `magic-starter.device_code.user_code` there. Left out, both are eight consonants shown `XXXX-XXXX`. Read it through `MagicStarterConfig.deviceCodeAlphabet()`, `deviceCodeLength()` and `deviceCodeGroup()`.

## Refusal codes

The backend refuses with a machine `code`; the starter maps each to a `social.<code>` sentence and never reads the message to decide. Step-up: `step_up_required` (the dialog narrows to the accepted proofs). Passwords and links: `password_already_set`, `password_not_set`, `last_login_method`. Account deletion: `owns_shared_teams`, `team_has_active_subscription`, `subscription_active`. Social sign-in refusals arrive as `MagicStarterSocialException(code:, message:, cancelled:, data:)` from the bridge; `cancelled` shows nothing, and `data` is the refusal's `data`.

A route whose remote switch is off answers `503` with `code: feature_switched_off`, `switch` and `message`. With `remote_config` on, any such answer to an `Http` request marks the switch off in `MagicStarterRemoteConfig` until the next read; the caller still gets the response.

A suspended account gets `403` with `code: account_suspended`, `reason`, `message`, `until` (ISO 8601 in UTC, or `null`) and `appeal_url` (or `null`). `GET auth/user` and the `user` of a sign-in carry the same keys without `code` under `suspension`, and no key when the account is not suspended. `GET auth/user` has to stay open to a suspended account: magic's guard signs out on a `403` from it. Enforced by `features.suspensions`.

A plan-gated refusal is a `403` carrying `upgrade.required_plan`; `PlanUpgradeRequirement.fromResponse(response)` answers it and `null` for every other response, so a `403` without the marker is never offered an upgrade.
