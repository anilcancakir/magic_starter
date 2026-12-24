import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../models/magic_starter_update_offer.dart';
import '../../support/app_build.dart';
import '../../support/store_release_check.dart';
import '../../support/web_deploy.dart';
import '../components/update_banner/update_banner.dart';

/// Tells the customer, without interrupting them, that a newer build of the app
/// is available, and offers to load it or to be reminded with the next one.
///
/// ## Where it looks
///
/// - **Web**: compares the running bundle's build number with the one the
///   server's `version.json` carries now. A difference is revealed
///   [revealDelay] after it is first seen, so a deploy still rolling out does
///   not flash the banner; the action reloads the page.
/// - **iOS and Android release builds installed from the store**: compares the
///   installed build number with the backend's latest store build
///   (`GET releases`), and shows at once; the action opens the store listing.
///   iOS needs [MagicStarterConfig.storeReviewAppStoreId] for that link and
///   stays hidden without it.
/// - **Anything else** (desktop, tvOS, debug and profile builds, TestFlight,
///   sideloads, the feature off): renders nothing and starts nothing.
///
/// It checks once after mounting, on every resume at most once per
/// [checkInterval], and on the web also every [checkInterval]. "Later" stores
/// the offered build under [dismissedBuildKey], so the banner returns only for
/// a newer build. It never reloads on its own and never opens a dialog.
///
/// With `magic_starter.features.required_update` on, a build below the
/// backend's minimum gets no offer: the required-update view asks instead.
///
/// ## Drawing the offer
///
/// The offer is an [MSUpdateBanner] unless the host registers a view of its
/// own under [viewKey]; that one receives a [MagicStarterUpdateOffer] with the
/// versions and both callbacks. When the offer shows is decided here either
/// way.
///
/// ## Session memory
///
/// What the banner has learned lives for the app session, not for one mounted
/// banner: the check cooldown, the build on offer and a reveal still counting
/// down survive a remount (a layout swapping its body under hidden chrome, a
/// host rebuilding its layout). A remount shows an offered build at once,
/// restarts an unfinished reveal delay and checks only when the cooldown has
/// run out, so a remount never adds a request.
///
/// ## Failure mode
///
/// A check that cannot read a build (no network, a backend refusal, an
/// unreadable store) logs a warning and leaves the banner as it was; nothing
/// reaches the widget tree.
class MagicStarterAppUpdateBanner extends StatefulWidget {
  /// Creates a [MagicStarterAppUpdateBanner].
  const MagicStarterAppUpdateBanner({super.key});

  /// The `MagicStarter.view` key a host registers to draw the offer itself.
  static const String viewKey = 'app_update.banner';

  /// The least time between two checks, and the web's polling period.
  static const Duration checkInterval = StoreReleaseCheck.interval;

  /// How long a newly deployed web build waits before it is revealed.
  static const Duration revealDelay = Duration(seconds: 60);

  /// The [Vault] key the build dismissed with "Later" is stored under.
  static const String dismissedBuildKey =
      'magic_starter.app_update.dismissed_build';

  /// Stands in for [fetchDeployedBuildNumber] in a test.
  @visibleForTesting
  static Future<String?> Function()? debugFetchDeployedBuild;

  /// Stands in for [reloadPage] in a test.
  @visibleForTesting
  static VoidCallback? debugReloadPage;

  /// Stands in for [Launch.url] in a test.
  @visibleForTesting
  static Future<bool> Function(String url)? debugLaunchUrl;

  /// Runs for [checkInterval] after a web check starts; a resume or a mount
  /// while it runs is not due. A timer rather than a clock reading, so the
  /// interval follows the same time source as every other timer here. Shared by
  /// every banner and never cancelled by one being disposed. The store check
  /// has its own in [StoreReleaseCheck].
  static Timer? _cooldown;

  /// The web build a reveal is counting down for, or was revealed for: a
  /// later check that sees it again neither restarts nor repeats the delay.
  static String? _announcedBuild;

  /// Whether the reveal of [_announcedBuild] has yet to fire. The countdown
  /// itself belongs to a mounted banner; the next one restarts it.
  static bool _revealPending = false;

  /// Holds [_visible] once something has read it.
  static ValueNotifier<({String build, String? version})?>? _offer;

  /// The build the banner is offering and its version when known, or `null`
  /// while it is hidden.
  static ValueNotifier<({String build, String? version})?> get _visible =>
      _offer ??= ValueNotifier<({String build, String? version})?>(null);

  /// The version that is running, once a check has read it.
  static String? _installedVersion;

  /// The build declined this session, which holds even when storing it failed.
  static String? _declinedBuild;

  /// Where "Update" goes on a store install.
  static String? _storeUrl;

  /// Whether this mobile install was found unable to take a store update (a
  /// sideload, TestFlight, a missing App Store id): no banner checks again
  /// for the rest of the session.
  static bool _storeInert = false;

  /// Clears every test seam and the session memory, cancels both cooldowns and
  /// disposes the notifiers, which the next banner creates again. A check still
  /// under way stores nothing. Call it at the end of the test body, after
  /// unmounting: before Flutter 3.50 `addTearDown` runs after the test has
  /// failed on a pending cooldown.
  @visibleForTesting
  static void resetForTesting() {
    debugFetchDeployedBuild = null;
    debugReloadPage = null;
    debugLaunchUrl = null;

    _cooldown?.cancel();
    _cooldown = null;
    _announcedBuild = null;
    _revealPending = false;
    _offer?.dispose();
    _offer = null;
    _installedVersion = null;
    _declinedBuild = null;
    _storeUrl = null;
    _storeInert = false;
    StoreReleaseCheck.resetForTesting();
  }

  @override
  State<MagicStarterAppUpdateBanner> createState() =>
      _MagicStarterAppUpdateBannerState();
}

/// Where a mounted banner looks for a newer build.
enum _Mode { inert, web, mobile }

class _MagicStarterAppUpdateBannerState
    extends State<MagicStarterAppUpdateBanner> {
  _Mode _mode = _Mode.inert;
  AppLifecycleListener? _lifecycle;
  Timer? _poll;
  Timer? _reveal;
  bool _checking = false;

  /// The store check's notifier this banner subscribed to.
  ValueNotifier<StoreReleaseReading?>? _reading;

  @override
  void initState() {
    super.initState();

    // 1. Decide whether this run can be offered a build at all.
    _mode = _pickMode();
    if (_mode == _Mode.inert) return;

    _lifecycle = AppLifecycleListener(onResume: _checkIfDue);
    if (_mode == _Mode.web) {
      _poll = Timer.periodic(
        MagicStarterAppUpdateBanner.checkInterval,
        (_) => _check(),
      );
    } else {
      _reading = StoreReleaseCheck.reading..addListener(_check);
    }

    // 2. Finish a reveal an earlier banner was counting down for.
    final String? announced = MagicStarterAppUpdateBanner._announcedBuild;
    if (MagicStarterAppUpdateBanner._revealPending && announced != null) {
      _scheduleReveal(announced);
    }

    // 3. Check now only when the session has not checked recently.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkIfDue();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _reveal?.cancel();
    _lifecycle?.dispose();
    _reading?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == _Mode.inert) return const SizedBox.shrink();

    return ValueListenableBuilder<({String build, String? version})?>(
      valueListenable: MagicStarterAppUpdateBanner._visible,
      builder: (context, visible, _) {
        if (visible == null) return const SizedBox.shrink();

        final bool web = _mode == _Mode.web;
        final offer = MagicStarterUpdateOffer(
          version: visible.version,
          installed: MagicStarterAppUpdateBanner._installedVersion,
          reloads: web,
          update: web ? _reload : _openStore,
          later: () => _dismiss(visible.build),
        );

        return MagicStarter.view.has(MagicStarterAppUpdateBanner.viewKey)
            ? MagicStarter.view.makeFor(
                MagicStarterAppUpdateBanner.viewKey,
                offer,
              )
            : _buildDefault(offer);
      },
    );
  }

  Widget _buildDefault(MagicStarterUpdateOffer offer) {
    return MSUpdateBanner(
      message: trans(
        offer.reloads
            ? 'magic_starter.app_update.message_web'
            : 'magic_starter.app_update.message_store',
      ),
      actionLabel: trans(
        offer.reloads
            ? 'magic_starter.app_update.reload'
            : 'magic_starter.app_update.update',
      ),
      onAction: offer.update,
      dismissLabel: trans('magic_starter.app_update.later'),
      onDismiss: offer.later,
    );
  }

  /// Web on the web; a store check only where [StoreReleaseCheck] can run, and
  /// only until the session has found the install unable to take a store
  /// update.
  static _Mode _pickMode() {
    if (!MagicStarterConfig.hasAppUpdateFeatures()) return _Mode.inert;
    if (MagicPlatform.isTvOS) return _Mode.inert;
    if (MagicStarterAppBuild.isWeb) return _Mode.web;

    return StoreReleaseCheck.isSupported &&
            !MagicStarterAppUpdateBanner._storeInert
        ? _Mode.mobile
        : _Mode.inert;
  }

  /// Checks unless the web's cooldown runs. The store check is never held
  /// back here: [StoreReleaseCheck] spaces its own requests, and a read
  /// another asker made is one this banner has yet to look at.
  void _checkIfDue() {
    if (MagicStarterAppUpdateBanner._cooldown?.isActive ?? false) return;

    _check();
  }

  Future<void> _check() async {
    if (_mode == _Mode.inert || _checking) return;

    _checking = true;
    final ValueNotifier<({String build, String? version})?> session =
        MagicStarterAppUpdateBanner._visible;
    // A test's reset replaces the notifier; what was read before it says
    // nothing about the session that follows.
    bool isOver() => !identical(session, MagicStarterAppUpdateBanner._offer);
    try {
      if (_mode == _Mode.web) {
        MagicStarterAppUpdateBanner._cooldown?.cancel();
        MagicStarterAppUpdateBanner._cooldown = Timer(
          MagicStarterAppUpdateBanner.checkInterval,
          () {},
        );
        await _checkWeb(isOver);
      } else {
        await _checkStore(isOver);
      }
    } catch (error, stackTrace) {
      Log.warning(
        '[MagicStarterAppUpdateBanner] check failed: $error\n$stackTrace',
      );
    } finally {
      _checking = false;
    }
  }

  Future<void> _checkWeb(bool Function() isOver) async {
    // 1. Both sides must name a build; an empty one is never a difference.
    final PackageInfo? info = await MagicStarterAppBuild.info();
    if (isOver()) return;
    _rememberInstalled(info);
    final String running = info?.buildNumber ?? '';
    final String deployed =
        await (MagicStarterAppUpdateBanner.debugFetchDeployedBuild ??
            fetchDeployedBuildNumber)() ??
        '';
    if (isOver() || running.isEmpty || deployed.isEmpty) return;

    // 2. A rollback to the running build leaves nothing newer to offer.
    if (running == deployed) {
      _withdraw();
      return;
    }

    // 3. A build already announced keeps its first reveal; one whose
    //    countdown ended with an earlier banner starts it again here.
    if (deployed == MagicStarterAppUpdateBanner._announcedBuild) {
      if (MagicStarterAppUpdateBanner._revealPending && _reveal == null) {
        _scheduleReveal(deployed);
      }
      return;
    }
    if (await _isDeclined(deployed) || isOver()) return;

    // 4. Wait out a rollout before bothering anyone.
    MagicStarterAppUpdateBanner._announcedBuild = deployed;
    MagicStarterAppUpdateBanner._revealPending = true;
    _scheduleReveal(deployed);
  }

  /// Reveals [build] after [MagicStarterAppUpdateBanner.revealDelay]. The
  /// timer belongs to this banner; a disposed one leaves the reveal pending
  /// for the next.
  void _scheduleReveal(String build) {
    if (!mounted) return;

    _reveal?.cancel();
    _reveal = Timer(MagicStarterAppUpdateBanner.revealDelay, () {
      _reveal = null;
      MagicStarterAppUpdateBanner._revealPending = false;
      // Null only after a test's reset, which this banner outlived.
      MagicStarterAppUpdateBanner._offer?.value = (build: build, version: null);
    });
  }

  /// Drops the announced build, a reveal counting down for it and a banner
  /// offering it.
  void _withdraw() {
    _reveal?.cancel();
    _reveal = null;
    MagicStarterAppUpdateBanner._announcedBuild = null;
    MagicStarterAppUpdateBanner._revealPending = false;
    MagicStarterAppUpdateBanner._visible.value = null;
  }

  Future<void> _checkStore(bool Function() isOver) async {
    // 1. Only a store install can be replaced by the store's build; anything
    //    else stays quiet for the rest of the session.
    final PackageInfo? info = await MagicStarterAppBuild.info();
    if (isOver()) return;
    if (info == null || !MagicStarterAppBuild.isStoreInstall(info)) {
      _goInert();
      return;
    }

    // 2. iOS cannot link to its listing without the App Store id.
    final String? storeUrl = MagicStarterAppBuild.storeUrl(info);
    if (storeUrl == null) {
      Log.warning(
        '[MagicStarterAppUpdateBanner] magic_starter.store_review.app_store_id '
        'is not set; the iOS update banner stays hidden.',
      );
      _goInert();
      return;
    }

    // 3. Compare build numbers; an unknown side is never "newer".
    await StoreReleaseCheck.runIfDue();
    final StoreReleaseReading? reading = _reading?.value;
    if (isOver() || reading == null) return;
    if (MagicStarterConfig.hasRequiredUpdateFeatures() && reading.mustUpdate) {
      MagicStarterAppUpdateBanner._visible.value = null;
      return;
    }

    final int? latest = reading.latestBuild;
    if (latest == null) return;
    if (latest <= reading.installedBuild) return;

    final String build = '$latest';
    if (await _isDeclined(build) || isOver()) return;

    _rememberInstalled(info);
    MagicStarterAppUpdateBanner._storeUrl = storeUrl;
    MagicStarterAppUpdateBanner._visible.value = (
      build: build,
      version: reading.versionOf(latest),
    );
  }

  void _rememberInstalled(PackageInfo? info) {
    final String version = info?.version ?? '';
    MagicStarterAppUpdateBanner._installedVersion = version.isEmpty
        ? null
        : version;
  }

  void _goInert() {
    MagicStarterAppUpdateBanner._storeInert = true;
    _mode = _Mode.inert;
  }

  Future<bool> _isDeclined(String build) async {
    final String? stored = await Vault.get(
      MagicStarterAppUpdateBanner.dismissedBuildKey,
    );

    return build == stored ||
        build == MagicStarterAppUpdateBanner._declinedBuild;
  }

  void _reload() {
    (MagicStarterAppUpdateBanner.debugReloadPage ?? reloadPage)();
  }

  Future<void> _openStore() async {
    final String? url = MagicStarterAppUpdateBanner._storeUrl;
    if (url == null) return;

    final bool opened =
        await (MagicStarterAppUpdateBanner.debugLaunchUrl ?? Launch.url)(url);
    if (!opened) {
      Log.warning('[MagicStarterAppUpdateBanner] could not open $url');
    }
  }

  /// Hides the banner, then remembers [build] as declined, so only a newer one
  /// brings it back. Hidden first, so a remount during the write does not
  /// offer it again; a failed write still keeps it hidden for this session.
  Future<void> _dismiss(String build) async {
    MagicStarterAppUpdateBanner._declinedBuild = build;
    MagicStarterAppUpdateBanner._visible.value = null;

    try {
      await Vault.put(MagicStarterAppUpdateBanner.dismissedBuildKey, build);
    } catch (error) {
      Log.warning('[MagicStarterAppUpdateBanner] dismissal not stored: $error');
    }
  }
}
