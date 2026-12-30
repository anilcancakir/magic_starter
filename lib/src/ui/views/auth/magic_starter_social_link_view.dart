import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonIntent, ButtonSize, MSButton, MSSpinner, SpinnerSize;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_social_link_controller.dart';
import '../../../support/wait_clock.dart';
import '../../components/page_header/tap_area.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// What the page is waiting for, so only the pressed button spins.
enum _PendingAction { check, resend }

/// The page a social sign-in waits at until its mailed link is confirmed
/// ([MagicStarterConfig.socialLinkRoute]).
///
/// Names the address the link went to and offers "I have confirmed", the mail
/// again and the way back to sign-in. A return to the foreground asks about the
/// session once; it never polls.
class MagicStarterSocialLinkView
    extends MagicStatefulView<MagicStarterSocialLinkController> {
  const MagicStarterSocialLinkView({super.key});

  @override
  State<MagicStarterSocialLinkView> createState() =>
      _MagicStarterSocialLinkViewState();
}

class _MagicStarterSocialLinkViewState
    extends
        MagicStatefulViewState<
          MagicStarterSocialLinkController,
          MagicStarterSocialLinkView
        > {
  static const String _viewKey = 'auth.social_link';

  late final AppLifecycleListener _lifecycle;

  _PendingAction? _pending;

  /// Whether the kept sign-in was read, before which the page has no address.
  bool _isReady = false;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
    _lifecycle = AppLifecycleListener(onShow: _onShow);
    // After the frame: a missing sign-in leaves the page.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_restore()));
  }

  @override
  void onClose() {
    _lifecycle.dispose();
  }

  Future<void> _restore() async {
    if (!mounted) return;
    if (!await controller.restore()) {
      controller.leaveFor(MagicStarterConfig.loginRoute());
      return;
    }
    if (mounted) setState(() => _isReady = true);
  }

  /// Back in the foreground, where the person may have confirmed the link: one
  /// quiet question, and only from the page on top.
  void _onShow() {
    if (!_isReady || !(ModalRoute.of(context)?.isCurrent ?? true)) return;

    unawaited(controller.checkSession(quiet: true));
  }

  Future<void> _run(_PendingAction action, Future<void> Function() call) async {
    if (_pending != null) return;
    setState(() => _pending = action);

    await call();
    if (mounted) setState(() => _pending = null);
  }

  Future<void> _check() => _run(_PendingAction.check, controller.checkSession);

  Future<void> _resend() => _run(_PendingAction.resend, controller.resend);

  @override
  Widget build(BuildContext context) {
    final authTheme = MagicStarter.authTheme;
    final Widget? header = MagicStarter.view.buildSlot(
      _viewKey,
      'header',
      context,
    );
    final Widget? footer = MagicStarter.view.buildSlot(
      _viewKey,
      'footer',
      context,
    );
    final String? email = controller.email;

    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.social_link'),
      errorMessage: controller.isError ? controller.rxStatus.message : null,
      child: WDiv(
        className: 'w-full flex flex-col items-stretch',
        children: [
          if (header != null) ...[header, const WSpacer(className: 'h-4')],
          if (!_isReady)
            const WDiv(
              className: 'flex flex-col items-center py-4',
              child: MSSpinner(size: SpinnerSize.lg),
            )
          // Gone once it was used or refused: only the way back is left.
          else if (email != null) ...[
            WDiv(
              className: authTheme.sentBodyClassName,
              children: [
                WText(
                  trans('magic_starter.social_link.sent_to'),
                  className: authTheme.sentNoteClassName,
                ),
                WText(email, className: authTheme.sentEmailClassName),
                WText(
                  trans('magic_starter.social_link.hint'),
                  className: authTheme.sentHintClassName,
                ),
                if (controller.isMailSent)
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: WText(
                      trans('magic_starter.social_link.sent'),
                      className: authTheme.sentNoteClassName,
                    ),
                  ),
              ],
            ),
            const WSpacer(className: 'h-6'),
            _buildActions(),
          ],
          const WSpacer(className: 'h-4'),
          _buildBackToLogin(context),
          if (footer != null) ...[const WSpacer(className: 'h-4'), footer],
        ],
      ),
    );
  }

  Widget _buildActions() {
    final authTheme = MagicStarter.authTheme;

    // The container's `items-*` sets the buttons' width: Wind stretches only a
    // Wind child, so each button sits in a bare WDiv. Each button listens to
    // its own countdown, so a tick rebuilds that button alone.
    return WDiv(
      className: authTheme.sentActionsClassName,
      children: [
        WDiv(
          child: ValueListenableBuilder<int>(
            valueListenable: controller.checkCountdown,
            builder: (context, seconds, _) => MSButton(
              onPressed: _check,
              isLoading: _pending == _PendingAction.check,
              disabled: seconds > 0,
              size: ButtonSize.lg,
              className:
                  authTheme.sentPrimaryButtonClassName ??
                  MagicStarter.formTheme.primaryButtonClassName,
              child: WText(
                _waiting('magic_starter.social_link.check', seconds),
                className: 'text-center',
              ),
            ),
          ),
        ),
        WDiv(
          child: ValueListenableBuilder<int>(
            valueListenable: controller.resendCountdown,
            builder: (context, seconds, _) => MSButton(
              onPressed: _resend,
              intent: ButtonIntent.ghost,
              size: ButtonSize.lg,
              isLoading: _pending == _PendingAction.resend,
              disabled: seconds > 0,
              className: authTheme.resendButtonClassName,
              child: WText(
                _waiting('magic_starter.social_link.resend', seconds),
                className: 'text-center',
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The label [key], or `[key]_in` with the time left while [seconds] run.
  String _waiting(String key, int seconds) => seconds > 0
      ? trans('${key}_in', {'time': magicStarterWaitClock(seconds)})
      : trans(key);

  Widget _buildBackToLogin(BuildContext context) {
    return magicStarterTouchTarget(
      WAnchor(
        onTap: () => controller.leaveFor(MagicStarterConfig.loginRoute()),
        child: WDiv(
          className: 'flex flex-row justify-center',
          // The padding is part of the link, for a thumb, and inside the ring.
          child: WDiv(
            className: '${MagicStarter.formTheme.focusRingOf(context)} py-3',
            child: WText(
              trans('auth.back_to_login'),
              className: MagicStarter.formTheme.linkClassName,
            ),
          ),
        ),
      ),
    );
  }
}
