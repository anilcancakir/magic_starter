import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/magic_starter_auth_controller.dart';
import '../http/controllers/magic_starter_device_approve_controller.dart';
import '../http/controllers/magic_starter_device_code_controller.dart';
import '../http/controllers/magic_starter_handoff_controller.dart';
import '../http/controllers/magic_starter_otp_controller.dart';
import '../http/controllers/magic_starter_pending_sign_up_controller.dart';
import '../http/controllers/magic_starter_social_link_controller.dart';
import '../middleware/redirect_if_email_verified.dart';
import 'layout_ids.dart';

/// Registers auth routes provided by Magic Starter plugin.
///
/// Every page carries a `.title()`, because a route without one falls back to
/// the bare app name and a browser tab then reads `Acme` on the login screen,
/// the register screen and the password reset alike. The keys live under
/// `magic_starter.titles.*` and, like every other key this package references,
/// are supplied by the CONSUMER's catalogue; `assets/stubs/install/en.stub`
/// carries them for a fresh install, and an existing app merges them once.
///
/// Every group of the guest shell passes `clipBehavior: Clip.none`: the guest
/// layout sizes the shell's navigator to the card, and the navigator's default
/// hard-edge clip cut off the outset focus ring of every control flush with
/// the card's edge. A merged shell takes the first group's clip, and a host
/// may register the team routes (whose invitation page shares the shell)
/// first, so no group of the shell leaves it out.
///
/// Sign in and sign up name no transition. They are the two pages an app opens
/// the guest shell with, and since magic 2.3 a shell opens with its route's own
/// transition: `none` there cut in without the platform's slide and took the
/// back swipe away.
void registerMagicStarterAuthRoutes() {
  MagicRoute.group(
    prefix: MagicStarterConfig.authPrefix(),
    middleware: ['guest'],
    layoutId: MagicStarterLayoutIds.guest,
    layout: (child) =>
        MagicStarter.view.makeLayout('layout.guest', child: child),
    clipBehavior: Clip.none,
    routes: () {
      MagicRoute.page(
        '/login',
        MagicStarterAuthController.instance.login,
      ).title('magic_starter.titles.login');

      if (MagicStarterConfig.hasRegistrationFeatures()) {
        MagicRoute.page(
          '/register',
          MagicStarterAuthController.instance.register,
        ).title('magic_starter.titles.register');

        // Where a registration waits for its address, while the server says so.
        MagicRoute.page(
              '/pending-sign-up',
              () =>
                  MagicStarterPendingSignUpController.instance.pendingSignUp(),
            )
            .title('magic_starter.titles.pending_sign_up')
            .transition(RouteTransition.none);
      }

      // Where a social sign-in waits for its mailed link, while the server
      // says so.
      if (MagicStarterConfig.hasSocialLoginFeatures()) {
        MagicRoute.page(
              '/social-link',
              () => MagicStarterSocialLinkController.instance.socialLink(),
            )
            .title('magic_starter.titles.social_link')
            .transition(RouteTransition.none);
      }

      MagicRoute.page(
            '/forgot-password',
            MagicStarterAuthController.instance.forgotPassword,
          )
          .title('magic_starter.titles.forgot_password')
          .transition(RouteTransition.none);

      MagicRoute.page(
            '/reset-password',
            MagicStarterAuthController.instance.resetPassword,
          )
          .title('magic_starter.titles.reset_password')
          .transition(RouteTransition.none);

      if (MagicStarterConfig.hasTwoFactorChallengeFeatures()) {
        MagicRoute.page(
              '/two-factor-challenge',
              MagicStarterAuthController.instance.twoFactorChallenge,
            )
            .title('magic_starter.titles.two_factor_challenge')
            .transition(RouteTransition.none);
      }

      if (MagicStarterConfig.hasPhoneOtpFeatures() ||
          MagicStarterConfig.hasEmailOtpFeatures()) {
        MagicRoute.page(
          '/otp',
          MagicStarterOtpController.instance.otpVerify,
        ).title('magic_starter.titles.otp').transition(RouteTransition.none);
      }

      if (MagicStarterConfig.hasDeviceCodeFeatures()) {
        MagicRoute.page(
              '/device',
              MagicStarterDeviceCodeController.instance.deviceCode,
            )
            .title('magic_starter.titles.device_code')
            .transition(RouteTransition.none);
      }
    },
  );

  // The sign-up mail is opened signed in as often as signed out, as the
  // verification mail below is.
  if (MagicStarterConfig.hasRegistrationFeatures()) {
    MagicRoute.group(
      prefix: MagicStarterConfig.authPrefix(),
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              '/verify-sign-up',
              () => MagicStarterPendingSignUpController.instance.verifySignUp(),
            )
            .title('magic_starter.titles.verify_sign_up')
            .transition(RouteTransition.none);
      },
    );
  }

  // The same goes for the mail that confirms a social sign-in.
  if (MagicStarterConfig.hasSocialLoginFeatures()) {
    MagicRoute.group(
      prefix: MagicStarterConfig.authPrefix(),
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              '/confirm-social-link',
              () =>
                  MagicStarterSocialLinkController.instance.confirmSocialLink(),
            )
            .title('magic_starter.titles.confirm_social_link')
            .transition(RouteTransition.none);
      },
    );
  }

  // The verification mail is opened signed in as often as signed out, so this
  // page sits outside the guest group: `guest` would bounce a signed-in viewer
  // home before the link was ever replayed.
  if (MagicStarterConfig.hasEmailVerificationFeatures()) {
    MagicRoute.group(
      prefix: MagicStarterConfig.authPrefix(),
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              '/verify-email',
              MagicStarterAuthController.instance.verifyEmail,
            )
            .title('magic_starter.titles.verify_email')
            .transition(RouteTransition.none);
      },
    );

    // Its path is a config key of its own, so the group adds no prefix.
    MagicRoute.group(
      middleware: ['auth', RedirectIfEmailVerified.new],
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              MagicStarterConfig.verifyEmailNoticeRoute(),
              MagicStarterAuthController.instance.verifyEmailNotice,
            )
            .title('magic_starter.titles.verify_email_notice')
            .transition(RouteTransition.none);
      },
    );
  }

  // Approving is what a signed-in person does, so this page is behind `auth`
  // (a signed-out visit, or a guest account's, signs in first and comes back)
  // although it sits under the auth prefix with the sign-in screens.
  if (MagicStarterConfig.hasDeviceCodeFeatures()) {
    MagicRoute.group(
      prefix: MagicStarterConfig.authPrefix(),
      middleware: ['auth'],
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              '/device/approve',
              MagicStarterDeviceApproveController.instance.deviceApprove,
            )
            .title('magic_starter.titles.device_approve')
            .transition(RouteTransition.none);
      },
    );
  }

  // Outside the guest group for the same reason, and without `auth`: a
  // handoff link over an open session must reach its confirmation, and a
  // signed-out visit is the ordinary case.
  if (MagicStarterConfig.hasHandoffFeatures()) {
    MagicRoute.group(
      prefix: MagicStarterConfig.authPrefix(),
      layoutId: MagicStarterLayoutIds.guest,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.guest', child: child),
      clipBehavior: Clip.none,
      routes: () {
        MagicRoute.page(
              '/handoff',
              MagicStarterHandoffController.instance.handoff,
            )
            .title('magic_starter.titles.handoff')
            .transition(RouteTransition.none);
      },
    );
  }
}
