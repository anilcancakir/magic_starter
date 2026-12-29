import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonIntent, ButtonSize, MSButton, MSSpinner, SpinnerSize;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_pending_sign_up_controller.dart';
import '../../../support/wait_clock.dart';
import '../../components/page_header/tap_area.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// What the page is waiting for, so only the pressed button spins.
enum _PendingAction { check, resend, change }

/// The page a registration waits at until its address is proven
/// ([MagicStarterConfig.pendingSignUpRoute]).
///
/// Names the address the mail went to and offers "I have verified", the mail
/// again, another address and the way back to sign-in. A return to the
/// foreground asks about the session once; it never polls.
class MagicStarterPendingSignUpView
    extends MagicStatefulView<MagicStarterPendingSignUpController> {
  const MagicStarterPendingSignUpView({super.key});

  @override
  State<MagicStarterPendingSignUpView> createState() =>
      _MagicStarterPendingSignUpViewState();
}

class _MagicStarterPendingSignUpViewState
    extends
        MagicStatefulViewState<
          MagicStarterPendingSignUpController,
          MagicStarterPendingSignUpView
        > {
  static const String _viewKey = 'auth.pending_sign_up';

  late final form = MagicFormData({'email': ''}, controller: controller);
  late final AppLifecycleListener _lifecycle;

  _PendingAction? _pending;
  bool _isChanging = false;

  /// Whether the kept sign-up was read, before which the page has no address.
  bool _isReady = false;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
    _lifecycle = AppLifecycleListener(onShow: _onShow);
    // After the frame: a missing sign-up leaves the page.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_restore()));
  }

  @override
  void onClose() {
    _lifecycle.dispose();
    form.dispose();
  }

  Future<void> _restore() async {
    if (!mounted) return;
    if (!await controller.restore()) {
      controller.leaveFor(MagicStarterConfig.loginRoute());
      return;
    }
    if (mounted) setState(() => _isReady = true);
  }

  /// Back in the foreground, where the person may have opened the link: one
  /// quiet question, and only from the page on top.
  void _onShow() {
    if (!_isReady || !(ModalRoute.of(context)?.isCurrent ?? true)) return;

    unawaited(controller.checkSession(quiet: true));
  }

  /// Runs [call] as [action], and answers what it answered.
  Future<T?> _run<T>(_PendingAction action, Future<T> Function() call) async {
    if (_pending != null) return null;
    setState(() => _pending = action);

    final T done = await call();
    if (mounted) setState(() => _pending = null);

    return done;
  }

  Future<void> _check() => _run(_PendingAction.check, controller.checkSession);

  Future<void> _resend() => _run(_PendingAction.resend, controller.resend);

  Future<void> _change() async {
    if (!form.validate()) return;

    final String email = form.get('email').trim();
    final bool? changed = await _run(
      _PendingAction.change,
      () => controller.changeEmail(email),
    );
    if (!mounted || changed != true) return;

    setState(() => _isChanging = false);
  }

  void _toggleChange() {
    controller.clearErrors();
    controller.setEmpty();
    setState(() => _isChanging = !_isChanging);
  }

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

    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.pending_sign_up'),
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
          else ...[
            WDiv(
              className: authTheme.sentBodyClassName,
              children: [
                WText(
                  trans('magic_starter.pending_sign_up.sent_to'),
                  className: authTheme.sentNoteClassName,
                ),
                WText(
                  controller.email ?? '',
                  className: authTheme.sentEmailClassName,
                ),
                WText(
                  trans('magic_starter.pending_sign_up.hint'),
                  className: authTheme.sentHintClassName,
                ),
                if (controller.isMailSent)
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: WText(
                      trans('magic_starter.pending_sign_up.sent'),
                      className: authTheme.sentNoteClassName,
                    ),
                  ),
              ],
            ),
            const WSpacer(className: 'h-6'),
            if (_isChanging) _buildChangeForm() else _buildActions(),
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
                _waiting('magic_starter.pending_sign_up.check', seconds),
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
                _waiting('magic_starter.pending_sign_up.resend', seconds),
                className: 'text-center',
              ),
            ),
          ),
        ),
        WDiv(
          child: MSButton(
            onPressed: _toggleChange,
            intent: ButtonIntent.ghost,
            size: ButtonSize.lg,
            className: authTheme.resendButtonClassName,
            child: WText(
              trans('magic_starter.pending_sign_up.change'),
              className: 'text-center',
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

  Widget _buildChangeForm() {
    final authTheme = MagicStarter.authTheme;

    return MagicForm(
      formData: form,
      child: WDiv(
        className: 'flex flex-col items-stretch gap-3',
        children: [
          WFormInput(
            label: trans('attributes.email'),
            controller: form['email'],
            onSubmitted: (_) => _change(),
            placeholder: trans('fields.email_placeholder'),
            type: InputType.email,
            autofillHints: const [AutofillHints.email],
            validator: rules([Required(), Email()], field: 'email'),
            className: MagicStarter.formTheme.authInputClassName,
            placeholderClassName: MagicStarter.formTheme.placeholderClassName,
            labelClassName: MagicStarter.formTheme.labelClassName,
          ),
          WDiv(
            child: MSButton(
              onPressed: _change,
              isLoading: _pending == _PendingAction.change,
              size: ButtonSize.lg,
              className:
                  authTheme.sentPrimaryButtonClassName ??
                  MagicStarter.formTheme.primaryButtonClassName,
              child: WText(
                trans('magic_starter.pending_sign_up.change_submit'),
                className: 'text-center',
              ),
            ),
          ),
          WDiv(
            child: MSButton(
              onPressed: _toggleChange,
              intent: ButtonIntent.ghost,
              size: ButtonSize.lg,
              className: authTheme.resendButtonClassName,
              child: WText(trans('common.cancel'), className: 'text-center'),
            ),
          ),
        ],
      ),
    );
  }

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
