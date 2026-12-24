# Device-Code Sign-In

How a device that cannot type in (an Apple TV) signs in by showing a code that a signed-in phone approves, and what the starter ships for both ends.

- [Introduction](#introduction)
- [Enabling It](#enabling-it)
- [The TV Screen](#the-tv-screen)
- [The Approval Screen](#the-approval-screen)
- [The Shape of the Code](#code-shape)
- [Proximity and Typed Codes](#proximity)
- [Step-Up on Approve](#step-up)
- [Theming the Screens](#theming-the-screens)
- [Routes and View Keys](#routes-and-view-keys)
- [Overriding a Screen](#overriding-a-screen)
- [The Backend](#the-backend)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

Registered with `magic_starter.features.device_code` (default `false`). The device that cannot type asks `magic-starter-laravel` for a code, shows it with a QR code and a web address, and polls until someone approves it from an app where they are already signed in. No password is typed on the TV, and the flow only mints a session: it never carries a video or any other content.

Two controllers and two views make up the feature. `MagicStarterDeviceCodeController` and `MagicStarterDeviceCodeView` run on the device that wants the session. `MagicStarterDeviceApproveController` and `MagicStarterDeviceApproveView` run on the signed-in phone or desktop.

<a name="enabling-it"></a>
## Enabling It

```dart
'features': {
  'device_code': true,
},
```

Set it in `lib/config/magic_starter.dart`. Read it through `MagicStarterConfig.hasDeviceCodeFeatures()`, never an inline `Config.get`. The toggle is read when the manager is first resolved, so a `Config.set` after boot registers no view key. `MagicStarterConfig.deviceCodeRoute()` builds the TV screen's path from `routes.auth_prefix` (`/auth/device` by default), for a "Sign in with your phone" button on the login screen. `MagicStarterConfig.deviceApproveRoute()` builds the approval screen's path the same way (`/auth/device/approve` by default), for a deep link or a "Approve a TV" entry in the signed-in app.

An app installed before this release has its own `assets/lang/en.json` without the new copy, and with the toggle on both screens would show raw key names. Before you turn `device_code` on, merge the `magic_starter.device_code.*` and `magic_starter.device_approve.*` keys and the two titles `magic_starter.titles.device_code` and `magic_starter.titles.device_approve` by hand from `assets/stubs/install/en.stub`: `starter:publish --tag=lang` skips an `en.json` that already exists unless you pass `--force`, which overwrites your own strings. Do the same in every other language file the app ships. The signed-in state reads two more keys, `magic_starter.device_code.signed_in_as` and `magic_starter.device_code.continue_button`.

The screen draws the QR code with `pretty_qr_code`, a direct dependency of the starter; a host adds nothing.

<a name="the-tv-screen"></a>
## The TV Screen

`MagicStarterDeviceCodeView` opens with `MagicStarterDeviceCodeController.start()`, once:

1. `POST auth/device/code` sends `device_name` (`tvOS`, `web`, or the platform name) and receives `device_code`, `user_code`, `verification_uri`, `verification_uri_complete`, `expires_in` and `interval`. The `device_code` stays in the controller and is never drawn.
2. The page shows the code (`XXXX-XXXX` as shipped) in large type, the verification address, a QR code of `verification_uri_complete` on a white ground (a QR inverted by a dark theme cannot be read by a camera) and a countdown. The QR sits beside the code when the card is at least 400 wide and above it otherwise, measured on the card rather than read off a breakpoint. On a window under 800 high (a television is 720) the QR, the code and the gaps are drawn smaller so every element and both actions fit; the guest layout's scroll covers a host whose header leaves even less. Only the countdown repaints each second: the controller's ticks go through `remaining`, not through the controller's listeners.
3. `POST auth/device/token` asks whether the code was approved, first `interval` seconds after the issue and then never sooner than `interval` seconds after the previous answer (the backend answers `slow_down` to a poll that arrives earlier). The backend's refusals are HTTP 400 answers with an `error` field:

| Answer | What the controller does |
|:-------|:-------------------------|
| `authorization_pending` | Keeps waiting. |
| `slow_down` | Adds five seconds to the interval, for good. |
| `access_denied` | Stops. The screen says the sign-in was declined. |
| `expired_token` | Stops. The screen says the code has expired. |
| A session (`data.token`, `data.user`) | Concludes through `completeSignIn`, like every other sign-in. A success whose body does not read as a session ends in the failure message with **Get a new code**. With the signed-in state on (see [Theming the Screens](#theming-the-screens)), the session is held instead and concluded by **Continue**. |

A failed poll (a dropped connection, a 5xx) is not an answer: the loop keeps its rhythm and the countdown bounds it. Reaching zero on the countdown expires the code without another request.

A declined, expired or never-issued code turns the page into that message with **Get a new code**, which calls `start()` again. Nothing is issued again unless the viewer presses it. **Sign in with email** stays in reach in every state, and so does **Continue as guest** when `guest_auth` is on. Leaving the page calls `cancel()`, which stops the countdown and the poll, and an answer that arrives after that is dropped.

The `device_code`, the `user_code` and the token never reach a log line.

<a name="the-approval-screen"></a>
## The Approval Screen

`MagicStarterDeviceApproveView` opens at `MagicStarterConfig.deviceApproveRoute()` with an optional `?code=` and calls `MagicStarterDeviceApproveController.open(code:)`:

- **With no code** it shows a field for the code on the TV. Enter in the field looks the code up, as the button does; it never approves.
- **With a code** it looks it up (`GET auth/device/{code}`) and shows two groups. Under one "Reported by the device, not checked" marker: the client that asked (parsed from the code request's user agent, named as the sessions screen names a device) and the name the device gave itself; both come from the device and either can be made up. Then the server's own facts: the country the code was requested from, the country the approval comes from, and how many minutes ago the code was issued.

Opening the page only ever looks the code up: it never approves. Approve and Deny share one intent and one size, under the sentence "Approve only if this code is on your TV". Approve sends `POST auth/device/{code}/approve`, Deny sends `POST auth/device/{code}/deny`, and either one ends the screen with a message and a Close button that goes home.

Approve acts only on the code whose facts are on screen. A typed code other than that one hides the facts and turns Approve into **Continue**, which looks the new code up and shows its facts first. A request that gets no answer (offline, a timeout) leaves the screen where it was with the failure sentence, so the person can press the same button again. A `429` from the backend's throttle does the same with its own sentence, "Too many attempts. Wait a minute and try again." (`magic_starter.device_approve.throttled`), for the lookup, Approve and Deny alike. Every visit to another location of the route (a new `code`, or none after a finished approval) drops what the last one left and opens again, and a code it carries is only looked up, as above; an answer that arrives after the screen was left or a newer lookup began is dropped.

The code is normalised before it goes anywhere: put in the case of the alphabet, then every character outside it dropped, so `bcdf-ghjk` and `BCDFGHJK` are the same code. A code of another length than the shape's costs no request. The backend answers `404 invalid_code` identically for a wrong, expired or already decided code, and the screen sends the person back to the field with one sentence.

<a name="code-shape"></a>
### The Shape of the Code

The backend draws the code, and `magic-starter-laravel` 1.9.0 can give it another shape than `XXXX-XXXX`. The approval screen reads a code by the same shape, from the `magic_starter.device_code` block:

| Key | Default | Meaning |
|:----|:--------|:--------|
| `alphabet` | `BCDFGHJKLMNPQRSTVWXZ` | The characters of a code, in the case the backend keeps them in. A person types either case. |
| `length` | `8` | How many characters it has, dashes excluded. |
| `group` | `4` | How many stand between two dashes; `0` shows the code without one. |

`length` and `group` are integers. A value of any other type is ignored and the default holds, a `'6'` in quotes too, although the backend takes that one.

Set all three to the values of the backend's `device_code.user_code`. An app built with another `alphabet` or `length` may refuse a code until it is updated; `group` alone only moves the dashes. The field's placeholder is copy: change `magic_starter.device_approve.code_placeholder` in every language file with it. The TV screen shows whatever code and addresses the backend answers and needs nothing. The approval screen reads a code from `?code=` only, so an app whose QR address carries it elsewhere, behind a `#` for example, handles that link itself and opens the screen with the code.

<a name="proximity"></a>
## Proximity and Typed Codes

The QR code and its link can be forwarded by anyone, so a code that arrives through a link is not enough to approve from somewhere else. Every code that arrives in the route's `code` is a link code, whatever the URL's `entry` says: a forwarded URL can drop `entry=link` or claim `entry=typed`, so the screen does not read it. Only a code the person typed counts as typed: into the field during this visit, or on a screen of the host that handed it over with `openTyped` (below).

1. The lookup answers `same_network`: whether the approval comes from the network that requested the code.
2. Whenever the facts on screen say another network, typed code or route code, a strong warning names both countries.
3. A route code on the same network is approved with `entry: link`, without retyping.
4. A route code from another network is cleared from the field, and a second warning asks the person to type the code from the TV. The approval then goes up as `entry: typed`. A route code whose lookup failed stays a link code when it is looked up again.
5. Should a link approval from another network still reach the backend, it is refused with `422 code_must_be_typed` and the controller applies the same rule.

A host with a code field of its own, one that takes more than sign-in codes for example, hands a typed code over with `openTyped`:

```dart
final approve = MagicStarterDeviceApproveController.instance;

if (await approve.openTyped(typed)) {
  MagicRoute.to(MagicStarterConfig.deviceApproveRoute());
} else if (approve.error case final String error) {
  showError(error);
}
```

It looks the code up and approves nothing: the approval screen opens on the facts and the person presses Approve there. Only the next opening without a `?code=` shows them, within a minute and to the account that typed the code. `error` is null when a newer call or a change of account overtook this one. The rules above hold whoever draws the field, as long as the host passes only what the person typed. A code out of a link, a QR code or a notification goes into the route as `?code=`, where it stays a link code. The person has to be signed in before the call, because the lookup and the screen both ask for a session.

Every sign-in minted this way also notifies the account on the backend side, so an approval that was not the owner's is seen.

<a name="step-up"></a>
## Step-Up on Approve

An account with two-factor confirmed has to prove who is approving. The backend answers `423 step_up_required`, `MagicStarterDeviceApproveController.approve()` returns `MagicStarterDeviceApproveOutcome.needsProof`, and the view opens the identity dialog (`confirmIdentity`, see [Confirming Identity](./identity-confirmation.md)). The proof is spread into the approve body and sent again:

```dart
final outcome = await controller.approve();
if (outcome == MagicStarterDeviceApproveOutcome.needsProof) {
  await confirmIdentity(
    context,
    title: trans('magic_starter.device_approve.step_up_title'),
    description: trans('magic_starter.device_approve.step_up_description'),
    attempt: (proof) async {
      final next = await controller.approve(proof: proof);
      return next == MagicStarterDeviceApproveOutcome.needsProof
          ? controller.proofError ??
              trans('magic_starter.device_approve.proof_refused')
          : null;
    },
  );
}
```

A wrong proof is a `422` with field errors: the dialog stays open and shows the server's sentence (`proofError`), or `magic_starter.device_approve.proof_refused` when it sent none. Any other end closes the dialog and leaves the controller's error on the page.

<a name="theming-the-screens"></a>
## Theming the Screens

`MagicStarter.useDeviceTheme(MagicStarterDeviceTheme(...))` styles and arranges both screens. A theme that sets nothing draws them as described above. Every className field but one is nullable: null keeps the screen's own className, which tightens on a window under 800 high and falls back to the shipped pair when the Wind theme has no `text-fg` alias, and a string replaces it whole, so size per device with variants (`tv:text-[64px]`). The exception is `actionButtonClassName`, a plain `String` that defaults to `''` and is appended to each button's own className instead of replacing it.

```dart
MagicStarter.useDeviceTheme(
  const MagicStarterDeviceTheme(
    codeTitleClassName: 'text-2xl tv:text-[40px] font-bold text-fg text-center',
    codeClassName: 'text-4xl tv:text-[64px] font-mono font-bold tracking-widest text-fg',
    qrSide: MagicStarterDeviceQrSide.end,
    showWaitingLine: true,
    actionLayout: MagicStarterDeviceActionLayout.row,
    showNewCodeWhileWaiting: true,
    hideGuestButton: true,
    doneMarkIcon: Icons.check,
    approveButtonIntent: ButtonIntent.primary,
    denyButtonIntent: ButtonIntent.ghost,
    decisionLayout: MagicStarterDeviceDecisionLayout.row,
    decisionRowBreakpoint: 'md',
    noticeIcon: Icons.info_outline,
    qrCenterIcon: Icons.play_arrow,
    statusLayout: MagicStarterDeviceStatusLayout.row,
    showApproverIdentity: true,
    showApprovedDetail: true,
  ),
);
```

The TV screen:

| Field | What it sets |
|:------|:-------------|
| `codeTitleClassName` | The heading of this screen alone; null draws `MagicStarterAuthTheme.titleClassName`, which every guest screen shares. |
| `codeClassName`, `urlLabelClassName`, `urlClassName`, `countdownClassName` | The code, the "Or open" line, the address and the countdown. |
| `qrSizeClassName`, `qrFrameClassName` | The square size of the QR code, and its frame (padding, ground, border, rounding). Keep a light ground and a quiet zone: a camera reads neither an inverted code nor one without margin. |
| `qrSide` | `MagicStarterDeviceQrSide.start` (default) puts the QR code before the code, left of it beside and above it stacked; `end` puts it after. |
| `showWaitingLine`, `waitingClassName`, `waitingDotClassName` | "Waiting for approval..." (`magic_starter.device_code.waiting`) with a dot before it, above the countdown. It goes with the code once that is approved, declined or expired. Off by default. |
| `actionLayout` | `MagicStarterDeviceActionLayout.stacked` (default) or `row`, which gives each action an equal share of one row while `actionButtonFill` is on; with it off, each action keeps its own width and the ones that do not fit wrap onto the next line. |
| `showNewCodeWhileWaiting` | **Get a new code** among the actions while the code still waits, not only after it expired or was declined. |
| `hideGuestButton` | Leaves **Continue as guest** off this screen while `guest_auth` is on; the other guest screens keep it. |
| `signedInNameClassName`, `signedInEmailClassName` | The name and the email of the signed-in state below, and of the approver's identity block on the approval screen. |
| `qrCenterIcon`, `qrCenterClassName`, `qrCenterIconClassName` | A glyph over the centre of the QR code, as a brand mark, on a light box (`'p-2 rounded-lg bg-white dark:bg-white'`). Setting it raises the error correction from M to H so a phone still reads the covered modules; keep the mark under a fifth of the code's width. Null by default: the code alone at level M. |
| `qrCenterBuilder` | A widget for the same box, for a logo that is an image or a drawing: `(context) => Image.asset('assets/logo.png')`. It wins over `qrCenterIcon` and raises the error correction to H too. It takes at most 24/128 of the code's drawn width (24 logical pixels at 128, 33 at 176, 54 at 288), and less in a smaller box; a larger widget is scaled down to that. A widget that expands to fill needs its own size, or it fails to lay out. The box is white in dark mode too, while the builder's context says dark, so draw the mark dark. A screen reader skips the mark. Null by default. |
| `statusLayout` | `MagicStarterDeviceStatusLayout.stacked` (default) puts the countdown under the waiting line; `row` puts both on one row, the countdown dropping under the line where the column is too narrow for both. |
| `actionButtonIntent` | The intent of the email, new code and guest actions, `ButtonIntent.secondary` by default. Continue stays the primary action. The guest button appends `MagicStarterAuthTheme.guestButtonClassName` after the intent, so the colours that string names win; set them there. |
| `actionButtonFill` | `true` (default) gives each action, and Continue, the whole column or an equal share of the row. `false` draws each at its own width, sized by `actionButtonClassName`; a row wraps the ones that do not fit onto the next line, and a stacked column lines them up at its start. It also changes two base strings: a bare `w-full` token is dropped from the Continue (`primaryButtonClassName`) and guest (`guestButtonClassName`) base strings, while a prefixed one (`md:w-full`) or another width (`max-w-full`) stays. |
| `codeRowGapClassName` | The gap between the QR code and the text column; null draws `gap-6` (`gap-4` on a short window). |
| `codeBuilder` | Draws the code and the address in place of the code, the "Or open" line and the address, for a short address that ends in the code: `(context, parts) => FittedBox(fit: BoxFit.scaleDown, child: WText('${parts.verificationUri}/${parts.userCode}'))`. `parts` also says whether the QR code sits beside the column (`isBeside`) and whether the window is short (`isCompact`). The fit is the builder's (a bare text breaks the code across lines on a narrow screen), and so is what a screen reader says. The heading, the waiting line and the countdown stay the screen's. |
| `codeColumnClassName` | The width of the text column beside the QR code, as `'w-[420px]'`; null draws `flex-1`. Stacked, the column keeps the card's width. |
| `headingInCodeColumn` | Moves the heading and subtitle of a waiting code into the text column, above the code, so the QR code beside them runs the card's height; stacked, they go above the QR code. The other states keep them across the card. Off by default. |
| `signedInClassName` | The column of the signed-in state (alignment and gaps); null draws `'w-full flex flex-col items-center gap-4'`. |
| `showSignedInAvatar` | Draws the account's photo (`signedInPhotoUrl`, the answer's `profile_photo_url`) in an avatar (`MSAvatar`) beside its name and email, and its initial when it has none or the photo fails to load. Off by default. |
| `identityAvatarClassName`, `identityAvatarTextClassName` | The avatar box and its initial, shared with the approval screen's identity block; null draws `'w-16 h-16 rounded-full bg-primary'` and `'text-2xl font-semibold text-on-primary'`. |

The signed-in state is a behaviour of the flow, so it is a config feature and not a theme field: a later `useTheme()` replaces the theme and would turn it off. Set `magic_starter.features.device_code_signed_in` (default `false`; read it through `MagicStarterConfig.hasDeviceCodeSignedInFeatures()`):

```dart
'features': {
  'device_code': true,
  'device_code_signed_in': true,
},
```

The TV route sits behind the `guest` middleware, and the router re-runs it on every sign-in, so a session logged in on approval would send the screen home before it could say who signed in. With the feature on, the controller holds the approved answer in the `signedIn` status, reads the name, email and photo from its `data.user` (`signedInName`, `signedInEmail`, `signedInPhotoUrl`), and logs nothing in. The screen shows "Signed in as" with the account and a **Continue** button that takes focus, so a remote has something to press. **Continue** calls `continueSignIn()`, which concludes the answer through `completeSignIn` and lands where an approval without this state lands. Leaving the screen before that revokes the held token on the server (`POST auth/logout` presenting it, without waiting), and the TV has to ask for a new code. Pressing **Continue** is the confirmation, so leaving while it is still logging in (the guest redirect closes the screen as soon as the session exists) does not undo it: the account stays signed in with that token, a cancelled-deletion notice still shows, and the viewer stays where they are. The redirect only knows the home route, so a viewer it left there goes on to the intended URL when one is waiting. A sign-in that fails before the session exists revokes the token, whether the screen is still open or not. So does, with the feature on or off, an approval that answers a poll after the viewer left or asked for a new code. The revoke goes out on a bare driver with none of the app's interceptors, so an open session's bearer never replaces the held token on it, and the request never reaches the devtools recorder. A two-factor answer, which carries no account, is concluded at once as before.

The approval screen:

| Field | What it sets |
|:------|:-------------|
| `approveCodeClassName` | The code to compare with the one on the TV. |
| `factsClassName` | The box around the facts; a ground and padding draw it as a tile. |
| `factLabelClassName`, `factValueClassName`, `factDetailClassName` | The "reported by the device" marker, the device, and the lines under it (the name it gave, both countries, how long ago). |
| `approveButtonIntent` | The intent of Approve, `ButtonIntent.secondary` by default like Deny; the lookup keeps the secondary intent, and Deny takes `denyButtonIntent`. |
| `confirmPromptClassName` | The "Approve only if this code is on your TV" line above the decision; null draws `'text-center font-medium text-fg'`. |
| `actionButtonClassName` | Classes appended to every action button of both screens: email, new code (while waiting and after a denied, expired or failed code), guest and Continue on the code screen; the lookup, Approve, Deny and Close on the approval screen. A host uses it to size the labels per device (`'tv:text-xl'`). `''` by default, which appends nothing. |
| `noticeIcon`, `noticeIconClassName` | A glyph before each warning, inside the warning banner (`warningBannerClassName`); it takes the banner's text colour unless the className names one. |
| `approveDoneTextClassName` | The approved and denied sentences. |
| `showApproverIdentity`, `approverIdentityClassName`, `identityLabelClassName` | Says who is approving: "Signed in as" (`magic_starter.device_approve.signed_in_as`), the signed-in account's avatar (its photo, or its initial), name and email, above the code field and the facts. Off by default; null classNames draw `'w-full flex flex-col gap-2'` and `'text-xs font-medium text-fg-muted'`. |
| `warningBannerClassName` | The box of each warning (another network, a code from a link), as an amber banner; null draws `MagicStarterAuthTheme.errorBannerClassName`. The card's error banner keeps the auth one. |
| `factIcons`, `factIconBoxClassName`, `factIconClassName` | A glyph per `MagicStarterDeviceFact`: `device` beside the whole reported group, `issueCountry`, `approverCountry` and `issued` before their line. `{}` by default; null classNames draw `'shrink-0'` around a `'text-lg text-fg-muted'` glyph. |
| `factDividerClassName` | A rule between what the device reported and what the server read, as `'w-full h-px bg-gray-200 dark:bg-gray-700'`. None by default. |
| `denyButtonIntent` | The intent of Deny, `ButtonIntent.secondary` by default (`ButtonIntent.ghost` for a quiet one). |
| `decisionLayout`, `decisionRowBreakpoint` | `MagicStarterDeviceDecisionLayout.stacked` (default) or `row`, which gives Approve and Deny an equal share of one row; with a breakpoint name (`'md'`) the row starts there and the buttons stay stacked below. |
| `codeFieldClassName` | The field the code is typed into, as a large centred monospaced code; null draws `MagicStarterFormTheme.inputClassName`. |
| `approveColumnsBreakpoint`, `approveAside`, `approveSideClassName`, `approveMainClassName` | From the breakpoint up, a code to decide on is drawn in two columns: the heading, the subtitle, the approver's identity, the warnings and the `approveAside` builder at the side, the facts, the code and the decision in the main column. Widen the card (`MagicStarterAuthTheme.cardClassName`) for it, and keep a width (`flex-1`, `w-[320px]`) in both column classNames, since a column without one has no width in the row. Null by default: one column. |
| `showApprovedDetail`, `approveDoneDetailClassName` | Draws an approval as two lines, "Approved." (`approved_title`, in `approveDoneTextClassName`) and "Your TV will sign in shortly." (`approved_detail`, null draws `'text-center text-sm text-fg-muted'`), instead of the one `approved` sentence. A denial stays one sentence. Off by default. |

A breakpoint name the Wind theme does not carry throws a `StateError` naming the field, as the other width-driven settings do.

`doneMarkIcon`, with `doneMarkClassName` and `doneMarkIconClassName` (null draws the auth theme's `successMarkClassName` and `successMarkIconClassName`), puts a mark above the TV's signed-in state and the approval screen's approved state; a denial gets none. `useWindTheme()` derives nothing in this theme and keeps what you set; `useTheme()` resets it, so call `useDeviceTheme()` after that.

<a name="routes-and-view-keys"></a>
## Routes and View Keys

`registerMagicStarterAuthRoutes()` registers both routes while `device_code` is on:

| Route | Helper | Group | View key | Layout |
|:------|:-------|:------|:---------|:-------|
| `/auth/device` | `MagicStarterConfig.deviceCodeRoute()` | `guest` middleware | `auth.device_code` | `layout.guest` |
| `/auth/device/approve?code=` | `MagicStarterConfig.deviceApproveRoute()` | `auth` middleware (a guest account signs in first) | `auth.device_approve` | `layout.guest` |

The approval route sits behind `auth`, so a signed-out visit is sent to sign in first. The package's `EnsureAuthenticated`, and the subclass of it that `starter:install` writes, records the link with its query, so sign-in returns to the approval page with its `code`, which is looked up as a link code like any other (see [Middleware](./middleware.md)). Both keys are registered only while `device_code` is on, and `MagicStarter.view.make` throws `StateError` for either one otherwise. The page titles are `magic_starter.titles.device_code` and `magic_starter.titles.device_approve`; the copy lives under `magic_starter.device_code.*` and `magic_starter.device_approve.*` in the English stub.

<a name="overriding-a-screen"></a>
## Overriding a Screen

Register a builder under the key before the manager is first resolved; a default registers only while its key is free.

```dart
MagicStarter.view.register(
  'auth.device_code',
  () => const BrandedDeviceCodeView(),
);
```

Your view extends `MagicStatefulView<MagicStarterDeviceCodeController>`, calls `controller.start()` once after its first frame, reads `status`, `userCode`, `verificationUri`, `verificationUriComplete`, `secondsRemaining`, and in the `signedIn` status `signedInName`, `signedInEmail` and `signedInPhotoUrl` (then `continueSignIn()` concludes the session), listens to `remaining` (a `ValueListenable<int>`, for example through a `ValueListenableBuilder`) for the countdown, since a tick does not notify the controller's listeners, and calls `controller.cancel()` when it closes. An approval view does the same with `MagicStarterDeviceApproveController`: `open`, `lookup`, `approve`, `deny`, `forget`, and the getters `status`, `facts`, `lookedUpCode`, `error`, `mustType`, `canApprove`, `needsLookup`, `factsMatchField` and `isBusy`.

<a name="the-backend"></a>
## The Backend

The screens call `magic-starter-laravel`'s `api/v1` routes, which exist only with the `device-code` feature on (`Features::deviceCode()`). Every route answers 404 without it.

| Controller call | Request |
|:----------------|:--------|
| `MagicStarterDeviceCodeController.start` | `POST /auth/device/code` (guest) |
| `MagicStarterDeviceCodeController` poll | `POST /auth/device/token` (guest) |
| `MagicStarterDeviceCodeController.cancel` | `POST /auth/logout` presenting the held token, for a session `cancel()` drops before **Continue**, or one whose login fails after a `cancel()` during **Continue** |
| `MagicStarterDeviceApproveController.lookup` | `GET /auth/device/{user_code}` |
| `MagicStarterDeviceApproveController.approve` | `POST /auth/device/{user_code}/approve` with `entry` and any proof |
| `MagicStarterDeviceApproveController.deny` | `POST /auth/device/{user_code}/deny` |

The backend's `device_code` config holds the code lifetime, the poll interval, the `slow_down` step, the verification address the QR code is built on, and the abilities and lifetime of the token the TV receives. A token that cannot `*` (the TV's own) cannot approve another device.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Turning `device_code` on with the backend feature off | Every request answers 404 and the TV screen shows its failure message. Enable `device-code` on `magic-starter-laravel` too. |
| Expecting the approval link to approve on open | Opening it only looks the code up; the person presses Approve. |
| Relying on `entry=typed` in a URL to skip the typing step | The screen ignores `entry`: any code in the route is a link code, and from another network it must be typed from the TV. |
| Passing a code out of a link to `openTyped` | It would be approved as typed from any network, which is what a forwarded link needs. Put it in the route as `?code=`. |
| Calling `Auth.login` with the polled token | Use the controller: the session concludes through `completeSignIn`, which every sign-in shares. |
| Reading `device_code` or `user_code` into a log or breadcrumb | Neither belongs there; the controllers log only a status or an error type. |
| Changing the code's shape on the backend alone | The approval screen drops the characters its own alphabet lacks and finds no code. Set `magic_starter.device_code` to the same shape. |
| Comparing a typed code as it stands | Normalise it with `MagicStarterDeviceApproveController.normaliseCode`; the dash and the case are not part of the code. |
| Calling `MagicStarter.view.make('auth.device_code')` with the toggle off | It throws `StateError`; check `MagicStarterConfig.hasDeviceCodeFeatures()` first. |
| Logging the session in yourself to show who signed in on the TV | The guest redirect leaves the screen at once. Turn on `features.device_code_signed_in`, which holds the session until **Continue**. |
| A two-column approval or a stacked action column at its own width that collapses | Each column of `approveSideClassName` and `approveMainClassName` needs a width (`flex-1`, `w-[320px]`) in a row; with `actionButtonFill: false`, size the buttons through `actionButtonClassName`. |
| Expecting a photo in the TV's signed-in avatar for every account | The avatar draws the answer's `data.user.profile_photo_url`; an account without one, or a backend that leaves it out of the answer, shows the initial. |
| Switching on `MagicStarterDeviceCodeStatus` without a `signedIn` case | The status has a sixth value, which only `features.device_code_signed_in` reaches, but an exhaustive switch needs the case either way. |
<a name="related-documentation"></a>
## Related Documentation

- [Authentication](./authentication.md): the other sign-in routes and the handoff.
- [Confirming Identity](./identity-confirmation.md): how the step-up proof is produced.
- [Configuration](../getting-started/configuration.md): the feature toggles and route prefixes.
- [View Registry](../architecture/view-registry.md): overriding a screen by key.
