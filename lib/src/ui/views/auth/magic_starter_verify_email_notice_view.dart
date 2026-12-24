import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonIntent, ButtonSize, MSButton;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_auth_controller.dart';
import '../../../http/controllers/magic_starter_profile_controller.dart';
import '../../../middleware/ensure_email_verified.dart';
import '../../widgets/magic_starter_auth_form_card.dart';
import '../settings/security/magic_starter_sessions_view.dart'
    show openAccountDeletion;

/// What the page is waiting for, so only the pressed button spins.
enum _NoticeAction { check, resend, change }

/// The page an account waits at until its email address is proven
/// ([MagicStarterConfig.verifyEmailNoticeRoute]).
///
/// Names the address the link went to in full, because a mistyped one is the
/// usual reason to stand here, and offers "I have confirmed it", the mail
/// again behind [MagicStarterAuthController.verificationResendCountdown],
/// another address, the way back while home is open to the account, support
/// while that feature is on, signing out and deleting the account. The mail and
/// the address follow the Gates `starter.verify-email` and
/// `starter.update-email`.
class MagicStarterVerifyEmailNoticeView
    extends MagicStatefulView<MagicStarterAuthController> {
  const MagicStarterVerifyEmailNoticeView({super.key});

  @override
  State<MagicStarterVerifyEmailNoticeView> createState() =>
      _MagicStarterVerifyEmailNoticeViewState();
}

class _MagicStarterVerifyEmailNoticeViewState
    extends
        MagicStatefulViewState<
          MagicStarterAuthController,
          MagicStarterVerifyEmailNoticeView
        > {
  static const String _viewKey = 'auth.verify_email_notice';

  late final form = MagicFormData({'email': ''}, controller: controller);

  _NoticeAction? _pending;
  bool _isChanging = false;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then. Magic already dropped
    // the validation errors.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
  }

  @override
  void onClose() => form.dispose();

  /// Runs [call] as [action], and answers what it answered.
  Future<bool> _run(_NoticeAction action, Future<bool> Function() call) async {
    if (_pending != null) return false;
    setState(() => _pending = action);

    final bool done = await call();
    if (mounted) setState(() => _pending = null);

    return done;
  }

  Future<void> _check() =>
      _run(_NoticeAction.check, controller.checkVerification);

  Future<void> _resend() =>
      _run(_NoticeAction.resend, controller.resendVerification);

  Future<void> _change() async {
    if (!form.validate()) return;

    final String email = form.get('email').trim();
    final bool changed = await _run(
      _NoticeAction.change,
      () => controller.changeVerificationEmail(email),
    );
    if (!mounted || !changed) return;

    setState(() => _isChanging = false);
  }

  void _toggleChange() {
    controller.clearErrors();
    controller.setEmpty();
    setState(() => _isChanging = !_isChanging);
  }

  /// Gives up on the held page, so a later way home does not end there. Goes
  /// home rather than one page back, since that page may be held too.
  void _back() {
    MagicRouter.instance.pullIntendedUrl();
    controller.leaveFor(MagicStarterConfig.homeRoute());
  }

  Future<void> _deleteAccount() => openAccountDeletion(
    context,
    Magic.findOrPut(MagicStarterProfileController.new),
  );

  @override
  Widget build(BuildContext context) {
    // Rebuild when a page opened over this one closes again: its quiet reset of
    // the shared controller sent no notification.
    ModalRoute.isCurrentOf(context);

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
      title: trans('magic_starter.titles.verify_email_notice'),
      errorMessage: controller.isError ? controller.rxStatus.message : null,
      child: WDiv(
        className: 'w-full flex flex-col items-stretch',
        children: [
          if (header != null) ...[header, const WSpacer(className: 'h-4')],
          WDiv(
            className: authTheme.sentBodyClassName,
            children: [
              WText(
                trans('magic_starter.email_verification.notice_sent_to'),
                className: authTheme.sentNoteClassName,
              ),
              WText(
                controller.verificationEmail ?? '',
                className: authTheme.sentEmailClassName,
              ),
              WText(
                trans('magic_starter.email_verification.notice_hint'),
                className: authTheme.sentHintClassName,
              ),
              if (controller.isVerificationMailSent)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: WText(
                    trans('magic_starter.email_verification.notice_sent'),
                    className: authTheme.sentNoteClassName,
                  ),
                ),
            ],
          ),
          const WSpacer(className: 'h-6'),
          if (_isChanging) _buildChangeForm() else _buildActions(),
          const WSpacer(className: 'h-4'),
          _buildLinks(context),
          if (footer != null) ...[const WSpacer(className: 'h-4'), footer],
        ],
      ),
    );
  }

  Widget _buildActions() {
    final authTheme = MagicStarter.authTheme;

    // The container's `items-*` sets the buttons' width: Wind stretches only a
    // Wind child, so each button sits in a bare WDiv.
    return WDiv(
      className: authTheme.sentActionsClassName,
      children: [
        WDiv(
          child: MSButton(
            onPressed: _check,
            isLoading: _pending == _NoticeAction.check,
            size: ButtonSize.lg,
            className:
                authTheme.sentPrimaryButtonClassName ??
                MagicStarter.formTheme.primaryButtonClassName,
            child: WText(
              trans('magic_starter.email_verification.notice_check'),
              className: 'text-center',
            ),
          ),
        ),
        if (Gate.allows('starter.verify-email')) WDiv(child: _buildResend()),
        if (Gate.allows('starter.update-email'))
          WDiv(
            child: MSButton(
              onPressed: _toggleChange,
              intent: ButtonIntent.ghost,
              size: ButtonSize.lg,
              className: authTheme.resendButtonClassName,
              child: WText(
                trans('magic_starter.email_verification.notice_change'),
                className: 'text-center',
              ),
            ),
          ),
      ],
    );
  }

  // The one part that moves every second, so the only part a tick rebuilds.
  Widget _buildResend() {
    return ValueListenableBuilder<int>(
      valueListenable: controller.verificationResendCountdown,
      builder: (context, seconds, _) => MSButton(
        onPressed: _resend,
        intent: ButtonIntent.ghost,
        size: ButtonSize.lg,
        isLoading: _pending == _NoticeAction.resend,
        disabled: seconds > 0,
        className: MagicStarter.authTheme.resendButtonClassName,
        child: WText(
          seconds > 0
              ? trans('magic_starter.email_verification.notice_resend_in', {
                  'time': _clock(seconds),
                })
              : trans('magic_starter.email_verification.notice_resend'),
          className: 'text-center',
        ),
      ),
    );
  }

  /// [seconds] as `m:ss`.
  static String _clock(int seconds) {
    final String rest = '${seconds % 60}'.padLeft(2, '0');

    return '${seconds ~/ 60}:$rest';
  }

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
              isLoading: _pending == _NoticeAction.change,
              size: ButtonSize.lg,
              className:
                  authTheme.sentPrimaryButtonClassName ??
                  MagicStarter.formTheme.primaryButtonClassName,
              child: WText(
                trans('magic_starter.email_verification.notice_change_submit'),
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

  /// The ways out that need no proven address.
  Widget _buildLinks(BuildContext context) {
    return WDiv(
      className: 'flex flex-row wrap justify-center gap-x-6',
      children: [
        if (!EnsureEmailVerified.holdsHome())
          _buildLink(
            context,
            trans('magic_starter.email_verification.notice_back'),
            _back,
          ),
        if (MagicStarterConfig.hasSupportFeatures())
          _buildLink(
            context,
            trans('magic_starter.titles.support'),
            () => MagicRoute.to(MagicStarterConfig.supportRoute()),
          ),
        _buildLink(context, trans('auth.logout'), MagicStarter.signOut),
        if (Gate.allows('starter.delete-account'))
          _buildLink(
            context,
            trans('magic_starter.profile.delete_account.button'),
            _deleteAccount,
          ),
      ],
    );
  }

  Widget _buildLink(BuildContext context, String label, VoidCallback onTap) {
    return WAnchor(
      onTap: onTap,
      // The padding is part of the link, for a thumb.
      child: WDiv(
        className: 'py-3',
        child: WDiv(
          className: MagicStarter.formTheme.focusRingOf(context),
          child: WText(label, className: MagicStarter.formTheme.linkClassName),
        ),
      ),
    );
  }
}
