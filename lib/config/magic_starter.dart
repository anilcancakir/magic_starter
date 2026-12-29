/// Magic Starter Configuration Template.
///
/// This file provides a default configuration for the magic_starter plugin.
/// Host applications should copy this structure into their own
/// `lib/config/magic_starter.dart`.
///
/// See [MagicStarterConfig] for how these values are consumed.
Map<String, dynamic> get magicStarterConfig => {
  'magic_starter': {
    'features': {
      'teams': false,
      'profile_photos': false,
      'registration': false,
      'two_factor': false,
      // The page that answers a two-factor sign-in challenge. Null follows
      // two_factor; true keeps the page without the settings row.
      'two_factor_challenge': null,
      'sessions': false,
      'guest_auth': false,
      'phone_otp': false,
      'email_otp': false,
      'newsletter': false,
      'analytics': false,
      'email_verification': false,
      'extended_profile': false,
      'social_login': false,
      'notifications': false,
      'timezones': false,
      'billing': false,
      'support': false,
      'support_csat': false,
      'support_feedback': false,
      'support_attachments': false,
      'support_client_context': false,
      'support_chat': false,
      'store_review': false,
      'releases': false,
      'app_update': false,
      'required_update': false,
      'handoff': false,
      'device_code': false,
      'device_code_signed_in': false,
      // Names the platform and the build on every request, for the backend's
      // remote switches. Shows nothing. A cross-origin backend that lists its
      // allowed headers lists X-Client-Platform and X-Client-Build.
      'client_context_headers': true,
      'remote_config': false,
      'suspensions': false,
    },
    'auth': {'email': true, 'phone': false},
    'defaults': {'locale': 'en', 'timezone': 'UTC'},
    // Applies a signed-in user's saved locale automatically on sign-in and
    // restore. Set to false to own locale switching yourself.
    'localization': {'apply_user_locale': true},
    'supported_locales': ['en', 'tr'],
    'routes': {
      'home': '/',
      'login': '/auth/login',
      'auth_prefix': '/auth',
      'teams_prefix': '/teams',
      'profile_prefix': '/settings',
      'notifications_prefix': '/notifications',
      'support_prefix': '/support',
      'billing': '/teams/billing',
      'required_update': '/required-update',
      'suspended': '/suspended',
      // Where an account waits until its email address is proven.
      'verify_email_notice': '/auth/verify-email-notice',
      // Your own page for asking for an account deletion, opened signed in
      // instead of the dialogs; null keeps them.
      'account_deletion': null,
      // Your own pages; null keeps the toast. account_deleted is opened signed
      // out (never behind `auth`) after an account deletion was accepted,
      // deletion_cancelled signed in (never behind `guest`) after a sign-in
      // cancelled one.
      'account_deleted': null,
      'deletion_cancelled': null,
    },
    // Required when the billing feature is on: Stripe rejects a relative
    // successUrl, cancelUrl or portal returnUrl, and the failure is only
    // logged. `starter:doctor` reports it.
    'billing': {'web_origin': null},
    // What a push external id is prefixed with before the user's own id.
    // It has to match what the backend addresses: magic-starter-laravel's
    // `HasNotifications` composes `user_<id>`, so leave this alone unless you
    // changed that side too. OneSignal rejects a bare numeric id outright.
    'notifications': {'external_id_prefix': 'user_'},
    // confirm_without_session: asks "Sign in as ...?" even when nobody is
    // signed in, so an attacker's own code cannot sign a visitor in to the
    // attacker's account; off only saves one tap. signed_out_route: where a
    // signed-out visit without a code goes, carrying `next` (null: routes.login).
    'handoff': {'confirm_without_session': true, 'signed_out_route': null},
    'legal': {'terms_url': null, 'privacy_url': null},
    // The forgot-password sent page. link_expires_minutes is the lifetime it
    // states, the backend's auth.passwords.users.expire; resend_seconds is how
    // long it holds "Resend" back, the backend's auth.passwords.users.throttle.
    'password_reset': {'link_expires_minutes': 60, 'resend_seconds': 60},
    // How long "Resend code" is held back after a one-time code went out, the
    // backend's magic-starter.otp.resend_seconds.
    'otp': {'resend_seconds': 30},
    // The fewest minutes between two reads of the remote switches and the
    // announcements on a resume; a failed read is tried again after one. Needs
    // the remote_config feature.
    'remote_config': {'interval_minutes': 5},
    // The shape of a device-code sign-in's code, the backend's
    // magic-starter.device_code.user_code: change both together. group is the
    // number of characters between dashes, 0 for none. Null keeps the shipped
    // shape: eight consonants, shown XXXX-XXXX.
    'device_code': {'alphabet': null, 'length': null, 'group': null},
    // gate_routes: hold an account the server wants a proven address from at
    // routes.verify_email_notice instead of the settings, team and
    // notification pages. Needs the email_verification feature. resend_seconds:
    // how long that page holds "Send the email again" back.
    'email_verification': {'gate_routes': false, 'resend_seconds': 60},
    // Where a card-billed subscription is cancelled and the account deleted.
    // A refused account deletion offers it as its one action; null offers none.
    // allow_immediate_deletion: false offers no "delete now", so a deletion
    // always waits out the grace period. It is about the screens only: the
    // server refuses one only with its own `account_deletion.allow_immediate`
    // off, in a magic-starter-laravel release that has it. Set both together.
    'account': {'deletion_url': null, 'allow_immediate_deletion': true},
    // The pages a suspended account can still open, by path. Null opens the
    // page that deletes the account and the billing page; a list replaces
    // both. Needs the suspensions feature.
    'suspension': {'open_paths': null},
  },
};
