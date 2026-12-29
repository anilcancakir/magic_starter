import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonIntent, ButtonSize, MSButton;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_auth_controller.dart';
import '../../../support/masked_email.dart';
import '../../../support/wait_clock.dart';
import '../../components/page_header/tap_area.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The forgot-password page (`/auth/forgot-password`).
///
/// Asks for the address, then turns into the sent page once a link went out:
/// the address masked ([magicStarterMaskEmail]), how long the link lasts
/// ([MagicStarterConfig.passwordResetLinkExpiresMinutes]), a junk-folder hint,
/// "Back to Sign In" and a "Resend" held back by
/// [MagicStarterAuthController.resendCountdown]. A resend in flight or refused
/// keeps the sent page, the refusal shown in the error banner as on the form.
///
/// Leaving the page forgets the address and stops the countdown.
class MagicStarterForgotPasswordView
    extends MagicStatefulView<MagicStarterAuthController> {
  const MagicStarterForgotPasswordView({super.key});

  @override
  State<MagicStarterForgotPasswordView> createState() =>
      _MagicStarterForgotPasswordViewState();
}

class _MagicStarterForgotPasswordViewState
    extends
        MagicStatefulViewState<
          MagicStarterAuthController,
          MagicStarterForgotPasswordView
        > {
  late final form = MagicFormData({'email': ''}, controller: controller);

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then. Magic already dropped
    // the validation errors.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
  }

  @override
  void onClose() {
    controller.forgetResetLink();
    form.dispose();
  }

  /// Returns to the sign-in without this page's refusal: both read the same
  /// controller, and a sign-in still mounted beneath would show it.
  void _backToSignIn() {
    controller.clearErrors();
    controller.setEmpty();
    MagicRoute.backTo(MagicStarterConfig.loginRoute());
  }

  Future<void> _submit() async {
    if (!form.validate()) return;
    await controller.doForgotPassword(email: form.get('email'));
  }

  Future<void> _resend(String email) async {
    await controller.doForgotPassword(email: email);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when a page opened over this one closes again: its quiet reset of
    // the shared controller sent no notification.
    ModalRoute.isCurrentOf(context);

    // Once a link went out the page stays on the result: a resend in flight
    // or refused keeps the address, the countdown and the actions in place.
    if (controller.resetLinkEmail case final String sentTo) {
      return _buildSent(context, sentTo, errorMessage: _resendError());
    }

    return controller.renderState(
      // A success always leaves an address, taken above.
      (_) => _buildForm(context),
      onEmpty: _buildForm(context),
      // The form stays while the request runs, its button busy.
      onLoading: _buildForm(context),
      onError: (message) => _buildForm(context, errorMessage: message),
    );
  }

  /// The refusal of the last resend: the status message the form would show,
  /// or the first field error of a 422 that carried no message.
  String? _resendError() {
    if (controller.isError) return controller.rxStatus.message;

    return controller.firstError;
  }

  Widget _buildSent(
    BuildContext context,
    String email, {
    String? errorMessage,
  }) {
    final authTheme = MagicStarter.authTheme;
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      errorMessage: errorMessage,
      child: WDiv(
        className: 'w-full flex flex-col items-stretch',
        children: [
          WDiv(
            className: authTheme.sentBodyClassName,
            children: [
              WDiv(
                className: authTheme.sentMarkClassName,
                child: WIcon(
                  authTheme.sentMarkIcon,
                  className: authTheme.sentMarkIconClassName,
                ),
              ),
              WText(
                trans('auth.reset_link_sent_title'),
                className:
                    authTheme.sentTitleClassName ?? authTheme.titleClassName,
              ),
              WText(
                trans('auth.reset_link_sent_to'),
                className: authTheme.sentNoteClassName,
              ),
              WText(
                magicStarterMaskEmail(email),
                className: authTheme.sentEmailClassName,
              ),
              WText(
                trans('auth.reset_link_expires', {
                  'minutes':
                      '${MagicStarterConfig.passwordResetLinkExpiresMinutes()}',
                }),
                className: authTheme.sentNoteClassName,
              ),
              WText(
                trans('auth.reset_link_junk_hint'),
                className: authTheme.sentHintClassName,
              ),
            ],
          ),
          const WSpacer(className: 'h-6'),
          // The container's `items-*` sets the buttons' width: Wind stretches
          // only a Wind child, so each button sits in a bare WDiv.
          WDiv(
            className: authTheme.sentActionsClassName,
            children: [
              WDiv(
                child: MSButton(
                  onPressed: _backToSignIn,
                  // A remote has nothing focused when the page replaces the
                  // form, so Select would do nothing until an arrow key.
                  autofocus: true,
                  size: ButtonSize.lg,
                  className:
                      authTheme.sentPrimaryButtonClassName ??
                      MagicStarter.formTheme.primaryButtonClassName,
                  child: WText(
                    trans('auth.back_to_login'),
                    className: 'text-center',
                  ),
                ),
              ),
              WDiv(child: _buildResend(email)),
            ],
          ),
          if (footerSlot != null) ...[
            const WSpacer(className: 'h-4'),
            footerSlot,
          ],
        ],
      ),
    );
  }

  // The one part that moves every second, so the only part a tick rebuilds.
  Widget _buildResend(String email) {
    final isLoading = controller.isLoading;

    return ValueListenableBuilder<int>(
      valueListenable: controller.resendCountdown,
      builder: (context, seconds, _) => MSButton(
        onPressed: () => _resend(email),
        intent: ButtonIntent.ghost,
        size: ButtonSize.lg,
        isLoading: isLoading,
        disabled: seconds > 0,
        className: MagicStarter.authTheme.resendButtonClassName,
        child: WText(
          seconds > 0
              ? trans('auth.resend_reset_link_in', {
                  'time': magicStarterWaitClock(seconds),
                })
              : trans('auth.resend_reset_link'),
          className: 'text-center',
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, {String? errorMessage}) {
    final isLoading = controller.isLoading;
    final headerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans('auth.forgot_password_title'),
      subtitle: trans('auth.forgot_password_subtitle'),
      errorMessage: errorMessage,
      child: MagicForm(
        formData: form,
        child: WDiv(
          className: 'flex flex-col items-stretch',
          children: [
            if (headerSlot != null) ...[
              headerSlot,
              const WSpacer(className: 'h-4'),
            ],
            WFormInput(
              label: trans('attributes.email'),
              controller: form['email'],
              onSubmitted: (_) => _submit(),
              placeholder: trans('fields.email_placeholder'),
              type: InputType.email,
              autofillHints: const [AutofillHints.email],
              validator: rules([Required(), Email()], field: 'email'),
              className: MagicStarter.formTheme.authInputClassName,
              placeholderClassName: MagicStarter.formTheme.placeholderClassName,
              labelClassName: MagicStarter.formTheme.labelClassName,
            ),
            const WSpacer(className: 'h-6'),
            // The container's `items-*` sets the button's width: Wind
            // stretches only a Wind child, so the button sits in a bare WDiv.
            WDiv(
              className: MagicStarter.authTheme.submitContainerClassName,
              children: [
                WDiv(
                  child: MSButton(
                    isLoading: isLoading,
                    onPressed: _submit,
                    size: ButtonSize.lg,
                    className:
                        MagicStarter.authTheme.submitButtonClassName ??
                        MagicStarter.formTheme.primaryButtonClassName,
                    child: WText(
                      trans('auth.send_reset_link'),
                      className: 'text-center',
                    ),
                  ),
                ),
              ],
            ),
            // Keeps the top of the ring off the button, which has its colour.
            const WSpacer(className: 'h-1'),
            magicStarterTouchTarget(
              WAnchor(
                onTap: _backToSignIn,
                child: WDiv(
                  className: MagicStarter.authTheme.linkRowClassName,
                  // The rest of the gap is the padding inside the ring, for a
                  // thumb.
                  child: WDiv(
                    className:
                        '${MagicStarter.formTheme.focusRingOf(context)} py-3',
                    child: WText(
                      trans('auth.back_to_login'),
                      className: MagicStarter.formTheme.linkClassName,
                    ),
                  ),
                ),
              ),
            ),
            if (footerSlot != null) ...[
              const WSpacer(className: 'h-4'),
              footerSlot,
            ],
          ],
        ),
      ),
    );
  }
}
