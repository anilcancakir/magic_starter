# Releases

The opt-in `releases`, `app_update` and `required_update` features: a "What's new" page, a build caption, an update banner and a required-update screen, all read from the backend's `GET releases` and from the web bundle's `version.json`.

- [Basic Usage](#basic-usage)
- [The Releases Feed](#the-releases-feed)
- [The Changelog Page](#the-changelog-page)
- [The Version Caption](#the-version-caption)
- [The Update Banner](#the-update-banner)
    - [Drawing the Offer Yourself](#drawing-the-offer-yourself)
- [Web](#web)
- [iOS and Android](#ios-and-android)
- [Required Update](#required-update)
    - [While the Gate Is Closed](#while-the-gate-is-closed)
    - [Replacing the Required-Update View](#replacing-the-required-update-view)
    - [Testing an App With the Gate or the Banner](#testing-the-gate-or-the-banner)
- [Translations](#translations)
- [Gotchas](#gotchas)
- [Related Documentation](#related-documentation)

<a name="basic-usage"></a>
## Basic Usage

`releases` adds a "What's new" page, a row for it on the settings hub and a version caption. `app_update` adds a banner that offers the newest build without interrupting the customer. `required_update` stops a store build the backend no longer supports. Turn on the ones you want in `lib/config/magic_starter.dart`:

```dart
'features': {
  'releases': true,
  'app_update': true,
  'required_update': true,
},
```

All three default to `false`. `registerMagicStarterProfileRoutes()` registers the changelog route like every other settings page and the service provider registers the required-update route, so a host that already has both adds nothing else.

They read one guest-readable endpoint of `magic-starter-laravel`, `GET releases`. The backend has to enable its `releases` feature (`Features::releases()` in `config/magic-starter.php`) as well: with it off the endpoint answers 404, the changelog page shows its error state, the store banner stays quiet and no build is ever stopped. The client reads no flag from the backend, so the two sides are switched on separately. The web banner does not use the endpoint; it reads `version.json` (see [Web](#web)).

<a name="the-releases-feed"></a>
## The Releases Feed

The client reads one body, newest release first, capped on the backend by `magic-starter.releases.limit` (default 50):

```json
{
  "data": [
    {
      "version": "1.1.0",
      "published_at": "2026-10-20T09:00:00.000000Z",
      "ios_build": 15,
      "android_build": 15,
      "items": [
        { "type": "new", "text": { "en": "Dark mode", "tr": "Koyu tema" } }
      ]
    }
  ],
  "meta": {
    "latest_build": { "ios": 15, "android": 15 },
    "minimum_build": { "ios": 12, "android": null }
  }
}
```

An item's `type` is `new`, `improved` or `fixed`; an item with any other type is skipped, so an older app keeps working when the backend learns a new one. The page shows the reader's own language, then `magic_starter.defaults.locale`, then the first entry that is not empty. `published_at`, `ios_build`, `android_build` and every `latest_build` and `minimum_build` value may be `null`, and `meta` may be missing.

`minimum_build` is the lowest build of each platform the operator still supports, set on the backend with `releases.minimum_build`; a backend without that setting sends no `minimum_build`, which reads as no minimum. `MagicStarterReleaseFeed` exposes it as `minimumIosBuild` and `minimumAndroidBuild`, and `required_update` enforces it (see [Required Update](#required-update)).

`MagicStarterReleasesController` reads it. `readFeed()` is the stateless read the banner and the gate use and answers `null` on any failure (logged as a warning); `fetchReleases()` loads the feed into the controller state for the page.

<a name="the-changelog-page"></a>
## The Changelog Page

With `releases` on, the settings hub gets a "What's new" row in its Preferences group, and the page opens at `MagicStarterConfig.settingsChangelogRoute()` (`/settings/changelog`, which follows `profile_prefix`). It is pushed (`.stacked()`), so the back gesture returns to the hub.

Each release is a card with its version, its date and one line per change, tagged with a New, Improved or Fixed badge. A failed read shows an error state with "Try again", and a feed with no releases shows an empty state.

The view key is `settings.changelog`. Replace the page the usual way:

```dart
MagicStarter.view.register('settings.changelog', () => const MyChangelogView());
```

<a name="the-version-caption"></a>
## The Version Caption

`MagicStarterAppVersion` is a one-line caption naming the build the app runs. The settings hub and the changelog page show it when `releases` is on; on the hub it closes the page, below anything a host registers in the hub's `footer` slot. A host that wants it elsewhere places the widget itself:

```dart
const MagicStarterAppVersion()
```

The text is the `magic_starter.releases.version_caption` line (`Version :version`), where the version reads `1.0.0 (14)` on iOS and Android, with `14` as the build number, and `1.0.0 · <build>` on the web. It shows only the version when the build number is empty. Pass `className` to replace the default style (`text-xs text-fg-muted text-center`). The widget renders nothing while the read is pending and when the platform cannot answer.

`MagicStarterAppVersion(withPlatform: true)` also names the platform, through the `magic_starter.releases.version_caption_platform` line (`Version :version · :platform`), so a person can read out `Version 1.4.0 (212) · iOS 26.1` to support. It is off by default. The caption stays as above when the platform is unknown, or when neither the current language nor the fallback one has that line. A language that lacks it shows the fallback language's line, so add it to every language file before you turn this on.

`MagicStarterAppBuild.platformLabel()` answers the same platform for a screen of your own:

| Platform | Label |
|:---------|:------|
| iOS, macOS, tvOS | `iOS 26.1`, `macOS 26.1`, `tvOS 26.1`; the name alone when the system reports no readable version |
| Android | `Android`, without a version: the system string is not the Android release |
| Windows, Linux | `Windows`, `Linux` |
| Web | `Web` |
| Any other | `null` |

The support conversation's client info reads the same package info, so the caption and the report agree.

<a name="the-update-banner"></a>
## The Update Banner

`MagicStarterAppUpdateBanner` is a non-modal strip with a message, one action and "Later". The shipped app layout mounts it when `app_update` is on. A host with its own layout places it by hand, near the top of the content:

```dart
const MagicStarterAppUpdateBanner()
```

It checks once after mounting and again whenever the app resumes, at most once per 15 minutes (`MagicStarterAppUpdateBanner.checkInterval`). In a store build a read of the feed that failed is tried again on the first resume after one minute. It never reloads by itself and never opens a dialog.

"Later" remembers the offered build in the `Vault` under `magic_starter.app_update.dismissed_build`, so the banner stays hidden for that build and returns only for a newer one. If the write fails, the banner is still hidden for the rest of the session.

A check that cannot read a build (no network, a refusal, an unreadable store) logs a warning and leaves the banner as it was. Desktop, debug and profile builds, and an app with `app_update` off, render nothing and start no timer.

<a name="drawing-the-offer-yourself"></a>
### Drawing the Offer Yourself

Register a view under `app_update.banner` to draw the offer your own way. The banner still decides when it shows and what each press does; the builder gets a `MagicStarterUpdateOffer`:

```dart
// In AppServiceProvider.boot()
MagicStarter.view.registerFor<MagicStarterUpdateOffer>(
  'app_update.banner',
  (offer) => MSUpdateBanner(
    message: trans(offer.reloads ? 'update.reload' : 'update.store'),
    version: offer.version,
    installed: offer.installed,
    actionLabel: trans('update.action'),
    actionIntent: ButtonIntent.secondary,
    onAction: offer.update,
    dismissLabel: trans('update.later'),
    onDismiss: offer.later,
  ),
);
```

| Field | Value |
|:------|:------|
| `version` | The version on offer, such as `1.5.0`, or `null` when no release in the feed carries that build. Always `null` on the web, whose check knows only a build number. |
| `installed` | The version that is running, or `null` when the platform reports none. |
| `reloads` | `true` on the web, where `update` reloads the page instead of opening the store. |
| `update` | Reloads the page or opens the store page. |
| `later` | Hides the offer and remembers the declined build. |

`MSUpdateBanner` draws `version` and `installed` as one small line under the message, joined with a middle dot, and nothing when both are absent. `actionIntent` is `ButtonIntent.primary` by default; lower it on a screen that already has a primary button.

<a name="web"></a>
## Web

On the web the banner compares the build the page is running with the `build_number` in the `version.json` the server serves now. The package fetches that file from the page's own origin, next to `index.html`, not through the `Http` facade (so it carries no base url and no bearer token), with a cache buster and `no-store`. It polls every 15 minutes and on resume, which a browser reports when the tab comes back to the front.

A difference is not shown at once. The banner waits 60 seconds from the moment it first sees the new build (`MagicStarterAppUpdateBanner.revealDelay`), so a deploy that is still rolling out does not flash it at every customer. The action is "Reload", which reloads the page.

The check needs a build number on both sides, so it stays quiet when `version.json` is missing or carries no `build_number`. Two deploys with the same build number look identical to it. Flutter writes the number it was built with into `version.json`, so give each deploy its own:

```bash
flutter build web --release --build-number="$GITHUB_SHA"
```

The running build is read once, at boot (when `app_update` or `releases` is on), and kept for the life of the page: a later first read could already see the next deploy and report it as the one that is loaded. Serving the new bundle after "Reload" is up to your server and CDN; the package configures nothing there.

<a name="ios-and-android"></a>
## iOS and Android

On a phone the banner compares the installed build number with `meta.latest_build` from the feed (`ios` or `android`) and shows at once when the store build is higher. It checks on mount and on resume, at most once per 15 minutes; there is no periodic timer.

It only looks at release builds installed from the store: the App Store (installer `com.apple`) and Google Play (`com.android.vending`). TestFlight, the simulator, a debug build and a sideload stay quiet for the rest of the session, since a store build would not replace them.

"Update" opens the store page:

| Platform | Opens |
|:---------|:------|
| iOS | `https://apps.apple.com/app/id<app_store_id>` |
| Android | `https://play.google.com/store/apps/details?id=<package>` |

`MagicStarterAppBuild.storeUrl(info)` answers the same address for a screen of your own, and `null` where there is none: iOS without the App Store id, tvOS, the web and desktop.

iOS needs the App Store id, the same one the store review feature reads (the `store_review` feature itself can stay off):

```dart
'store_review': {
  'app_store_id': '1234567890',
},
```

Without it the iOS banner stays hidden and logs a warning. The banner also stays quiet until the backend publishes a release with a build number for the platform; a build that is not a plain number, on either side, is never counted as newer.

<a name="required-update"></a>
## Required Update

With `required_update` on, a store install whose build number is below `meta.minimum_build` of its platform is stopped at a full-screen view that asks for the update. It is separate from `app_update`: either works without the other, and with both on they share one feed read, never two.

The check runs at boot and on every resume, at most once per 15 minutes, or one minute after a read that failed. Boot does not wait for the answer, so on a slow connection the app can show its first page before the view replaces it.

The gate closes only on proof that the build is too old. None of these ever closes it:

- an installed build equal to or above the minimum, or a `null` minimum,
- an installed build equal to or above the feed's `latest_build`, since the store has nothing newer; when the minimum is above it, a warning is logged,
- a feed that cannot be read, or an installed build number that is not a plain number,
- a debug or profile build, TestFlight, the simulator or a sideload,
- the web, desktop and tvOS.

Set the minimum only to a build the store already serves. Above `latest_build` it still stops every older build, and with no `latest_build` for the platform it stops everyone below it, with nothing to update to.

> [!WARNING]
> Use the minimum for builds that truly cannot work, never to hurry people to a newer version. Behind the gate nothing of the app can be reached: not account deletion, not support, not sign out.

<a name="while-the-gate-is-closed"></a>
### While the Gate Is Closed

The view replaces the whole page stack at `MagicStarterConfig.requiredUpdateRoute()` (`/required-update`, set by `routes.required_update`). There is no page under it, so an iOS swipe does nothing and the Android back button leaves the app, never into a page. Every navigation is redirected to the view: `MagicRoute.to()`, a deep link and a tapped notification alike. The update banner stays silent.

The page that was open is remembered, and a link that arrives meanwhile takes its place. When a later read finds the build supported, because the minimum was lowered, the app continues there, or at the home route when there is none. A failed read changes nothing: the view stays.

> [!NOTE]
> The gate works through the router. A page whose `canDismiss` refuses to close holds the view back until it closes, and a dialog that code opens with a bare `showDialog()` while the view shows is drawn over it.

A global middleware of your own that redirects has to let the gate's page through. Otherwise the two send the app to each other until the router gives up. `EnsureAuthenticated` and `RedirectIfAuthenticated` already do:

```dart
@override
String? redirectTargetFor(Uri uri, String location) {
  if (MagicStarterConfig.isRequiredUpdateRoute(location)) return null;

  // your own redirect
}
```

<a name="replacing-the-required-update-view"></a>
### Replacing the Required-Update View

The default, `MagicStarterRequiredUpdateView`, sits in `layout.guest` and shows the reason, the installed and the minimum version and one button. When the store page does not open it says so and tells the person to open the store themselves. Without the App Store id an iOS build is stopped all the same, a warning is logged and the button gives that message, so set `store_review.app_store_id` before you turn the feature on.

Register your own under `app_update.required`; the builder gets a `MagicStarterRequiredUpdate`:

```dart
// In AppServiceProvider.boot()
MagicStarter.view.registerFor<MagicStarterRequiredUpdate>(
  'app_update.required',
  (required) => MyRequiredUpdateView(required: required),
);
```

| Member | Value |
|:-------|:------|
| `installedBuild`, `minimumBuild` | The two build numbers. |
| `installedVersion` | The installed version, or `null` when the platform reports none. |
| `minimumVersion` | The version of the minimum build, or `null` when no release in the feed carries it. |
| `storeUrl` | The store page, or `null` on iOS without the App Store id. |
| `openStore()` | Opens the store page and answers whether it opened. Show a message on `false`. |

A link from your view to a page of the app, such as account deletion, support or the settings with sign out, is redirected back to the view. To offer one of them, do it without an in-app route: open a web page or a mail address with `Launch`, or call the action from the view itself.

<a name="testing-the-gate-or-the-banner"></a>
### Testing an App With the Gate or the Banner

The gate and the banner keep listeners, notifiers and a 15 minute cooldown for as long as the app lives, so a widget test has to release them. A test that boots the starter with `required_update` on calls `MagicStarterRequiredUpdate.resetForTesting()`; a test that mounts the banner calls `MagicStarterAppUpdateBanner.resetForTesting()`; a test that does both calls both.

```dart
testWidgets('a build below the minimum stops at the update page', (tester) async {
  // Boot MagicStarterServiceProvider, pump the app and expect the update page.

  await tester.pumpWidget(const SizedBox());
  MagicStarterRequiredUpdate.resetForTesting();
});
```

Make the call the last step of the test body, after unmounting the app. A `tearDown` runs after Flutter has looked for pending timers, so the test has already failed on the cooldown by then, and so does an `addTearDown` before Flutter 3.50. With `LeakTesting.enable()` the calls also dispose the notifiers and the listener the gate and the banner created. The router and the auth guards of `magic` before 1.17.0 leave notifiers of their own, which the tracker still reports.

A reset tells no listener, and a read still under way stores nothing afterwards. A view or banner that is still mounted keeps what it drew, and a mounted banner still checks when the app resumes, so unmount first.

<a name="translations"></a>
## Translations

The copy lives under `magic_starter.releases.*`, `magic_starter.app_update.*`, `magic_starter.required_update.*`, `magic_starter.titles.changelog` and `magic_starter.titles.required_update`. `starter:publish --tag=lang` skips an `assets/lang/en.json` that already exists unless you pass `--force`, so an existing app merges the new keys by hand from `assets/stubs/install/en.stub`. A missing key shows as the key itself.

<a name="gotchas"></a>
## Gotchas

| Mistake | Fix |
|:--------|:----|
| Enabling `releases` on the client only | The backend answers 404 until its own `releases` feature is on, and the page shows its error state. |
| Expecting the web banner to read the backend | It compares the bundle's build number with `version.json`; only the store banner reads `GET releases`. |
| Building every web deploy with the same build number | The banner cannot tell them apart. Pass a distinct `--build-number`. |
| Expecting the iOS banner without an App Store id | Set `magic_starter.store_review.app_store_id`; without it the banner stays hidden and logs a warning. |
| Testing the store banner or the required-update view from a debug build, TestFlight or a sideload | Only a release build installed from the App Store or Google Play checks. |
| Registering `app_update.banner` or `app_update.required` without the type argument | The builder's parameter is `dynamic`. Name the type: `registerFor<MagicStarterUpdateOffer>(...)`. |
| Using the banner in a custom layout | The shipped layout mounts it; a host layout places `MagicStarterAppUpdateBanner` itself. |

<a name="related-documentation"></a>
## Related Documentation

- [Profile](./profile.md): the settings hub that carries the What's new row.
- [Support](./support.md): the conversation client info that shares the build caption.
- [Views and Layouts](./views-and-layouts.md): the view registry and the app shell that mounts the banner.
- [Configuration](../getting-started/configuration.md): the feature flags and the `store_review` keys.
