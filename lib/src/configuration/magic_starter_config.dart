import 'package:magic/magic.dart';

/// Which kind of subject a store purchase is billed to
/// (`magic_starter.billing.billable`).
///
/// Mirrors magic-starter-laravel's `billable` key, and the two have to agree:
/// the store rail's App User ID is what the vendor's webhook attributes a
/// purchase to, and the backend resolves that id as a user or as a team by
/// this same setting.
enum MagicStarterBillable {
  /// The signed-in user pays; the store rail is identified as `Auth.id()`.
  user,

  /// The active team pays; the store rail is identified as the team id.
  team,
}

/// Feature toggle helper for Magic Starter.
///
/// All opt-in features default to `false` — matching the Laravel backend
/// where the `features` array is empty by default. Each feature must be
/// explicitly enabled in the host app's `magic_starter` config.
class MagicStarterConfig {
  MagicStarterConfig._();

  static const bool _defaultTeams = false;
  static const bool _defaultProfilePhotos = false;
  static const bool _defaultRegistration = false;
  static const bool _defaultSocialLogin = false;
  static const bool _defaultTwoFactor = false;
  static const bool _defaultSessions = false;
  static const bool _defaultExtendedProfile = false;
  static const bool _defaultNotifications = false;
  static const bool _defaultGuestAuth = false;
  static const bool _defaultPhoneOtp = false;
  static const bool _defaultEmailOtp = false;
  static const bool _defaultNewsletter = false;
  static const bool _defaultAnalytics = false;
  static const bool _defaultEmailVerification = false;
  static const bool _defaultTimezones = false;
  static const bool _defaultBilling = false;
  static const bool _defaultSupport = false;
  static const bool _defaultSupportCsat = false;
  static const bool _defaultSupportFeedback = false;
  static const bool _defaultSupportAttachments = false;
  static const bool _defaultSupportClientContext = false;
  static const bool _defaultSupportChat = false;
  static const bool _defaultStoreReview = false;
  static const bool _defaultReleases = false;
  static const bool _defaultAppUpdate = false;
  static const bool _defaultRequiredUpdate = false;
  static const bool _defaultHandoff = false;
  static const bool _defaultDeviceCode = false;
  static const bool _defaultDeviceCodeSignedIn = false;
  static const bool _defaultClientContextHeaders = false;
  static const bool _defaultRemoteConfig = false;
  static const bool _defaultSuspensions = false;
  static const bool _defaultEmailIdentity = true;
  static const bool _defaultPhoneIdentity = false;

  static const String _defaultLocale = 'en';
  static const String _defaultTimezone = 'UTC';
  static const bool _defaultApplyUserLocale = true;
  static const bool _defaultAllowImmediateDeletion = true;

  /// What a push external id is prefixed with before the user's own id.
  ///
  /// `user_` because that is what the Laravel counterpart's `HasNotifications`
  /// composes when it routes a notification (`routeNotificationForOneSignal`
  /// returns `user_<id>`), and the two have to agree exactly or the server
  /// addresses an id no device carries. It is a config key rather than a
  /// constant because an app can serve more than one kind of subject on one
  /// OneSignal app, and OneSignal rejects a bare numeric id outright.
  static const String _defaultPushExternalIdPrefix = 'user_';

  static const List<String> _defaultSupportedLocales = ['en', 'tr'];

  static const List<String> _defaultSupportTopics = [
    'billing',
    'technical',
    'account',
    'sales',
    'other',
  ];

  static const int _defaultSupportMessageMaxLength = 2000;

  static const int _defaultSupportAttachmentMaxFiles = 3;
  static const int _defaultSupportAttachmentMaxBytes = 5 * 1024 * 1024;
  static const List<String> _defaultSupportAttachmentExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'pdf',
  ];

  /// Laravel's `auth.passwords.users.expire`, the lifetime of a reset token.
  static const int _defaultPasswordResetLinkExpiresMinutes = 60;

  /// Laravel's `auth.passwords.users.throttle`: inside it the password broker
  /// sends no second link, and magic-starter-laravel still answers 200.
  static const int _defaultPasswordResetResendSeconds = 60;

  /// The backend sends one verification mail a minute to an account.
  static const int _defaultVerificationResendSeconds = 60;

  /// The backend's `magic-starter.otp.resend_seconds`.
  static const int _defaultOtpResendSeconds = 30;

  static const int _defaultRemoteConfigIntervalMinutes = 5;

  /// The backend's `magic-starter.device_code.user_code`.
  static const String _defaultDeviceCodeAlphabet = 'BCDFGHJKLMNPQRSTVWXZ';
  static const int _defaultDeviceCodeLength = 8;
  static const int _defaultDeviceCodeGroup = 4;

  static const int _defaultStoreReviewMinAccountDays = 7;
  static const int _defaultStoreReviewIntervalDays = 120;

  static const String _defaultHomeRoute = '/';
  static const String _defaultLoginRoute = '/auth/login';

  static const String _defaultAuthPrefix = '/auth';
  static const String _defaultTeamsPrefix = '/teams';
  static const String _defaultProfilePrefix = '/settings';
  static const String _defaultNotificationsPrefix = '/notifications';
  static const String _defaultSupportPrefix = '/support';
  static const String _defaultBillingRoute = '/teams/billing';
  static const String _defaultRequiredUpdateRoute = '/required-update';
  static const String _defaultSuspendedRoute = '/suspended';

  // -- HTTP Configuration --
  static const int _defaultRequestTimeoutSeconds = 30;
  static const int _defaultMaxRetries = 3;

  /// Returns whether timezone list features are enabled.
  /// Returns whether timezone selection should be shown.
  /// True when either the dedicated timezones feature or
  /// the extended-profile feature (which includes timezone) is enabled.
  static bool hasTimezoneOrExtendedProfileFeatures() {
    return hasTimezoneFeatures() || hasExtendedProfileFeatures();
  }

  static bool hasTimezoneFeatures() {
    return Config.get<bool>(
          'magic_starter.features.timezones',
          _defaultTimezones,
        ) ??
        _defaultTimezones;
  }

  /// Returns whether team-related starter features are enabled.
  static bool hasTeamFeatures() {
    return Config.get<bool>('magic_starter.features.teams', _defaultTeams) ??
        _defaultTeams;
  }

  /// Returns whether profile photo starter features are enabled.
  static bool hasProfilePhotoFeatures() {
    return Config.get<bool>(
          'magic_starter.features.profile_photos',
          _defaultProfilePhotos,
        ) ??
        _defaultProfilePhotos;
  }

  /// Returns whether registration starter features are enabled.
  static bool hasRegistrationFeatures() {
    return Config.get<bool>(
          'magic_starter.features.registration',
          _defaultRegistration,
        ) ??
        _defaultRegistration;
  }

  /// Returns whether social login starter features are enabled.
  static bool hasSocialLoginFeatures() {
    return Config.get<bool>(
          'magic_starter.features.social_login',
          _defaultSocialLogin,
        ) ??
        _defaultSocialLogin;
  }

  /// Returns whether two-factor authentication starter features are enabled.
  static bool hasTwoFactorFeatures() {
    return Config.get<bool>(
          'magic_starter.features.two_factor',
          _defaultTwoFactor,
        ) ??
        _defaultTwoFactor;
  }

  /// Returns whether the two-factor challenge page exists
  /// (`magic_starter.features.two_factor_challenge`).
  ///
  /// Unset or null follows [hasTwoFactorFeatures], which also shows the
  /// settings row. An app whose staff use a second factor, and which does not
  /// offer it to its users, turns this on alone.
  static bool hasTwoFactorChallengeFeatures() {
    return Config.get<bool>('magic_starter.features.two_factor_challenge') ??
        hasTwoFactorFeatures();
  }

  /// Returns whether sessions management starter features are enabled.
  static bool hasSessionsFeatures() {
    return Config.get<bool>(
          'magic_starter.features.sessions',
          _defaultSessions,
        ) ??
        _defaultSessions;
  }

  /// Returns whether extended profile fields (phone, timezone, language) are enabled.
  static bool hasExtendedProfileFeatures() {
    return Config.get<bool>(
          'magic_starter.features.extended_profile',
          _defaultExtendedProfile,
        ) ??
        _defaultExtendedProfile;
  }

  /// Returns whether notification starter features are enabled.
  static bool hasNotificationFeatures() {
    return Config.get<bool>(
          'magic_starter.features.notifications',
          _defaultNotifications,
        ) ??
        _defaultNotifications;
  }

  /// Returns whether guest authentication starter features are enabled.
  static bool hasGuestAuthFeatures() {
    return Config.get<bool>(
          'magic_starter.features.guest_auth',
          _defaultGuestAuth,
        ) ??
        _defaultGuestAuth;
  }

  /// Returns whether phone OTP starter features are enabled.
  static bool hasPhoneOtpFeatures() {
    return Config.get<bool>(
          'magic_starter.features.phone_otp',
          _defaultPhoneOtp,
        ) ??
        _defaultPhoneOtp;
  }

  /// Returns whether email one-time code starter features are enabled.
  static bool hasEmailOtpFeatures() {
    return Config.get<bool>(
          'magic_starter.features.email_otp',
          _defaultEmailOtp,
        ) ??
        _defaultEmailOtp;
  }

  /// Returns whether newsletter starter features are enabled.
  static bool hasNewsletterFeatures() {
    return Config.get<bool>(
          'magic_starter.features.newsletter',
          _defaultNewsletter,
        ) ??
        _defaultNewsletter;
  }

  /// Returns whether the account-level analytics opt-out is enabled: the
  /// "Share usage data" switch on the Email & privacy page, and applying the
  /// account's choice through the host's `applyAnalyticsOptOut` hook, which
  /// `MagicStarterServiceProvider.boot()` requires while this is on.
  static bool hasAnalyticsFeatures() {
    return Config.get<bool>(
          'magic_starter.features.analytics',
          _defaultAnalytics,
        ) ??
        _defaultAnalytics;
  }

  /// Returns whether email verification starter features are enabled.
  static bool hasEmailVerificationFeatures() {
    return Config.get<bool>(
          'magic_starter.features.email_verification',
          _defaultEmailVerification,
        ) ??
        _defaultEmailVerification;
  }

  /// Returns whether billing starter features are enabled.
  static bool hasBillingFeatures() {
    return Config.get<bool>(
          'magic_starter.features.billing',
          _defaultBilling,
        ) ??
        _defaultBilling;
  }

  /// Returns whether the support desk starter features are enabled.
  static bool hasSupportFeatures() {
    return Config.get<bool>(
          'magic_starter.features.support',
          _defaultSupport,
        ) ??
        _defaultSupport;
  }

  /// Returns whether the thumbs rating of a resolved conversation is enabled
  /// (`magic_starter.features.support_csat`). Needs [hasSupportFeatures].
  static bool hasSupportCsatFeatures() {
    return Config.get<bool>(
          'magic_starter.features.support_csat',
          _defaultSupportCsat,
        ) ??
        _defaultSupportCsat;
  }

  /// Returns whether the occasional 0-10 feedback card is enabled
  /// (`magic_starter.features.support_feedback`).
  static bool hasSupportFeedbackFeatures() {
    return Config.get<bool>(
          'magic_starter.features.support_feedback',
          _defaultSupportFeedback,
        ) ??
        _defaultSupportFeedback;
  }

  /// Returns whether support messages can carry image and PDF attachments
  /// (`magic_starter.features.support_attachments`).
  static bool hasSupportAttachmentsFeatures() {
    return Config.get<bool>(
          'magic_starter.features.support_attachments',
          _defaultSupportAttachments,
        ) ??
        _defaultSupportAttachments;
  }

  /// Returns whether a new conversation carries the client context: app and
  /// build version, platform, OS, locale and timezone
  /// (`magic_starter.features.support_client_context`). Needs
  /// [hasSupportFeatures].
  static bool hasSupportClientContextFeatures() {
    return Config.get<bool>(
          'magic_starter.features.support_client_context',
          _defaultSupportClientContext,
        ) ??
        _defaultSupportClientContext;
  }

  /// Returns whether the support chat launcher and its floating panel are
  /// enabled (`magic_starter.features.support_chat`). Needs
  /// [hasSupportFeatures]: false whenever the support desk itself is off.
  static bool hasSupportChatFeatures() {
    if (!hasSupportFeatures()) return false;

    return Config.get<bool>(
          'magic_starter.features.support_chat',
          _defaultSupportChat,
        ) ??
        _defaultSupportChat;
  }

  /// Returns whether the native store review prompt is enabled
  /// (`magic_starter.features.store_review`).
  static bool hasStoreReviewFeatures() {
    return Config.get<bool>(
          'magic_starter.features.store_review',
          _defaultStoreReview,
        ) ??
        _defaultStoreReview;
  }

  /// Returns whether the changelog page, its settings hub row and the app
  /// version caption are enabled (`magic_starter.features.releases`).
  static bool hasReleasesFeatures() {
    return Config.get<bool>(
          'magic_starter.features.releases',
          _defaultReleases,
        ) ??
        _defaultReleases;
  }

  /// Returns whether the app update banner is enabled
  /// (`magic_starter.features.app_update`).
  static bool hasAppUpdateFeatures() {
    return Config.get<bool>(
          'magic_starter.features.app_update',
          _defaultAppUpdate,
        ) ??
        _defaultAppUpdate;
  }

  /// Returns whether a store build below the backend's minimum is stopped at
  /// the required-update view (`magic_starter.features.required_update`).
  static bool hasRequiredUpdateFeatures() {
    return Config.get<bool>(
          'magic_starter.features.required_update',
          _defaultRequiredUpdate,
        ) ??
        _defaultRequiredUpdate;
  }

  /// Returns whether an account the server suspended is stopped at the
  /// suspended view (`magic_starter.features.suspensions`).
  static bool hasSuspensionFeatures() {
    return Config.get<bool>(
          'magic_starter.features.suspensions',
          _defaultSuspensions,
        ) ??
        _defaultSuspensions;
  }

  /// Returns whether the sign-in handoff page (`/auth/handoff`) is enabled
  /// (`magic_starter.features.handoff`).
  static bool hasHandoffFeatures() {
    return Config.get<bool>(
          'magic_starter.features.handoff',
          _defaultHandoff,
        ) ??
        _defaultHandoff;
  }

  /// Returns whether the device-code sign-in page (`/auth/device`) is enabled
  /// (`magic_starter.features.device_code`).
  static bool hasDeviceCodeFeatures() {
    return Config.get<bool>(
          'magic_starter.features.device_code',
          _defaultDeviceCode,
        ) ??
        _defaultDeviceCode;
  }

  /// Returns whether an approved device-code sign-in holds its session in a
  /// "Signed in as" state until the viewer continues, instead of concluding it
  /// at once (`magic_starter.features.device_code_signed_in`).
  ///
  /// A flow behaviour, so it lives here and not in `MagicStarterDeviceTheme`,
  /// which a later `useTheme()` replaces.
  static bool hasDeviceCodeSignedInFeatures() {
    return Config.get<bool>(
          'magic_starter.features.device_code_signed_in',
          _defaultDeviceCodeSignedIn,
        ) ??
        _defaultDeviceCodeSignedIn;
  }

  /// Returns whether every request through the `Http` facade names the
  /// platform and the build in `X-Client-Platform` and `X-Client-Build`
  /// (`magic_starter.features.client_context_headers`, default `false`; the
  /// config the package writes for a new app turns it on). A request the
  /// starter sends without the app's interceptors names neither.
  ///
  /// A switch limited to a platform or a range of builds only reaches an app
  /// that sends them. A cross-origin backend that lists its allowed headers one
  /// by one has to list both, or the browser refuses the request.
  static bool hasClientContextHeadersFeatures() {
    return Config.get<bool>(
          'magic_starter.features.client_context_headers',
          _defaultClientContextHeaders,
        ) ??
        _defaultClientContextHeaders;
  }

  /// Returns whether the app reads the backend's remote switches and
  /// announcements (`magic_starter.features.remote_config`).
  static bool hasRemoteConfigFeatures() {
    return Config.get<bool>(
          'magic_starter.features.remote_config',
          _defaultRemoteConfig,
        ) ??
        _defaultRemoteConfig;
  }

  /// Returns the fewest minutes between two reads of the switches and the
  /// announcements on a resume (`magic_starter.remote_config.interval_minutes`).
  /// A failed read is tried again after a minute when that is shorter.
  static int remoteConfigIntervalMinutes() {
    return Config.get<int>(
          'magic_starter.remote_config.interval_minutes',
          _defaultRemoteConfigIntervalMinutes,
        ) ??
        _defaultRemoteConfigIntervalMinutes;
  }

  /// Returns how many files one support message can carry
  /// (`magic_starter.support.attachments.max_files`).
  ///
  /// The backend enforces its own limit; this one stops a pick the backend
  /// would refuse before it is uploaded, so a host that changes one changes the
  /// other.
  static int supportAttachmentMaxFiles() {
    return Config.get<int>(
          'magic_starter.support.attachments.max_files',
          _defaultSupportAttachmentMaxFiles,
        ) ??
        _defaultSupportAttachmentMaxFiles;
  }

  /// Returns the largest attachment in bytes
  /// (`magic_starter.support.attachments.max_bytes`). Same pairing with the
  /// backend as [supportAttachmentMaxFiles].
  static int supportAttachmentMaxBytes() {
    return Config.get<int>(
          'magic_starter.support.attachments.max_bytes',
          _defaultSupportAttachmentMaxBytes,
        ) ??
        _defaultSupportAttachmentMaxBytes;
  }

  /// Returns the attachment extensions the picker offers, lowercase and
  /// without a dot (`magic_starter.support.attachments.extensions`). Same
  /// pairing with the backend as [supportAttachmentMaxFiles].
  static List<String> supportAttachmentExtensions() {
    return Config.get<List<String>>(
          'magic_starter.support.attachments.extensions',
          _defaultSupportAttachmentExtensions,
        ) ??
        _defaultSupportAttachmentExtensions;
  }

  /// Returns the App Store id the "Rate us" action opens
  /// (`magic_starter.store_review.app_store_id`), or `null` when unset.
  ///
  /// Carries no default: an id cannot be guessed, and iOS needs one for the
  /// store listing while Android resolves it from the package name.
  static String? storeReviewAppStoreId() {
    final Object? id = Config.get<Object>(
      'magic_starter.store_review.app_store_id',
    );
    final String value = id?.toString().trim() ?? '';

    return value.isEmpty ? null : value;
  }

  /// Returns how old an account must be before the store review prompt can
  /// show (`magic_starter.store_review.min_account_days`).
  static int storeReviewMinAccountDays() {
    return Config.get<int>(
          'magic_starter.store_review.min_account_days',
          _defaultStoreReviewMinAccountDays,
        ) ??
        _defaultStoreReviewMinAccountDays;
  }

  /// Returns the fewest days between two store review prompts
  /// (`magic_starter.store_review.interval_days`).
  static int storeReviewIntervalDays() {
    return Config.get<int>(
          'magic_starter.store_review.interval_days',
          _defaultStoreReviewIntervalDays,
        ) ??
        _defaultStoreReviewIntervalDays;
  }

  /// Returns the topics a customer can open a support conversation under
  /// (`magic_starter.support.topics`).
  ///
  /// The keys are wire values the backend validates against its own topic list,
  /// so a key added here has to exist there as well.
  static List<String> supportTopics() {
    return Config.get<List<String>>(
          'magic_starter.support.topics',
          _defaultSupportTopics,
        ) ??
        _defaultSupportTopics;
  }

  /// Returns the longest message the support composer counts against
  /// (`magic_starter.support.message_max_length`).
  ///
  /// Display only: the backend's own `support.message_max_length` is what
  /// refuses a longer message, so a host that changes one changes the other.
  static int supportMessageMaxLength() {
    return Config.get<int>(
          'magic_starter.support.message_max_length',
          _defaultSupportMessageMaxLength,
        ) ??
        _defaultSupportMessageMaxLength;
  }

  /// Returns how many minutes a password reset link stays valid, as the sent
  /// page states it (`magic_starter.password_reset.link_expires_minutes`).
  ///
  /// Display only: the backend's `auth.passwords.users.expire` is what expires
  /// the token, so a host that changes one changes the other.
  static int passwordResetLinkExpiresMinutes() {
    return Config.get<int>(
          'magic_starter.password_reset.link_expires_minutes',
          _defaultPasswordResetLinkExpiresMinutes,
        ) ??
        _defaultPasswordResetLinkExpiresMinutes;
  }

  /// Returns how many seconds the sent page holds "Resend" back after a link
  /// went out (`magic_starter.password_reset.resend_seconds`).
  ///
  /// Matches the backend's `auth.passwords.users.throttle`: a request inside
  /// that window is answered 200 and sends nothing, so a shorter wait here
  /// would show a resend that never arrives.
  static int passwordResetResendSeconds() {
    return Config.get<int>(
          'magic_starter.password_reset.resend_seconds',
          _defaultPasswordResetResendSeconds,
        ) ??
        _defaultPasswordResetResendSeconds;
  }

  /// Returns how many seconds the notice page holds "Send the email again"
  /// back after a verification mail
  /// (`magic_starter.email_verification.resend_seconds`), unless the server's
  /// 429 names a wait of its own.
  static int verificationResendSeconds() {
    return Config.get<int>(
          'magic_starter.email_verification.resend_seconds',
          _defaultVerificationResendSeconds,
        ) ??
        _defaultVerificationResendSeconds;
  }

  /// Returns how many seconds "Resend code" is held back after a one-time code
  /// went out (`magic_starter.otp.resend_seconds`).
  ///
  /// Matches the backend's `magic-starter.otp.resend_seconds`, inside which it
  /// refuses another send to the same recipient with a 429.
  static int otpResendSeconds() {
    return Config.get<int>(
          'magic_starter.otp.resend_seconds',
          _defaultOtpResendSeconds,
        ) ??
        _defaultOtpResendSeconds;
  }

  /// Returns the characters a device code is made of, in the case the backend
  /// keeps them in (`magic_starter.device_code.alphabet`).
  ///
  /// This, [deviceCodeLength] and [deviceCodeGroup] are the shape the backend
  /// draws a code in (its `magic-starter.device_code.user_code`): change both
  /// sides together, or the approval screen drops characters it does not know
  /// and no code is found.
  static String deviceCodeAlphabet() {
    final String configured =
        Config.get<String>('magic_starter.device_code.alphabet')?.trim() ?? '';

    return configured.isEmpty ? _defaultDeviceCodeAlphabet : configured;
  }

  /// Returns how many characters a device code has, dashes excluded
  /// (`magic_starter.device_code.length`).
  static int deviceCodeLength() {
    final int configured =
        Config.get<int>('magic_starter.device_code.length') ?? 0;

    return configured < 1 ? _defaultDeviceCodeLength : configured;
  }

  /// Returns how many characters stand between two dashes of a device code, `0`
  /// for a code shown without one (`magic_starter.device_code.group`).
  static int deviceCodeGroup() {
    final int configured =
        Config.get<int>('magic_starter.device_code.group') ?? -1;

    return configured < 0 ? _defaultDeviceCodeGroup : configured;
  }

  /// Returns whether the starter's own settings, team and notification pages
  /// hold an account at the notice page until its address is proven
  /// (`magic_starter.email_verification.gate_routes`, default `false`).
  ///
  /// Always `false` while the `email_verification` feature is off. A route of
  /// yours, the billing page included, names the `verified` middleware itself.
  static bool gatesUnverifiedRoutes() {
    return hasEmailVerificationFeatures() &&
        (Config.get<bool>(
              'magic_starter.email_verification.gate_routes',
              false,
            ) ??
            false);
  }

  /// The middleware of the starter's own signed-in pages: `auth`, then
  /// `verified` while [gatesUnverifiedRoutes].
  static List<String> signedInMiddleware() => <String>[
    'auth',
    if (gatesUnverifiedRoutes()) 'verified',
  ];

  /// Returns whether email-based identity is enabled.
  static bool emailIdentity() {
    return Config.get<bool>(
          'magic_starter.auth.email',
          _defaultEmailIdentity,
        ) ??
        _defaultEmailIdentity;
  }

  /// Returns whether phone-based identity is enabled.
  static bool phoneIdentity() {
    return Config.get<bool>(
          'magic_starter.auth.phone',
          _defaultPhoneIdentity,
        ) ??
        _defaultPhoneIdentity;
  }

  /// Returns the default locale for new users.
  static String defaultLocale() {
    return Config.get<String>(
          'magic_starter.defaults.locale',
          _defaultLocale,
        ) ??
        _defaultLocale;
  }

  /// Returns the prefix a push external id carries before the user's own id.
  static String pushExternalIdPrefix() {
    final String? configured = Config.get<String>(
      'magic_starter.notifications.external_id_prefix',
      _defaultPushExternalIdPrefix,
    );

    // Blank reads as the default, and trimmed, because the PHP counterpart
    // does exactly this (`MagicStarter::onesignalExternalIdPrefix()`) and the
    // two have to produce the same string or the server addresses an id no
    // device carries. The `??` alone did not: `Config.get` returns the stored
    // value whenever it is a String at all
    // (`magic/lib/src/foundation/config_repository.dart:76`), and `''` is one,
    // so an empty key gave a bare id here and `user_` there. Following both
    // changelogs' "change one side and change the other" advice with an empty
    // value produced the exact silent mismatch this key exists to prevent.
    if (configured == null || configured.trim().isEmpty) {
      return _defaultPushExternalIdPrefix;
    }

    return configured.trim();
  }

  /// Returns whether a signed-in user's saved locale preference is applied
  /// to the running app automatically on sign-in and on restore.
  ///
  /// Defaults to `true`. A host that wants to own locale switching itself
  /// (for example, to ask before switching) sets this to `false`.
  static bool applyUserLocale() {
    return Config.get<bool>(
          'magic_starter.localization.apply_user_locale',
          _defaultApplyUserLocale,
        ) ??
        _defaultApplyUserLocale;
  }

  /// Returns the default timezone for new users.
  static String defaultTimezone() {
    return Config.get<String>(
          'magic_starter.defaults.timezone',
          _defaultTimezone,
        ) ??
        _defaultTimezone;
  }

  /// Returns the list of supported locales.
  static List<String> supportedLocales() {
    return Config.get<List<String>>(
          'magic_starter.supported_locales',
          _defaultSupportedLocales,
        ) ??
        _defaultSupportedLocales;
  }

  /// Returns the configured home route path.
  static String homeRoute() {
    return Config.get<String>('magic_starter.routes.home', _defaultHomeRoute) ??
        _defaultHomeRoute;
  }

  /// Returns the configured login route path.
  static String loginRoute() {
    return Config.get<String>(
          'magic_starter.routes.login',
          _defaultLoginRoute,
        ) ??
        _defaultLoginRoute;
  }

  /// Returns the app's own page for asking for an account deletion
  /// (`magic_starter.routes.account_deletion`), or `null` when it is unset or
  /// blank, which keeps the shipped dialogs.
  ///
  /// The starter registers no route for it. It is a plain path with no query
  /// of its own, opened signed in, so it belongs behind the `auth` middleware.
  static String? accountDeletionRoute() =>
      _filledUrl('magic_starter.routes.account_deletion');

  /// Returns the app's own page for an account whose deletion was accepted
  /// (`magic_starter.routes.account_deleted`), or `null` when it is unset or
  /// blank, which keeps the toast and the login route.
  ///
  /// The starter registers no route for it. It is a plain path with no query
  /// of its own. It is opened signed out, so it must not sit behind the `auth`
  /// middleware. Make it an unstacked page with no back control and a button
  /// to the login route: the router history still holds the ended session's
  /// screens.
  static String? accountDeletedRoute() =>
      _filledUrl('magic_starter.routes.account_deleted');

  /// Returns the app's own page for a sign-in that cancelled a scheduled
  /// deletion (`magic_starter.routes.deletion_cancelled`), or `null` when it is
  /// unset or blank, which keeps the toast and the home route.
  ///
  /// The starter registers no route for it. It is a plain path with no query
  /// of its own. It is opened signed in, so it must not sit behind the `guest`
  /// middleware.
  static String? deletionCancelledRoute() =>
      _filledUrl('magic_starter.routes.deletion_cancelled');

  /// Returns the configured auth route prefix (e.g. `/auth`).
  static String authPrefix() {
    return Config.get<String>(
          'magic_starter.routes.auth_prefix',
          _defaultAuthPrefix,
        ) ??
        _defaultAuthPrefix;
  }

  /// Returns the configured teams route prefix (e.g. `/teams`).
  static String teamsPrefix() {
    return Config.get<String>(
          'magic_starter.routes.teams_prefix',
          _defaultTeamsPrefix,
        ) ??
        _defaultTeamsPrefix;
  }

  /// Returns the configured profile route prefix (e.g. `/settings`).
  static String profilePrefix() {
    return Config.get<String>(
          'magic_starter.routes.profile_prefix',
          _defaultProfilePrefix,
        ) ??
        _defaultProfilePrefix;
  }

  /// Returns the configured notifications route prefix (e.g. `/notifications`).
  static String notificationsPrefix() {
    return Config.get<String>(
          'magic_starter.routes.notifications_prefix',
          _defaultNotificationsPrefix,
        ) ??
        _defaultNotificationsPrefix;
  }

  /// Returns the configured support desk route prefix (e.g. `/support`).
  ///
  /// The client's own paths only: the API stays under `support/`. An app with
  /// tab branches puts the desk under a tab, such as `/settings/support`, and
  /// sets the backend's `support.client_thread_path` to match.
  static String supportPrefix() {
    return Config.get<String>(
          'magic_starter.routes.support_prefix',
          _defaultSupportPrefix,
        ) ??
        _defaultSupportPrefix;
  }

  /// Returns the route an app below the backend's minimum build is stopped at
  /// (e.g. `/required-update`).
  ///
  /// Percent-encoded, as the router reports a location and matches a route
  /// against it: a configured `/güncelle` would match neither otherwise, and
  /// the gate would stop nobody.
  static String requiredUpdateRoute() {
    final String route =
        Config.get<String>(
          'magic_starter.routes.required_update',
          _defaultRequiredUpdateRoute,
        ) ??
        _defaultRequiredUpdateRoute;

    return Uri(path: route).path;
  }

  /// Returns whether [location] is the page an unsupported build is stopped at,
  /// `false` for every location while the feature is off.
  ///
  /// A global middleware that redirects lets this location through, or it and
  /// the gate send the app to each other for good.
  static bool isRequiredUpdateRoute(String location) =>
      hasRequiredUpdateFeatures() && location == requiredUpdateRoute();

  /// Returns the route a suspended account is stopped at (e.g. `/suspended`),
  /// percent-encoded as [requiredUpdateRoute] is.
  static String suspendedRoute() {
    final String route =
        Config.get<String>(
          'magic_starter.routes.suspended',
          _defaultSuspendedRoute,
        ) ??
        _defaultSuspendedRoute;

    return Uri(path: route).path;
  }

  /// Returns whether [location] is the page a suspended account is stopped at,
  /// `false` for every location while the feature is off.
  ///
  /// A global middleware that redirects lets this location through, or it and
  /// the gate send the app to each other for good.
  static bool isSuspendedRoute(String location) =>
      hasSuspensionFeatures() && location == suspendedRoute();

  /// Returns the paths a suspended account can still open, percent-encoded
  /// (`magic_starter.suspension.open_paths`).
  ///
  /// Unset, they are the page that deletes the account ([accountDeletionRoute],
  /// or [profileRoute] without one) and [billingRoute]: the server still
  /// answers there. A list replaces both, and an empty one opens nothing.
  static List<String> suspensionOpenPaths() {
    // A list in a config map is a `List<dynamic>`, an empty one above all.
    final List<String> paths =
        Config.get<List<dynamic>>('magic_starter.suspension.open_paths')
            ?.cast<String>() ??
        <String>[accountDeletionRoute() ?? profileRoute(), billingRoute()];

    return <String>[for (final String path in paths) Uri(path: path).path];
  }

  /// Returns whether [location] is one of [suspensionOpenPaths]. Compared
  /// whole: a page below an open one is closed.
  static bool isOpenWhileSuspended(String location) =>
      suspensionOpenPaths().contains(location);

  // -- HTTP Configuration --

  /// Returns the configured request timeout in seconds.
  static int requestTimeoutSeconds() {
    return Config.get<int>(
          'magic_starter.http.timeout_seconds',
          _defaultRequestTimeoutSeconds,
        ) ??
        _defaultRequestTimeoutSeconds;
  }

  /// Returns the configured maximum number of retries for failed requests.
  static int maxRetries() {
    return Config.get<int>(
          'magic_starter.http.max_retries',
          _defaultMaxRetries,
        ) ??
        _defaultMaxRetries;
  }

  // -- Legal links --

  /// Returns the configured Terms of Service URL, or `null` if not set.
  ///
  /// A blank value reads as unset: an app filling these from an env file gets
  /// `''` for an empty variable, and a link to it opens nothing.
  static String? termsUrl() => _filledUrl('magic_starter.legal.terms_url');

  /// Returns the configured Privacy Policy URL, or `null` if not set (blank
  /// included, as for [termsUrl]).
  static String? privacyUrl() => _filledUrl('magic_starter.legal.privacy_url');

  static String? _filledUrl(String key) {
    final String? value = Config.get<String?>(key, null);

    return value == null || value.trim().isEmpty ? null : value;
  }

  /// Returns whether at least one legal link (terms or privacy) is configured.
  static bool hasLegalLinks() {
    return termsUrl() != null || privacyUrl() != null;
  }

  // -- Account --

  /// Returns the page where a card-billed subscription can be cancelled and
  /// the account deleted (`magic_starter.account.deletion_url`), or `null` when
  /// it is not set.
  ///
  /// A refused deletion whose blocking subscription is billed by Stripe has
  /// nothing to cancel it with inside the app, so the refusal offers this page
  /// as its one action. With no url there is no action to offer. An empty
  /// string reads as unset: a half-filled `.env` produces `''`, and launching
  /// `''` opens nothing.
  static String? accountDeletionUrl() {
    final String? url = Config.get<String?>(
      'magic_starter.account.deletion_url',
      null,
    );

    if (url == null || url.isEmpty) return null;

    return url;
  }

  /// Returns whether the shipped deletion flow offers to delete the account at
  /// once beside the grace period
  /// (`magic_starter.account.allow_immediate_deletion`, `true` by default).
  ///
  /// It decides what the screens offer. The server refuses `immediately` only
  /// when its own `account_deletion.allow_immediate` is off, in a
  /// `magic-starter-laravel` release that has it. The two are set together:
  /// with only the server's off, a person picks "delete now" and is refused
  /// after proving who they are.
  static bool allowsImmediateDeletion() {
    return Config.get<bool>(
          'magic_starter.account.allow_immediate_deletion',
          _defaultAllowImmediateDeletion,
        ) ??
        _defaultAllowImmediateDeletion;
  }

  // -- Computed route paths --

  /// Full path for the support conversation list, the root of every support path.
  static String supportRoute() => supportPrefix();

  /// Full path for the new support conversation page.
  static String supportCreateRoute() => '${supportRoute()}/new';

  /// Full path pattern for one support conversation thread.
  static String supportThreadRoute() => '${supportRoute()}/:id';

  /// Full path to the support conversation [id], the route to navigate to.
  static String supportThreadPath(Object id) =>
      supportThreadRoute().replaceFirst(':id', '$id');

  /// Full path to the help page, the knowledge base by section.
  static String supportHelpRoute() => '${supportRoute()}/help';

  /// Full path pattern for one help article.
  static String supportArticleRoute() => '${supportHelpRoute()}/:slug';

  /// Full path to the help article [slug], the route to navigate to.
  static String supportArticlePath(String slug) =>
      supportArticleRoute().replaceFirst(':slug', Uri.encodeComponent(slug));

  /// Full path for team creation page.
  static String teamCreateRoute() => '${teamsPrefix()}/create';

  /// Full path for team settings page.
  static String teamSettingsRoute() => '${teamsPrefix()}/settings';

  /// Full path for profile settings page.
  static String profileRoute() => '${profilePrefix()}/profile';

  /// Full path for the iOS-style settings hub (the drill-down index).
  static String settingsHubRoute() => profilePrefix();

  /// Full path for the Appearance (theme) settings sub-page.
  static String settingsAppearanceRoute() => '${profilePrefix()}/appearance';

  /// Full path for the Language settings sub-page.
  static String settingsLanguageRoute() => '${profilePrefix()}/language';

  /// Full path for the Timezone settings sub-page.
  static String settingsTimezoneRoute() => '${profilePrefix()}/timezone';

  /// Full path for the Newsletter settings sub-page.
  static String settingsNewsletterRoute() => '${profilePrefix()}/newsletter';

  /// Full path for the Changelog ("What's new") settings sub-page.
  static String settingsChangelogRoute() => '${profilePrefix()}/changelog';

  /// Full path for the Two-Factor security sub-page.
  static String settingsTwoFactorRoute() =>
      '${profilePrefix()}/security/two-factor';

  /// Full path for the Password security sub-page.
  static String settingsPasswordRoute() =>
      '${profilePrefix()}/security/password';

  /// Full path for the Active Sessions security sub-page.
  static String settingsSessionsRoute() =>
      '${profilePrefix()}/security/sessions';

  /// Full path for the Connected accounts security sub-page.
  static String settingsConnectedAccountsRoute() =>
      '${profilePrefix()}/security/connected-accounts';

  /// Full path for invitation acceptance page.
  static String invitationAcceptRoute(String token) =>
      '/invitations/$token/accept';

  /// Full path for the notifications list page.
  static String notificationsRoute() => notificationsPrefix();

  /// Full path for the notification preferences/settings page.
  static String notificationPreferencesRoute() =>
      '${profilePrefix()}/notifications';

  /// Full path for the two-factor challenge page.
  static String twoFactorChallengeRoute() =>
      '${authPrefix()}/two-factor-challenge';

  /// Full path of the page a registration waits at until its address is
  /// proven.
  static String pendingSignUpRoute() => '${authPrefix()}/pending-sign-up';

  /// Full path of the page a social sign-in waits at until its mailed link is
  /// confirmed.
  static String socialLinkRoute() => '${authPrefix()}/social-link';

  /// Full path for the sign-in handoff page.
  static String handoffRoute() => '${authPrefix()}/handoff';

  /// Returns the route an account waits at until its address is proven
  /// (`magic_starter.routes.verify_email_notice`), `verify-email-notice` under
  /// [authPrefix] when unset or blank.
  ///
  /// Percent-encoded, as the router reports a location (see
  /// [requiredUpdateRoute]).
  static String verifyEmailNoticeRoute() => Uri(
    path:
        _filledUrl('magic_starter.routes.verify_email_notice') ??
        '${authPrefix()}/verify-email-notice',
  ).path;

  /// Full path for the device-code sign-in page.
  static String deviceCodeRoute() => '${authPrefix()}/device';

  /// Full path for the device-code approval page, without its `code` query.
  static String deviceApproveRoute() => '${authPrefix()}/device/approve';

  /// Returns whether a handoff asks "Sign in as ...?" when no session is open
  /// (`magic_starter.handoff.confirm_without_session`, default `true`).
  ///
  /// The question is what stops a login CSRF: an attacker mints a code for
  /// their own account and links a signed-out victim, who would otherwise land
  /// signed in to the attacker's workspace. An app turns it off only to save
  /// that tap; over an open session the handoff asks whatever this says.
  static bool handoffConfirmsWithoutSession() {
    return Config.get<bool>(
          'magic_starter.handoff.confirm_without_session',
          true,
        ) ??
        true;
  }

  /// Returns where a signed-out handoff visit without a code goes, carrying
  /// its `next` (`magic_starter.handoff.signed_out_route`): the login route
  /// when unset or blank.
  static String handoffSignedOutRoute() {
    final String? route = Config.get<String?>(
      'magic_starter.handoff.signed_out_route',
      null,
    );

    return route == null || route.trim().isEmpty ? loginRoute() : route;
  }

  /// Returns the configured billing route (e.g. `/teams/billing`).
  static String billingRoute() {
    return Config.get<String>(
          'magic_starter.routes.billing',
          _defaultBillingRoute,
        ) ??
        _defaultBillingRoute;
  }

  /// Returns the host app's configured web origin
  /// (`magic_starter.billing.web_origin`), or `null` when it is unset.
  ///
  /// Deliberately carries NO default. The billing view builds Stripe's
  /// checkout `successUrl`/`cancelUrl` and the billing portal `returnUrl` by
  /// concatenating this value with a path, and Stripe requires those to be
  /// ABSOLUTE urls. A guessed or empty origin would produce a relative url
  /// that fails session creation at Stripe, silently: the resulting
  /// [BillingException] is logged rather than shown to the customer, so an
  /// adopter who forgot this key would never be told why checkout fails.
  ///
  /// **Callers must treat `null` as "web checkout is not configurable"**
  /// and must not render the checkout call-to-action in that case, the same
  /// way the source screen this was ported from gates on its web rail
  /// existing at all.
  ///
  /// An empty string reads as unset, not as a valid origin: a half-filled
  /// `.env` produces `''` rather than an absent key, and `''` would still
  /// yield the same broken relative url.
  static String? billingWebOrigin() {
    final String? origin = Config.get<String?>(
      'magic_starter.billing.web_origin',
      null,
    );

    if (origin == null || origin.isEmpty) return null;

    return origin;
  }

  /// Returns which subject a store purchase is billed to
  /// (`magic_starter.billing.billable`), [MagicStarterBillable.user] when the
  /// key is unset.
  ///
  /// `user` is the default for the reason the Laravel side gives: the teams
  /// feature ships off, so a fresh install has no team to bill.
  ///
  /// Throws a [StateError] for any other value. A typo such as `teams` must not
  /// fall back to `user`: that binds every purchase to the person instead of
  /// the team, and nothing on screen would show it.
  static MagicStarterBillable billable() {
    final Object? configured = Config.get<Object>(
      'magic_starter.billing.billable',
    );
    if (configured == null) return MagicStarterBillable.user;

    for (final MagicStarterBillable billable in MagicStarterBillable.values) {
      if (billable.name == configured) return billable;
    }

    throw StateError(
      'magic_starter.billing.billable must be "user" or "team"; '
      'got "$configured".',
    );
  }
}
