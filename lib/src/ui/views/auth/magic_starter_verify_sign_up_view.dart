import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonSize, MSButton, MSSpinner, SpinnerSize;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_pending_sign_up_controller.dart';
import '../../../support/wait_clock.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The page the sign-up mail opens: it replays the signed link on arrival, signs
/// in where the link's sign-up waits, and elsewhere says that the address is
/// confirmed.
///
/// The link carries `id`, `hash`, `expires` and `signature` as query
/// parameters. The route sits outside the guest group, since the mail is opened
/// signed in as often as signed out.
class MagicStarterVerifySignUpView
    extends MagicStatefulView<MagicStarterPendingSignUpController> {
  const MagicStarterVerifySignUpView({super.key});

  @override
  State<MagicStarterVerifySignUpView> createState() =>
      _MagicStarterVerifySignUpViewState();
}

class _MagicStarterVerifySignUpViewState
    extends
        MagicStatefulViewState<
          MagicStarterPendingSignUpController,
          MagicStarterVerifySignUpView
        > {
  static const _iconCheck = Icons.check_circle_outline;
  static const _iconError = Icons.error_outline;

  /// A key (uuid or integer) and a random token. Dio normalises `..` out of a
  /// path, so only a link of this shape is replayed.
  static final RegExp _keyShape = RegExp(r'^[0-9A-Za-z-]+$');
  static final RegExp _tokenShape = RegExp(r'^[0-9A-Za-z]+$');

  /// The four values of this page's link, or `null` until it was read.
  Map<String, String>? _link;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then.
    controller.setState(null, status: const RxStatus.loading(), notify: false);
  }

  // The route state cannot be read in initState; this runs again on inherited
  // changes, and a second replay would only answer "already proven". A newer
  // mail opened over the page brings another link, which is replayed.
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

    // The request notifies as it starts, which cannot happen inside this
    // frame: it starts after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_verify());
    });
  }

  Future<void> _verify() => controller.verifyLink(
    id: _link!['id']!,
    hash: _link!['hash']!,
    expires: _link!['expires']!,
    signature: _link!['signature']!,
  );

  @override
  Widget build(BuildContext context) {
    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.verify_sign_up'),
      child: controller.renderState(
        (_) => _buildOutcome(
          icon: _iconCheck,
          iconClassName: 'text-[32px] text-green-600 dark:text-green-400',
          badgeClassName: 'bg-green-50 dark:bg-green-900/20',
          message: switch (controller.linkOutcome) {
            MagicStarterSignUpLink.provenElsewhere => trans(
              'magic_starter.pending_sign_up.proven_elsewhere',
            ),
            _ => trans('magic_starter.pending_sign_up.proven'),
          },
        ),
        onLoading: _buildVerifying(),
        onEmpty: _buildVerifying(),
        onError: (message) => _buildOutcome(
          icon: _iconError,
          iconClassName: 'text-[32px] text-red-600 dark:text-red-400',
          badgeClassName: 'bg-red-50 dark:bg-red-900/20',
          message: message,
        ),
      ),
    );
  }

  Widget _buildVerifying() {
    return WDiv(
      className: 'flex flex-col items-center gap-4 py-4',
      children: [
        const MSSpinner(size: SpinnerSize.lg),
        WText(
          trans('magic_starter.pending_sign_up.verifying'),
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
        if (controller.linkOutcome == MagicStarterSignUpLink.failed)
          WDiv(
            child: ValueListenableBuilder<int>(
              valueListenable: controller.linkCountdown,
              builder: (context, seconds, _) => MSButton(
                onPressed: _verify,
                disabled: seconds > 0,
                size: ButtonSize.lg,
                className: MagicStarter.formTheme.primaryButtonClassName,
                child: WText(
                  seconds > 0
                      ? trans('magic_starter.pending_sign_up.retry_in', {
                          'time': magicStarterWaitClock(seconds),
                        })
                      : trans('magic_starter.pending_sign_up.retry'),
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
