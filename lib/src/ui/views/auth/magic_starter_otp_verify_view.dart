import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart' show ButtonSize, MSButton;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_otp_controller.dart';
import '../../../support/wait_clock.dart';
import '../../components/page_header/tap_area.dart';
import '../../theme/magic_starter_tokens.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// Multi-step view for one-time code authentication, by phone or email.
///
/// Renders two distinct steps:
///   - **Step 1** ([OtpStep.phoneInput], which also collects an email): user
///     enters an E.164 phone number or an email address and taps "Send Code" to
///     trigger [MagicStarterOtpController.sendOtp].
///   - **Step 2** ([OtpStep.codeInput]): user enters the 6-digit code and taps
///     "Verify" to trigger [MagicStarterOtpController.verifyOtp]. A "Back" link
///     lets the user return to step 1 via
///     [MagicStarterOtpController.resetToPhoneInput]. "Resend code" is closed
///     and shows the seconds left while
///     [MagicStarterOtpController.resendCountdown] runs.
///
/// Step 1 asks for the channel that is on. With both on it starts on the phone
/// field and a text action switches to the email field and back, dropping what
/// was typed and any error.
///
/// Gated at the route level by [MagicStarterConfig.hasPhoneOtpFeatures] or
/// [MagicStarterConfig.hasEmailOtpFeatures]. Must be registered in the
/// ViewRegistry under the `auth.otp_verify` key.
class MagicStarterOtpVerifyView
    extends MagicStatefulView<MagicStarterOtpController> {
  const MagicStarterOtpVerifyView({super.key});

  @override
  State<MagicStarterOtpVerifyView> createState() =>
      _MagicStarterOtpVerifyViewState();
}

class _MagicStarterOtpVerifyViewState
    extends
        MagicStatefulViewState<
          MagicStarterOtpController,
          MagicStarterOtpVerifyView
        > {
  // -------------------------------------------------------------------------
  // Form state — both forms declared upfront; only the active one is rendered.
  // -------------------------------------------------------------------------

  /// Step 1 form: both recipient fields, of which one is rendered.
  late final _recipientForm = MagicFormData({
    'phone': '',
    'email': '',
  }, controller: controller);

  /// Step 2 form: 6-digit code field.
  late final _codeForm = MagicFormData({'code': ''}, controller: controller);

  /// Whether the viewer switched to the email field while both channels are on.
  bool _useEmail = false;

  /// Moves with [_goBack], so a resend that answers after it leaves the code
  /// typed for the next recipient alone.
  int _attempt = 0;

  bool get _hasBothChannels =>
      MagicStarterConfig.hasPhoneOtpFeatures() &&
      MagicStarterConfig.hasEmailOtpFeatures();

  /// Whether step 1 asks for an email address; the phone field otherwise.
  bool get _asksForEmail =>
      MagicStarterConfig.hasEmailOtpFeatures() &&
      (!MagicStarterConfig.hasPhoneOtpFeatures() || _useEmail);

  // -------------------------------------------------------------------------
  // Lifecycle
  // -------------------------------------------------------------------------

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then. Magic already dropped
    // the validation errors.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
    // A host may have sent the code before it opened this screen: "Back" then
    // returns to the channel it used.
    _useEmail = controller.email != null;
  }

  @override
  void onClose() {
    controller.forgetRecipient();
    _recipientForm.dispose();
    _codeForm.dispose();
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Rebuild when a page opened over this one closes again: its quiet reset of
    // the shared controller sent no notification.
    ModalRoute.isCurrentOf(context);

    // Re-render whenever controller state changes (loading / error / step).
    return MagicStarter.codeSurface(
      controller.renderState(
        (_) => _buildCurrentStep(context),
        onEmpty: _buildCurrentStep(context),
        // The step stays while a request runs, its button showing it: a spinner
        // in its place would drop the field the user is in.
        onLoading: _buildCurrentStep(context),
        onError: (message) => _buildCurrentStep(context, errorMessage: message),
      ),
    );
  }

  /// Delegates to the correct step widget based on [MagicStarterOtpController.step].
  Widget _buildCurrentStep(BuildContext context, {String? errorMessage}) {
    return switch (controller.step) {
      OtpStep.phoneInput => _buildRecipientStep(
        context,
        errorMessage: errorMessage,
      ),
      OtpStep.codeInput => _buildCodeInputStep(
        context,
        errorMessage: errorMessage,
      ),
    };
  }

  // -------------------------------------------------------------------------
  // Step 1: phone or email input
  // -------------------------------------------------------------------------

  /// Builds the recipient entry form wrapped in the guest layout card.
  Widget _buildRecipientStep(BuildContext context, {String? errorMessage}) {
    final isLoading = controller.isLoading;
    final asksForEmail = _asksForEmail;
    final headerSlot = MagicStarter.view.buildSlot(
      'auth.otp_verify',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.otp_verify',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans(
        asksForEmail
            ? 'magic_starter.otp.email_title'
            : 'magic_starter.otp.phone_title',
      ),
      subtitle: trans(
        asksForEmail
            ? 'magic_starter.otp.email_subtitle'
            : 'magic_starter.otp.phone_subtitle',
      ),
      errorMessage: errorMessage,
      child: MagicForm(
        formData: _recipientForm,
        child: WDiv(
          className: 'flex flex-col items-stretch',
          children: [
            if (headerSlot != null) ...[
              headerSlot,
              const WSpacer(className: 'h-4'),
            ],
            if (asksForEmail) _buildEmailInput() else _buildPhoneInput(),
            const WSpacer(className: 'h-6'),
            MSButton(
              isLoading: isLoading,
              onPressed: _submitRecipient,
              size: ButtonSize.lg,
              className: MagicStarter.formTheme.primaryButtonClassName,
              child: WText(
                trans('magic_starter.otp.send_code_button'),
                className: 'text-center',
              ),
            ),
            // Keeps the top of a ring off the button, which has its colour.
            const WSpacer(className: 'h-1'),
            if (_hasBothChannels)
              magicStarterTouchTarget(
                WAnchor(
                  onTap: _switchChannel,
                  isDisabled: isLoading,
                  child: WDiv(
                    className: 'flex flex-row justify-center',
                    // The gap around the link is the padding inside its ring.
                    child: WDiv(
                      className:
                          '${MagicStarter.formTheme.focusRingOf(context)} py-3',
                      child: WText(
                        trans(
                          asksForEmail
                              ? 'magic_starter.otp.use_phone'
                              : 'magic_starter.otp.use_email',
                        ),
                        className: MagicStarter.formTheme.linkClassName,
                      ),
                    ),
                  ),
                ),
              ),
            magicStarterTouchTarget(
              WAnchor(
                onTap: () => MagicRoute.backTo(MagicStarterConfig.loginRoute()),
                child: WDiv(
                  className: 'flex flex-row justify-center',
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

  // The two fields carry their own keys, so a switch never hands one field's
  // state (its validation message) to the other.
  Widget _buildPhoneInput() {
    return WFormInput(
      key: const ValueKey<String>('otp-phone'),
      label: trans('attributes.phone'),
      controller: _recipientForm['phone'],
      onSubmitted: (_) => _submitRecipient(),
      placeholder: trans('fields.phone_placeholder'),
      type: InputType.text,
      validator: rules([Required()], field: 'phone'),
      className: MagicStarter.formTheme.authInputClassName,
      placeholderClassName: MagicStarter.formTheme.placeholderClassName,
      labelClassName: MagicStarter.formTheme.labelClassName,
    );
  }

  Widget _buildEmailInput() {
    return WFormInput(
      key: const ValueKey<String>('otp-email'),
      label: trans('attributes.email'),
      controller: _recipientForm['email'],
      onSubmitted: (_) => _submitRecipient(),
      placeholder: trans('fields.email_placeholder'),
      type: InputType.email,
      autofillHints: const [AutofillHints.username, AutofillHints.email],
      validator: rules([Required(), Email()], field: 'email'),
      className: MagicStarter.formTheme.authInputClassName,
      placeholderClassName: MagicStarter.formTheme.placeholderClassName,
      labelClassName: MagicStarter.formTheme.labelClassName,
    );
  }

  // -------------------------------------------------------------------------
  // Step 2: code input
  // -------------------------------------------------------------------------

  /// Builds the 6-digit code entry form wrapped in the guest layout card.
  Widget _buildCodeInputStep(BuildContext context, {String? errorMessage}) {
    final isLoading = controller.isLoading;
    final email = controller.email;
    final headerSlot = MagicStarter.view.buildSlot(
      'auth.otp_verify',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.otp_verify',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans(
        email == null
            ? 'magic_starter.otp.code_title'
            : 'magic_starter.otp.email_code_title',
      ),
      subtitle: email == null
          ? trans('magic_starter.otp.code_subtitle')
          : trans('magic_starter.otp.email_code_subtitle', {'email': email}),
      errorMessage: errorMessage,
      child: MagicForm(
        formData: _codeForm,
        child: WDiv(
          className: 'flex flex-col items-stretch',
          children: [
            if (headerSlot != null) ...[
              headerSlot,
              const WSpacer(className: 'h-4'),
            ],
            WFormInput(
              label: trans('magic_starter.otp.code_label'),
              controller: _codeForm['code'],
              onSubmitted: (_) => _submitCode(),
              placeholder: trans('fields.otp_placeholder'),
              type: InputType.number,
              inputFormatters: [LengthLimitingTextInputFormatter(6)],
              validator: rules([Required(), Min(6), Max(6)], field: 'code'),
              className: MagicStarter.formTheme.authInputClassName,
              placeholderClassName: MagicStarter.formTheme.placeholderClassName,
              labelClassName: MagicStarter.formTheme.labelClassName,
            ),
            const WSpacer(className: 'h-6'),
            MSButton(
              isLoading: isLoading,
              onPressed: _submitCode,
              size: ButtonSize.lg,
              className: MagicStarter.formTheme.primaryButtonClassName,
              child: WText(
                trans('magic_starter.otp.verify_button'),
                className: 'text-center',
              ),
            ),
            const WSpacer(className: 'h-1'),
            _buildResend(context),
            magicStarterTouchTarget(
              WAnchor(
                onTap: _goBack,
                child: WDiv(
                  className: 'flex flex-row justify-center',
                  child: WDiv(
                    className:
                        '${MagicStarter.formTheme.focusRingOf(context)} py-3',
                    child: WText(
                      trans('magic_starter.otp.back_button'),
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

  // The one part that moves every second, so the only part a tick rebuilds.
  Widget _buildResend(BuildContext context) {
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );
    final isLoading = controller.isLoading;
    final String ring = MagicStarter.formTheme.focusRingOf(context);

    return ValueListenableBuilder<int>(
      valueListenable: controller.resendCountdown,
      builder: (context, seconds, _) => magicStarterTouchTarget(
        WAnchor(
          onTap: _resendCode,
          isDisabled: isLoading || seconds > 0,
          // The ring goes on the row, not around the text: the text's hover:
          // reads the nearest anchor, and a wrapper of its own would shrink the
          // hover area from the row to the glyphs.
          child: WDiv(
            className: 'flex flex-row justify-center $ring py-3',
            child: WText(
              seconds > 0
                  ? trans('magic_starter.otp.resend_link_in', {
                      'time': magicStarterWaitClock(seconds),
                    })
                  : trans('magic_starter.otp.resend_link'),
              // `flex-1` bounds the label, so a long one wraps in the row.
              className:
                  'flex-1 text-center text-sm font-medium text-fg-muted '
                  '${MagicStarterTokens.withVariant('hover', brand)} '
                  'disabled:opacity-50',
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  /// Validates the recipient form and invokes
  /// [MagicStarterOtpController.sendOtp].
  Future<void> _submitRecipient() async {
    if (!_recipientForm.validate()) return;

    if (_asksForEmail) {
      await controller.sendOtp(email: _recipientForm.get('email'));
    } else {
      await controller.sendOtp(phone: _recipientForm.get('phone'));
    }
  }

  /// Validates the code form and invokes [MagicStarterOtpController.verifyOtp].
  ///
  /// The recipient is the one the controller stored in [_submitRecipient].
  Future<void> _submitCode() async {
    if (!_codeForm.validate()) return;
    await controller.verifyOtp(code: _codeForm.get('code'));
    // The code is spent: typed again it could only be refused.
    if (mounted &&
        controller.lastFailure == MagicStarterOtpFailure.notCompleted) {
      _codeForm.set('code', '');
    }
  }

  /// Swaps the recipient field, leaving no value or error of the other channel.
  void _switchChannel() {
    _recipientForm.set('phone', '');
    _recipientForm.set('email', '');
    _codeForm.set('code', '');
    controller.clearErrors();
    controller.setEmpty();
    setState(() => _useEmail = !_useEmail);
  }

  /// Returns to step 1, leaving no code of the recipient that was given up.
  void _goBack() {
    controller.resetToPhoneInput();
    if (controller.step == OtpStep.codeInput) return;

    _attempt++;
    _codeForm.set('code', '');
  }

  /// Sends a new code to the recipient of the last one, from the code step: a
  /// refusal (a resend within the server's cooldown) leaves the code field and
  /// the code that still works in it.
  Future<void> _resendCode() async {
    final int attempt = _attempt;
    await controller.sendOtp(
      phone: controller.phoneNumber,
      email: controller.email,
    );
    if (!mounted || attempt != _attempt || controller.isError) return;
    _codeForm.set('code', '');
  }
}
