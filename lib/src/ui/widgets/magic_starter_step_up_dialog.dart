import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../contracts/magic_starter_social_auth.dart';
import '../../configuration/magic_starter_theme.dart';
import '../../facades/magic_starter.dart';
import '../../support/code_surface.dart';
import '../../support/refusal_message.dart';
import '../../support/social_failure_message.dart';
import '../components/button/index.dart';
import '../components/confirm_dialog/confirm_dialog.dart';
import '../components/dialog/dialog.dart';
import '../components/dialog/modal_presenter.dart';
import '../components/page_header/tap_area.dart';

/// Asks an account with no password to prove who is calling.
///
/// The backend takes a TOTP `code` when two-factor is confirmed, or a
/// `confirmation_token` minted by re-authenticating with a linked provider or
/// by a one-time code sent to the account's own address. This dialog offers
/// what the signed-in user can send: a code field for a 2FA account, or a
/// "Send Code" button when the user resource names an
/// `identity_code_channel`, and one "Confirm with `<provider>`" row per active
/// linked account (one with no `revoked_at`) that the social login bridge
/// offers. With none of them it shows only the `social.step_up_required`
/// sentence.
///
/// A proof is minted per attempt and never kept: [onProof] receives each one,
/// a provider row asks the bridge again on every tap, and a refused token
/// needs a new one-time code, since a confirmation token is single use.
///
/// Returns the proof (`{code}` or `{confirmation_token}`) or `null` when the
/// user cancels.
class MagicStarterStepUpDialog extends StatefulWidget {
  /// Optional custom title. Defaults to `trans('social.confirm_identity')`.
  final String? title;

  /// Optional custom description. Defaults to
  /// `trans('social.step_up_required')`.
  final String? description;

  /// The proofs the server takes, narrowing what the user's own data offers.
  ///
  /// `null` leaves the dialog to the user's data; a list (the `accepts` of a
  /// `step_up_required` refusal) limits it to those proofs, and a later value
  /// takes effect while the dialog is open.
  final ValueListenable<List<String>?>? accepts;

  /// Called with each proof the user produces. Return null on success (the
  /// dialog closes with that proof) or an error string to show inline and
  /// stay open. Without it the first proof closes the dialog.
  final Future<String?> Function(Map<String, String> proof)? onProof;

  /// Visual variant that controls the confirm button colour.
  final ConfirmDialogVariant variant;

  const MagicStarterStepUpDialog({
    super.key,
    this.title,
    this.description,
    this.accepts,
    this.onProof,
    this.variant = ConfirmDialogVariant.primary,
  });

  /// Shows the dialog and resolves to the proof, or `null` on cancel.
  static Future<Map<String, String>?> show(
    BuildContext context, {
    String? title,
    String? description,
    ValueListenable<List<String>?>? accepts,
    Future<String?> Function(Map<String, String> proof)? onProof,
    ConfirmDialogVariant variant = ConfirmDialogVariant.primary,
  }) {
    return ModalPresenter.show<Map<String, String>>(
      context,
      dismissible: false,
      builder: (_) => MagicStarterStepUpDialog(
        title: title,
        description: description,
        accepts: accepts,
        onProof: onProof,
        variant: variant,
      ),
    );
  }

  @override
  State<MagicStarterStepUpDialog> createState() =>
      _MagicStarterStepUpDialogState();
}

class _MagicStarterStepUpDialogState extends State<MagicStarterStepUpDialog> {
  static const _codeProof = 'code';
  static const _tokenProof = 'confirmation_token';

  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;

  /// Whether the user is still inside a provider's own flow. Cancel stays
  /// available then: on the web a closed popup only fails after a long
  /// timeout, and a dialog that cannot be dismissed meanwhile is stuck.
  bool _awaitingProvider = false;

  /// Whether a one-time code is on its way and unspent, so its field shows.
  bool _identityCodeSent = false;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  /// Whether the user can answer with a code: the server's word when it has
  /// spoken, else whether the user has two-factor on.
  bool _offersCode(List<String>? accepts) {
    if (accepts != null) return accepts.contains(_codeProof);

    return Auth.user()?.get<bool>('two_factor_enabled') ?? false;
  }

  /// The account's own address a one-time code can go to, as the request
  /// field and its value, or `null` when the backend names no channel. The
  /// authenticator's code stands in for it on a two-factor account.
  MapEntry<String, String>? _identityCodeRecipient(List<String>? accepts) {
    if (_offersCode(accepts)) return null;
    if (accepts != null && !accepts.contains(_tokenProof)) return null;

    final user = Auth.user();
    final channel = user?.get<String>('identity_code_channel');
    if (channel != 'email' && channel != 'phone') return null;

    final address = user?.get<String>(channel!) ?? '';

    return address.isEmpty ? null : MapEntry(channel!, address);
  }

  /// The linked providers the user can re-authenticate with here: active
  /// links the bridge offers, in the bridge's display order.
  List<String> _offeredProviders(List<String>? accepts) {
    final bridge = MagicStarter.socialAuth;
    if (bridge == null) return const [];
    if (accepts != null && !accepts.contains(_tokenProof)) return const [];

    final linked = <String>{
      for (final account
          in Auth.user()?.get<List<dynamic>>('social_accounts') ?? const [])
        if ((account as Map<String, dynamic>)['revoked_at'] == null)
          account['provider'] as String,
    };

    return [
      for (final provider in bridge.providers())
        if (linked.contains(provider)) provider,
    ];
  }

  Future<void> _submitCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    await _conclude({_codeProof: code});
  }

  /// Sends a one-time code to [recipient]; a resend empties the field, since
  /// the new code replaces the one before it.
  Future<void> _sendIdentityCode(MapEntry<String, String> recipient) async {
    final response = await _post('/auth/otp/send', {
      recipient.key: recipient.value,
    }, fallback: 'magic_starter.otp.send_error');
    if (response == null || !mounted) return;

    _codeController.clear();
    setState(() {
      _isLoading = false;
      _identityCodeSent = true;
    });
  }

  /// Trades the typed one-time code for a confirmation token and submits it.
  Future<void> _submitIdentityCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;

    final response = await _post('/user/confirm-identity', {
      'code': code,
    }, fallback: 'magic_starter.otp.verify_error');
    if (response == null || !mounted) return;

    // A captive portal answers 200 with a page of its own.
    final data = response['data'];
    final token = data is Map ? data[_tokenProof] : null;
    if (token is! String) {
      setState(() {
        _isLoading = false;
        _errorMessage = trans('magic_starter.otp.verify_error');
      });
      return;
    }

    final accepted = await _conclude({_tokenProof: token});
    if (accepted || !mounted) return;

    // The refused token spent the code, so the next attempt needs a new one.
    _codeController.clear();
    setState(() => _identityCodeSent = false);
  }

  /// Posts [data] with the dialog busy. Answers the response with the dialog
  /// still busy, or shows the failure inline and answers `null`; [fallback]
  /// is the key of the sentence for a refusal that carries none.
  Future<MagicResponse?> _post(
    String path,
    Map<String, String> data, {
    required String fallback,
  }) async {
    if (_isLoading) return null;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    String error;
    try {
      final response = await Http.post(path, data: data);
      if (response.successful) return response;

      error = refusalMessage(response, fallback: trans(fallback));
    } catch (e, stackTrace) {
      Log.error('[MagicStarterStepUpDialog._post] $path $e\n$stackTrace');
      error = trans('errors.unexpected');
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _errorMessage = error;
      });
    }

    return null;
  }

  /// Re-authenticates with [provider] and submits the token it yields.
  Future<void> _confirmWith(String provider) async {
    if (_isLoading) return;

    // 1. Ask the bridge before anything is awaited: on the web the provider
    //    popup only opens inside the user's tap.
    final pending = MagicStarter.socialAuth!.confirm(provider);

    setState(() {
      _isLoading = true;
      _awaitingProvider = true;
      _errorMessage = null;
    });

    // 2. A cancelled flow shows nothing; any other failure is shown inline.
    //    A result that lands after the dialog closed has no one to tell.
    final String token;
    try {
      token = await pending;
    } on MagicStarterSocialException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _awaitingProvider = false;
        _errorMessage = e.cancelled ? null : socialFailureMessage(e);
      });
      return;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterStepUpDialog._confirmWith] $e\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _awaitingProvider = false;
        _errorMessage = trans('errors.unexpected');
      });
      return;
    }

    if (!mounted) return;
    setState(() => _awaitingProvider = false);
    await _conclude({_tokenProof: token});
  }

  /// Hands [proof] to [MagicStarterStepUpDialog.onProof] and closes on
  /// success, or shows the refusal and stays open for a fresh proof. Answers
  /// whether the proof was taken.
  Future<bool> _conclude(Map<String, String> proof) async {
    final error = await widget.onProof?.call(proof);

    if (!mounted) return error == null;

    if (error != null) {
      setState(() {
        _isLoading = false;
        _errorMessage = error;
      });
      return false;
    }

    Navigator.of(context).pop(proof);

    return true;
  }

  /// Whether Cancel works: not while a request is in flight, but yes while
  /// only a provider's flow is.
  bool get _canCancel => !_isLoading || _awaitingProvider;

  void _onCancel() {
    if (!_canCancel) return;
    Navigator.of(context).pop();
  }

  String _resolveConfirmClassName() {
    final theme = MagicStarter.manager.modalTheme;

    return switch (widget.variant) {
      ConfirmDialogVariant.primary => theme.primaryButtonClassName,
      ConfirmDialogVariant.danger => theme.dangerButtonClassName,
      ConfirmDialogVariant.warning => theme.warningButtonClassName,
    };
  }

  @override
  Widget build(BuildContext context) {
    final accepts = widget.accepts;

    return codeSurface(
      accepts == null
          ? _buildDialog(null)
          : ValueListenableBuilder<List<String>?>(
              valueListenable: accepts,
              builder: (context, narrowed, _) => _buildDialog(narrowed),
            ),
    );
  }

  Widget _buildDialog(List<String>? accepts) {
    final theme = MagicStarter.manager.modalTheme;
    final offersCode = _offersCode(accepts);
    final providers = _offeredProviders(accepts);
    final recipient = _identityCodeRecipient(accepts);
    final entersIdentityCode = recipient != null && _identityCodeSent;
    final offersNothing = !offersCode && recipient == null && providers.isEmpty;

    final Widget dialog = MSDialog(
      title: widget.title ?? trans('social.confirm_identity'),
      description: widget.description ?? trans('social.step_up_required'),
      body: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          // A custom description hides the sentence that explains an empty
          // dialog, so it is repeated here.
          if (offersNothing && widget.description != null)
            WText(
              trans('social.step_up_required'),
              className: theme.descriptionClassName,
            ),
          if (offersCode)
            _buildCodeField(
              label: trans('profile.two_factor_code_label'),
              placeholder: trans('profile.two_factor_code_placeholder'),
            ),
          if (recipient != null) ..._buildIdentityCode(recipient),
          if (providers.isNotEmpty)
            WDiv(
              className: 'flex flex-col items-stretch gap-3',
              children: [
                for (final provider in providers) _buildProviderRow(provider),
              ],
            ),
          if (_errorMessage != null)
            WText(_errorMessage!, className: theme.errorClassName),
        ],
      ),
      footerBuilder: (_) => WDiv(
        className: 'flex flex-row w-full justify-end gap-2 wrap',
        children: [
          _buildCancel(theme),
          if (offersCode || entersIdentityCode)
            WButton(
              onTap: _isLoading
                  ? null
                  : (offersCode ? _submitCode : _submitIdentityCode),
              isLoading: _isLoading,
              className: _resolveConfirmClassName(),
              child: WText(trans('common.confirm')),
            ),
        ],
      ),
    );

    // Back follows Cancel: off while a proof is being checked.
    return PopScope(canPop: _canCancel, child: dialog);
  }

  /// Cancel, with a tap area of 48 x 48 around the drawn button on a phone.
  /// `magicStarterTouchTarget` adds none on iOS, where this button is under 44.
  Widget _buildCancel(MagicStarterModalTheme theme) {
    final Widget cancel = WAnchor(
      onTap: _canCancel ? _onCancel : null,
      child: WDiv(
        className: theme.secondaryButtonClassName,
        child: WText(trans('common.cancel')),
      ),
    );

    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS ||
      TargetPlatform.android => WDiv(child: MSTapTarget(child: cancel)),
      _ => cancel,
    };
  }

  Widget _buildCodeField({required String label, required String placeholder}) {
    return WFormInput(
      controller: _codeController,
      label: label,
      placeholder: placeholder,
      type: InputType.number,
      labelClassName: 'text-sm font-medium text-fg mb-1',
      className:
          '${MagicStarter.manager.modalTheme.inputClassName} '
          'error:border-red-500',
    );
  }

  /// The send button, then the field for the code it sent and a resend.
  List<Widget> _buildIdentityCode(MapEntry<String, String> recipient) {
    if (!_identityCodeSent) {
      return [
        MSButton(
          onPressed: _isLoading ? null : () => _sendIdentityCode(recipient),
          intent: ButtonIntent.secondary,
          size: ButtonSize.md,
          className: MagicStarter.formTheme.secondaryButtonClassName,
          child: WText(trans('magic_starter.otp.send_code_button')),
        ),
      ];
    }

    return [
      WText(
        recipient.key == 'email'
            ? trans('magic_starter.otp.email_code_subtitle', {
                'email': recipient.value,
              })
            : trans('magic_starter.otp.code_subtitle'),
        className: MagicStarter.manager.modalTheme.descriptionClassName,
      ),
      _buildCodeField(
        label: trans('magic_starter.otp.code_label'),
        placeholder: trans('fields.otp_placeholder'),
      ),
      WAnchor(
        onTap: () => _sendIdentityCode(recipient),
        isDisabled: _isLoading,
        child: WDiv(
          className: MagicStarter.formTheme.focusRingOf(context),
          child: WText(
            trans('magic_starter.otp.resend_link'),
            className: MagicStarter.formTheme.linkClassName,
          ),
        ),
      ),
    ];
  }

  Widget _buildProviderRow(String provider) {
    final bridge = MagicStarter.socialAuth!;

    return MSButton(
      onPressed: _isLoading ? null : () => _confirmWith(provider),
      intent: ButtonIntent.secondary,
      size: ButtonSize.md,
      className: MagicStarter.formTheme.secondaryButtonClassName,
      child: WDiv(
        className: 'flex flex-row items-center justify-center gap-2',
        children: [
          bridge.icon(provider),
          // Wraps at large text, where one line is wider than the button.
          WText(
            trans('social.confirm_with', {'provider': bridge.label(provider)}),
            className: 'flex-initial text-center',
          ),
        ],
      ),
    );
  }
}
