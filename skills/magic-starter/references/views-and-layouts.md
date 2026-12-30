# Views, layouts and the shell

Every key below is registered by `MagicStarterManager.registerDefaultViews()`, which the manager's constructor calls. A default registers only while its key is free, so a host registration made in any provider wins. A key whose toggle is off is never registered, and `make(key)` throws `StateError` for it.

## View keys

| Key | Registered when | Default widget |
|:----|:----------------|:---------------|
| `auth.login` | always | `MagicStarterLoginView` |
| `auth.register` | always (the route needs `registration`) | `MagicStarterRegisterView` |
| `auth.forgot_password` | always | `MagicStarterForgotPasswordView` |
| `auth.reset_password` | always | `MagicStarterResetPasswordView` |
| `auth.verify_email` | `email_verification` | `MagicStarterVerifyEmailView` |
| `auth.verify_email_notice` | `email_verification` | `MagicStarterVerifyEmailNoticeView` |
| `auth.two_factor_challenge` | `two_factor_challenge` (follows `two_factor` while unset) | `MagicStarterTwoFactorChallengeView` |
| `auth.pending_sign_up`, `auth.verify_sign_up` | `registration` | `MagicStarterPendingSignUpView`, `MagicStarterVerifySignUpView` |
| `auth.social_link`, `auth.confirm_social_link` | `social_login` | `MagicStarterSocialLinkView`, `MagicStarterConfirmSocialLinkView` |
| `auth.otp_verify` | `phone_otp` or `email_otp` | `MagicStarterOtpVerifyView` |
| `auth.handoff` | `handoff` | `MagicStarterHandoffView` |
| `auth.device_code` | `device_code` | `MagicStarterDeviceCodeView` (the TV's code, QR and poll) |
| `auth.device_approve` | `device_code` | `MagicStarterDeviceApproveView` (the signed-in phone approves or denies) |
| `settings.hub` | always | `MagicStarterSettingsHubView` |
| `profile.profile` | always | `MagicStarterProfileSubPageView` |
| `settings.appearance` | always | `MagicStarterAppearanceView` |
| `settings.security.password` | always | `MagicStarterPasswordView` (a password-less account sees Set password) |
| `settings.language` | `extended_profile` | `MagicStarterLanguageView` |
| `settings.timezone` | `timezones` | `MagicStarterTimezoneView` |
| `settings.newsletter` | `newsletter` or `analytics` | `MagicStarterNewsletterView` (the Email & privacy page; the analytics switch shows with `analytics` on, and `boot()` requires the host's `applyAnalyticsOptOut` hook) |
| `settings.changelog` | `releases` | `MagicStarterChangelogView` |
| `app_update.required` | `required_update` | `MagicStarterRequiredUpdateView`; `registerFor<MagicStarterRequiredUpdate>` (installed and minimum build and version, `storeUrl`, `openStore()`, which answers `false` when the store did not open) |
| `account.suspended` | `suspensions` | `MagicStarterSuspendedView`; `registerFor<MagicStarterSuspension>` (`reason`, `message`, `until` in UTC or `null`, `appealUrl`, `openAppeal()`, `checkAgain()`, which answers `lifted`, `stillSuspended` or `failed`) |
| `remote_config.switched_off` | `remote_config` | `MagicStarterSwitchedOffView`, opened with `MagicStarterSwitchedOffView.show(context, off)`; `registerFor<MagicStarterSwitchedOff>` |
| `remote_config.announcements` | `remote_config` | `MagicStarterAnnouncementsView`, drawn by the host-placed `MagicStarterAnnouncementStrip`; `registerFor<List<MagicStarterAnnouncement>>` (live notices only) |
| `app_update.banner` | never by default | `MSUpdateBanner` while nothing is registered; `registerFor<MagicStarterUpdateOffer>` (`version`, `installed`, `reloads`, `update`, `later`) |
| `settings.security.two_factor` | `two_factor` | `MagicStarterTwoFactorView` |
| `settings.security.sessions` | `sessions` | `MagicStarterSessionsView` |
| `settings.security.connected_accounts` | `social_login` | `MagicStarterConnectedAccountsView` |
| `teams.create`, `teams.settings`, `teams.invitation_accept` | `teams` | `MagicStarterTeamCreateView`, `MagicStarterTeamSettingsView`, `MagicStarterTeamInvitationAcceptView` |
| `teams.billing` | `billing` | `MagicStarterBillingView` (no route; the host mounts it) |
| `support.index`, `support.create`, `support.thread` | `support` | `MagicStarterSupportIndexView`, `MagicStarterSupportCreateView`, `MagicStarterSupportThreadView` |
| `support.help`, `support.article` | `support` | `MagicStarterSupportHelpView`, `MagicStarterSupportArticleView` (an override draws the body with `MagicStarterSupportArticleBody`, which keeps typed HTML literal) |
| `support.feedback` | `support` and `support_feedback` | `MagicStarterFeedbackView` |
| `support.chat`, `support.chat_panel` | `support` and `support_chat` | `MagicStarterSupportChatLauncher` (the host mounts it once), `MagicStarterSupportChatPanel` |

For a version line on a page of your own, `MagicStarterAppVersion` draws the version and build; `withPlatform: true` adds the platform (`Version 1.4.0 (212) · iOS 26.1`, key `magic_starter.releases.version_caption_platform` in every language file). `MagicStarterAppBuild.platformLabel()` answers the platform alone.

`profile.settings` is not registered. `MagicStarterProfileSettingsView` is exported and publishable, but nothing mounts it, and `MagicStarterProfileController.profile()` still asks the registry for that key, so it throws until a host registers it.

`notifications.list` and `notifications.preferences` live on `magic_notifications`' `Notify.view`. `registerMagicStarterNotificationRoutes()` re-registers them there wrapped in this package's page geometry unless the host already chose one (`Notify.view.hasOverride`), so a host override lands whether it runs before or after the routes.

## Layout and modal keys

| Key | Default |
|:----|:--------|
| `layout.app` | `MagicStarterAppLayout`: sidebar with brand, navigation and user menu from `navigationBreakpoint` up (icon rail between it and `sidebarExpandedBreakpoint`), drawer and bottom bar below it; the notification bell and polling when `notifications` is on |
| `layout.guest` | `MagicStarterGuestLayout`: a centred, scrolling column for the auth pages and the public invitation page |
| `modal.confirm` | `MagicStarterConfirmDialog` (`ConfirmDialogVariant.primary`, `danger`, `warning`) |
| `modal.password_confirm` | `MagicStarterPasswordConfirmDialog` |
| `modal.two_factor` | `MagicStarterTwoFactorModal` |

`makeLayout(key, child:)` hands your builder the child unchanged; under a route group it is go_router's shell navigator, which mounts each route as its own page. Render it once and do not key it on the route path: under go_router 18 a path key recreates the navigator's state on every route change, and a page that reads `GoRouterState.of` in `build` never returns when it is left.

## Slots

| View key | Slots read |
|:---------|:-----------|
| `auth.login`, `auth.register` | `header`, `formFooter`, `footer` |
| `auth.forgot_password`, `auth.reset_password`, `auth.two_factor_challenge`, `auth.otp_verify`, `auth.pending_sign_up`, `auth.social_link` | `header`, `footer` |
| `settings.hub`, `profile.profile`, `teams.create`, `teams.invitation_accept` | `header`, `footer` |
| `teams.settings` | `header`, `footer`, `afterSection:members` |
| `teams.billing` | `plan_card_highlight` |

Slots are stored under `'<viewKey>.<slotName>'`; `buildSlot` answers `null` when none is registered and `clear()` removes them.

## Shell hooks

| Facade call | Effect |
|:------------|:-------|
| `useNavigation(mainItems:, systemItems:, bottomItems:, profileMenuItems:)` | The sidebar, drawer, bottom bar and profile menu items, each a `MagicStarterNavItem(icon:, labelKey:, path:, activeIcon:, badgeCount:, badgeLabelKey:)`. `badgeCount` is a `ValueListenable<int?>`: hidden at `null` or zero, `99+` above 99. |
| `useHeader((context, isDesktop) => ...)` | Replaces the shell header. |
| `MSPageHeader(backLabel:, backFallback:)` | The back control takes taps in at least 48 x 48 whatever `backControlClassName` draws (not when that class flexes, or the header's own container class flexes, is `relative` or sets a `z-*`). Do not enlarge the class to get a bigger target: that moves the title. |
| `MSPageHeader(popBack: true)`, `MSPageScaffold(popBack: true)` | Back goes back by the stack and opens `backFallback` only with nothing beneath. Pair with `MSSettingsNavRow(push: true)`, or the row replaces and there is nothing to go back to. |
| `MSTapScope`, `magicStarterTouchTarget(link)` | Android takes taps in 48 x 48 around small buttons and auth links. A layout of your own wraps its body in `MSTapScope`, or the area beside a control takes no tap. |
| `useSidebarFooter((context) => ...)` | A widget at the foot of the sidebar and drawer. |
| `useHostPageChrome((context) => bool)` | Where it answers true, every `MSPageHeader` and `MSPageScaffold` draws only its actions and reports a `MagicStarterPageChromeEntry` (`title`, `subtitle`, `backLabel`, `backFallback`) to `MagicStarter.pageChrome.current`, for a host bar to draw. |
| `MagicStarter.manager.pageContainerClassName` | The width cap and padding of every page container. |
| `MagicStarter.manager.pageSectionsClassName` | Appended to the `mt-6 gap-6` sections column of every `MSPageScaffold`, before the page's `childrenClassName`. Empty by default. |

`MagicStarterHideBottomNav(child: page)` collapses the phone's bottom bar with that page's transition; a replacement layout opts in with `MagicStarterBottomNavScope` at its root and its bar inside `MagicStarterBottomNavSlot`. `MagicStarterHideChrome` marks an immersive route group, which needs its own `layoutId`. Every other authenticated group uses `MagicStarterLayoutIds.app`, since two groups with different ids are two shells and the layout rebuilds between them.

`MSPageScaffold(footer:, footerClassName:)` docks a widget below the scroll, inside the page margins; `footerClassName` styles the area around it from edge to edge, under the home indicator too (`bg-surface-container border-t border-color-border`). Never put that surface on the footer itself: it stops at the margins. `childrenClassName` is appended to the sections column's own `mt-6 gap-6`: `mt-1` brings the first section up to the header. `inlineActions` (`null`: the page header theme decides) goes to the header the scaffold builds. A page that floats its own control over the leading top corner passes an empty box of its width as `compactLeading` (the control itself would be drawn twice while it floats): only the compact bar of a large title draws it, in place of the back control, so the collapsed title is not under the floating one.

`MSMasterDetail` inside `MSPageScaffold` scrolls both columns with the page. For a list and a detail that scroll independently, pass `scrollable: !MSMasterDetail.isSplit(context, breakpoint: <same>)` to the scaffold and `scrollPanes: true` (default `false`: no scroll of its own, so a pane may be a `ListView` where the height is bounded, as under `scrollable: false`) to the master-detail: with no page scroll the last section gets a bounded height, and the master-detail then gives each column its own scroll (one scroll for the single column below the breakpoint). Key the `detail` per item (`ProductDetail(key: ValueKey(id), ...)`): side by side the list keeps its offset across selections and the detail column opens at its top whenever the detail's `key` changes; an unkeyed detail keeps its offset. With `scrollPanes: true` never pass a scroll view as a pane (it throws on an unbounded height) and never wrap the widget in a scroll of your own; an unbounded height puts it back on the page scroll.

The settings hub's sections are exported as `MagicStarterSettingsAccountGroup`, `MagicStarterSettingsSecurityGroup` and `MagicStarterSettingsPreferencesGroup`, with their feature and ability checks, for a host that composes its own settings page.

## Publishing

`dart run magic:dowel starter:publish --tag=<group>[:scope]`, groups `config`, `views`, `layouts`, `middleware`, `lang`, `all` (default): `views:auth`, `views:auth.login`, `layouts:app`. Views go to `lib/resources/views/starter/`, layouts to `lib/resources/layouts/starter/`, their relative imports rewritten to the package barrel (`package:magic_starter/src/...` where the barrel does not cover the target), and each is registered in `AppServiceProvider` under an `as published` import. `--force` overwrites. A published copy is a snapshot; `starter:doctor` lists published views and warns for one `AppServiceProvider` does not register.
