import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonSize, MSButton, MSSpinner, SpinnerSize;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_social_link_controller.dart';
import '../../../support/wait_clock.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The page the mail of a social sign-in opens. It asks first and posts only on
/// a press, since mail scanners open links, then signs in where the link's
/// sign-in waits and elsewhere says that the session opens on that device.
///
/// The link carries `id`, `hash`, `expires` and `signature` as query
/// parameters. The route sits outside the guest group, since the mail is opened
/// signed in as often as signed out.
class MagicStarterConfirmSocialLinkView
    extends MagicStatefulView<MagicStarterSocialLinkController> {
  const MagicStarterConfirmSocialLinkView({super.key});

  @override
  State<MagicStarterConfirmSocialLinkView> createState() =>
      _MagicStarterConfirmSocialLinkViewState();
}

class _MagicStarterConfirmSocialLinkViewState
    extends
        MagicStatefulViewState<
          MagicStarterSocialLinkController,
          MagicStarterConfirmSocialLinkView
        > {
  static const _iconCheck = Icons.check_circle_outline;
  static const _iconError = Icons.error_outline;

  /// A key (uuid or integer) and a random token. Dio normalises `..` out of a
  /// path, so only a link of this shape is posted.
  static final RegExp _keyShape = RegExp(r'^[0-9A-Za-z-]+$');
  static final RegExp _tokenShape = RegExp(r'^[0-9A-Za-z]+$');

  /// The four values of this page's link, or `null` until it was read.
  Map<String, String>? _link;

  // The route state cannot be read in initState; this runs again on inherited
  // changes, and a newer mail opened over the page brings another link.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final MagicRouter router = MagicRouter.instance;
    final Map<String, String> link = {
      for (final String key in ['id', 'hash', 'expires', 'signature'])
        key: router.queryParameterOf(context, key) ?? '',
    };
    if (mapEquals(link, _link)) return;
    _link = link;

    if (link.values.any((value) => value.isEmpty) ||
        !_keyShape.hasMatch(link['id']!) ||
        !_tokenShape.hasMatch(link['hash']!)) {
      controller.rejectLink();
      return;
    }

    controller.showLink(
      id: link['id']!,
      hash: link['hash']!,
      expires: link['expires']!,
      signature: link['signature']!,
    );
  }

  Future<void> _confirm() => controller.confirmLink(
    id: _link!['id']!,
    hash: _link!['hash']!,
    expires: _link!['expires']!,
    signature: _link!['signature']!,
  );

  @override
  Widget build(BuildContext context) {
    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.confirm_social_link'),
      child: _buildBody(),
    );
  }

  /// The controller's link state, never its `rxStatus`: that one is the waiting
  /// page's.
  Widget _buildBody() {
    if (controller.isConfirming) return _buildConfirming();

    return switch (controller.linkOutcome) {
      null => _buildAsk(),
      MagicStarterSocialLink.confirmed => _buildOutcome(
        icon: _iconCheck,
        iconClassName: 'text-[32px] text-green-600 dark:text-green-400',
        badgeClassName: 'bg-green-50 dark:bg-green-900/20',
        message: trans('magic_starter.social_link.confirmed'),
      ),
      _ => _buildOutcome(
        icon: _iconError,
        iconClassName: 'text-[32px] text-red-600 dark:text-red-400',
        badgeClassName: 'bg-red-50 dark:bg-red-900/20',
        message: controller.linkMessage!,
      ),
    };
  }

  Widget _buildAsk() {
    return WDiv(
      className: 'flex flex-col items-stretch gap-4',
      children: [
        WText(
          trans('magic_starter.social_link.confirm_hint'),
          className: 'text-sm text-fg-muted text-center',
        ),
        WDiv(
          child: MSButton(
            onPressed: _confirm,
            size: ButtonSize.lg,
            className: MagicStarter.formTheme.primaryButtonClassName,
            child: WText(
              trans('magic_starter.social_link.confirm'),
              className: 'text-center',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConfirming() {
    return WDiv(
      className: 'flex flex-col items-center gap-4 py-4',
      children: [
        const MSSpinner(size: SpinnerSize.lg),
        WText(
          trans('magic_starter.social_link.verifying'),
          className: 'text-sm text-fg-muted text-center',
        ),
      ],
    );
  }

  Widget _buildOutcome({
    required IconData icon,
    required String iconClassName,
    required String badgeClassName,
    required String message,
  }) {
    // A guest still has an account to sign in to.
    final bool signedIn = Auth.check() && !MagicStarter.isGuest();

    return WDiv(
      className: 'flex flex-col items-stretch gap-4',
      children: [
        WDiv(
          className: 'flex flex-col items-center gap-4',
          children: [
            WDiv(
              className:
                  'w-16 h-16 rounded-full $badgeClassName flex items-center '
                  'justify-center',
              child: WIcon(icon, className: iconClassName),
            ),
            WText(message, className: 'text-sm text-fg-muted text-center'),
          ],
        ),
        const WSpacer(className: 'h-2'),
        if (controller.linkOutcome == MagicStarterSocialLink.failed)
          WDiv(
            child: ValueListenableBuilder<int>(
              valueListenable: controller.linkCountdown,
              builder: (context, seconds, _) => MSButton(
                onPressed: _confirm,
                disabled: seconds > 0,
                size: ButtonSize.lg,
                className: MagicStarter.formTheme.primaryButtonClassName,
                child: WText(
                  seconds > 0
                      ? trans('magic_starter.social_link.retry_in', {
                          'time': magicStarterWaitClock(seconds),
                        })
                      : trans('magic_starter.social_link.retry'),
                  className: 'text-center',
                ),
              ),
            ),
          ),
        WDiv(
          child: MSButton(
            // Back must not lead to a spent link again.
            onPressed: () => controller.leaveFor(
              signedIn
                  ? MagicStarterConfig.homeRoute()
                  : MagicStarterConfig.loginRoute(),
            ),
            size: ButtonSize.lg,
            className: MagicStarter.formTheme.primaryButtonClassName,
            child: WText(
              trans(
                signedIn
                    ? 'magic_starter.email_verification.continue'
                    : 'auth.back_to_login',
              ),
              className: 'text-center',
            ),
          ),
        ),
      ],
    );
  }
}
