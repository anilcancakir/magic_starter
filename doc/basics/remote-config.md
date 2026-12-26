# Remote Config

The capabilities staff switched off and the notices they published, read from the backend and kept on the device, and the two headers the backend judges a switch by.

- [Introduction](#introduction)
- [The Client Headers](#the-client-headers)
    - [Cross-Origin Web Builds](#cross-origin-web-builds)
- [Enabling](#enabling)
- [Switches](#switches)
- [Announcements](#announcements)
- [Ready-Made Views](#ready-made-views)
- [When It Reads](#when-it-reads)
- [What the Device Keeps](#what-the-device-keeps)
- [Testing](#testing)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="introduction"></a>
## Introduction

`magic-starter-laravel` 1.5.0 lets staff turn a capability off for everyone or for chosen platforms and builds, and publish an announcement for a while, both without a release. The server refuses the routes of a capability that is off with a 503. The starter adds the client half in two toggles:

| Toggle | Absent key | New app | Does |
|:-------|:-----------|:--------|:-----|
| `client_context_headers` | `false` | `true` | Names the platform and the build on every request |
| `remote_config` | `false` | `false` | Reads the switches and the announcements into `MagicStarterRemoteConfig` |

With `remote_config` on there is a ready-made view for each, a sheet for a capability that is off and a strip for the announcements; see [Ready-Made Views](#ready-made-views). Hiding the button is still yours.

<a name="the-client-headers"></a>
## The Client Headers

A new app sends them: `starter:install` and the published config write `'client_context_headers': true`. An app that updates adds that line under `magic_starter.features`. A switch limited to a platform or a range of builds only reaches an app that sends the headers.

With the toggle on, every request through the `Http` facade carries:

| Header | Value |
|:-------|:------|
| `X-Client-Platform` | `ios`, `android` or `web` |
| `X-Client-Build` | The build number of the running app, a whole number from 1 to 2147483647 |

A value the backend would not take is left out: the platform on macOS, Windows, Linux and tvOS, a build number that is no such number (`1.4.0`, `007`), and the build until the platform has reported it, moments after the start. A backend without remote switches ignores both.

Two kinds of request go without them. Requests sent while an earlier provider boots, such as the read of the signed-in user, come before the starter adds the headers. Requests the starter sends without your network interceptors (the guest claim, the sign-in handoff and the revoke of a dropped session) carry no interceptor's headers. A switch limited to a platform or a build does not reach either.

To send neither header, leave the toggle out or set it to `false`.

<a name="cross-origin-web-builds"></a>
### Cross-Origin Web Builds

A browser asks the API whether it accepts a custom header before it sends one to another origin. Laravel's default `config/cors.php` has `'allowed_headers' => ['*']`, which accepts both. A backend that lists its headers has to name them, next to the `X-Timezone` that magic already sends:

```php
'allowed_headers' => [
    'Accept', 'Accept-Language', 'Authorization', 'Content-Type', 'X-Timezone',
    'X-Client-Platform', 'X-Client-Build',
],
```

> [!WARNING]
> With a list that lacks them, the browser refuses every request of a web build on another origin. Add them to the list before you turn the headers on, or leave the headers off. Native builds, and a web build on the API's own origin, are not affected.

<a name="enabling"></a>
## Enabling

Turn on `Features::remoteSwitches()`, `Features::announcements()` or both on the backend, then the reader in `lib/config/magic_starter.dart`:

```dart
'features': {
  'remote_config': true,
},
'remote_config': {'interval_minutes': 5},
```

It is off by default because a backend without the `GET settings` route would answer 404 on every start. `GET announcements` is asked only while `GET settings` reports `features.announcements`. The reader also keeps `features.otp_registration` as `otpRegistration` (`null` until known), which decides whether `verifyOtp` sends [extra sign-up fields](./authentication.md#extra-sign-up-fields).

<a name="switches"></a>
## Switches

Say in a service provider's `boot()` what each switch answers while the server has not answered yet, with the `failClosed` the backend defines it with:

```dart
MagicStarterRemoteConfig.instance
  ..register('photo_upload', failsClosed: true)
  ..register('comments', failsClosed: false);
```

`MagicStarterRemoteConfig` is a `ChangeNotifier`, so a screen follows it:

```dart
final MagicStarterRemoteConfig config = MagicStarterRemoteConfig.instance;

ListenableBuilder(
  listenable: config,
  builder: (context, _) {
    final MagicStarterSwitchedOff? off = config.off('photo_upload');

    return off == null
        ? const UploadButton()
        : WText(off.message ?? trans('photos.upload_off'));
  },
);
```

| Member | Answers |
|:-------|:--------|
| `off(key)` | A `MagicStarterSwitchedOff` with `key` and `message`, or `null` while the switch is on. `message` is the reason staff wrote, or `null` |
| `isOff(key)` | `bool` |
| `register(key, failsClosed:)` | Nothing; without it a key is on until the server says otherwise |

`off` answers from the first of these that knows the key:

1. a route that refused a request with `feature_switched_off` since the last read, so a button that cannot work goes at once. The refused request reaches its caller unchanged;
2. the last good answer of the server;
3. the registered default.

With `remote_config` off every switch is on.

> [!NOTE]
> A switch here only hides an entry point. The server refuses the route whatever the app shows.

<a name="announcements"></a>
## Announcements

`announcements` lists what to show now, newest first. Each `MagicStarterAnnouncement` has an `id`, a `severity` (`info` or `warning`), a `title`, a `body`, `dismissible` and `endsAt`. The texts are plain text in the language the server chose: never render them as HTML.

```dart
for (final MagicStarterAnnouncement notice in config.announcements)
  NoticeStrip(
    title: notice.title,
    body: notice.body,
    onClose: notice.dismissible ? () => config.dismiss(notice.id) : null,
  ),
```

`dismiss(id)` hides a notice on this device, across restarts and sign-ins, until its `endsAt` has passed; an end that staff move later counts from the next read that lists the notice. It does nothing for a notice with `dismissible: false`, and one that staff make non-dismissible later is listed again.

A notice whose `endsAt` has passed is not listed. Nothing notifies at that moment, so a screen left open shows it until it is built again, until the next successful read or until a `dismiss` call. The announcement strip below drops it at the next successful read, when the strip itself is built again, or on a dismiss.

<a name="ready-made-views"></a>
## Ready-Made Views

Two views are registered while `remote_config` is on. An app replaces either by key, and keeps how it is opened or when it shows.

**The switched-off sheet.** Open it where the person reaches for a capability that is off:

```dart
final MagicStarterSwitchedOff? off =
    MagicStarterRemoteConfig.instance.off('photo_upload');

if (off != null) await MagicStarterSwitchedOffView.show(context, off);
```

It shows the reason staff wrote, or `magic_starter.switched_off.description` when they wrote none, and a button that closes it. It opens as a bottom sheet, and as a dialog where the modal theme's presentation is `adaptive` and the screen is wide.

**The announcement strip.** Place it where the notices belong, usually above the page content, inside the page's own scroll view:

```dart
SingleChildScrollView(
  child: Column(
    children: [
      const MagicStarterAnnouncementStrip(),
      content,
    ],
  ),
)
```

It follows the reader and draws nothing without a live notice. A warning has its own icon, tint and screen reader name. A dismissible notice has a button that calls `dismiss(id)`, named after its title. It adds no safe area, so put it under an app bar or inside your own `SafeArea`. Keep it in a scroll view: one long notice at large text is enough to overflow a screen that pins it above the page.

**Your own look.** Register a builder under the view's key in a provider's `boot()`:

```dart
MagicStarter.view.registerFor<MagicStarterSwitchedOff>(
  MagicStarterSwitchedOffView.viewKey, // 'remote_config.switched_off'
  (off) => MySwitchedOffContent(off: off),
);

MagicStarter.view.registerFor<List<MagicStarterAnnouncement>>(
  MagicStarterAnnouncementStrip.viewKey, // 'remote_config.announcements'
  (notices) => MyNoticeList(notices: notices),
);
```

Your announcement view receives the live notices only and calls `MagicStarterRemoteConfig.instance.dismiss(id)` itself.

The words come from `magic_starter.switched_off.title`, `.description` and `.close`, and `magic_starter.announcements.dismiss`, `.info` and `.warning`; `dismiss` takes the notice's title as `:title`. An app that installed before adds them to each of its language files.

<a name="when-it-reads"></a>
## When It Reads

- Once at the start, without holding up the first page, and on a resume when the last read began at least `remote_config.interval_minutes` ago (default 5).
- After a failed read, on a resume a minute after the failure, or after the interval when that is shorter.
- At once after a sign-in and a sign-out, whatever the interval says, because the server chooses the announcements per person. The ones of the account before are dropped before the read.

A read that fails changes nothing and is logged as a warning. A read that began later, a change of account and a test reset each make an earlier read's answer count for nothing.

The texts come in the language of the read, so after a language switch they change with the next one.

<a name="what-the-device-keeps"></a>
## What the Device Keeps

The last good answer and the dismissed notices, each id with the end of its notice, are kept in magic's `Cache`, so the next start knows them before the first answer. Writes run one after another. A sign-out has deleted the announcements of that account from the device before `Auth.logout()` returns, so a sign-in and a sign-out wait for the cache store: a store of your own has to end every write, with an error if need be. The switches stay, since the server judges them by platform and build alone. A host that binds no cache keeps both for the run.

<a name="testing"></a>
## Testing

The reader keeps a resume listener and its state for as long as the app lives. A test that boots the starter with `remote_config` on releases them:

```dart
tearDown(MagicStarterRemoteConfig.resetForTesting);
```

It also forgets the registered defaults and drops the answer of a read still under way. It clears nothing on the device: `Cache.fake()` gives each test its own.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Turning `remote_config` on against a backend older than 1.5.0 | It lists no switch and no announcement, so every switch is on. Update the backend. |
| Expecting a platform or build rule to reach an app that updated | Add `'client_context_headers': true`; an absent key sends no header. |
| Expecting a platform rule to reach the web build of another origin | The headers have to be [allowed by CORS](#cross-origin-web-builds). |
| Expecting a build rule to reach a build without a number | Set a build number (`--build-number`); without a valid one only the rules without a build range apply. |
| Holding on to `announcements` in a field | Read it in `build`: the list leaves out what ended or was dismissed since. |
| Using a switch as the only guard | Put `remote-switch:<key>` on the route in the backend. |

<a name="related-documentation"></a>
## Related Documentation

- [Configuration](../getting-started/configuration.md): the toggles and the interval.
- [Service Provider](../architecture/service-provider.md): when the interceptors and the reader start.
- [Releases](./releases.md): the update banner and the required-update screen.
