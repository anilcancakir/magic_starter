import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../facades/magic_starter.dart';
import '../../support/code_surface.dart';
import '../components/button/index.dart';
import '../components/dialog/dialog.dart';
import '../components/dialog/modal_presenter.dart';
import 'magic_starter_refusal_text.dart';

/// A multi-step wizard modal widget for Two-Factor Authentication (2FA) setup.
///
/// Handles displaying the QR code, confirming the initial OTP, and subsequently
/// displaying the generated recovery codes.
class MagicStarterTwoFactorModal extends StatefulWidget {
  /// The setup data provided by the backend (contains secret, qr_svg, and recovery_codes).
  final Map<String, dynamic> setupData;

  /// Callback invoked when the user submits an OTP to confirm setup.
  ///
  /// Must return `true` if the code was valid and setup succeeded, `false` otherwise.
  final Future<bool> Function(String code) onConfirm;

  /// Why the last code was refused, read right after [onConfirm] answered
  /// `false`. `null`, or no callback, reads as a wrong code
  /// (`profile.two_factor.invalid_code`).
  final String? Function()? refusal;

  const MagicStarterTwoFactorModal({
    super.key,
    required this.setupData,
    required this.onConfirm,
    this.refusal,
  });

  /// Helper method to display the 2FA setup modal.
  ///
  /// Returns a `Future<bool>` which resolves to `true` once [onConfirm] has
  /// accepted a code, however the modal is closed afterwards (Done, a scrim
  /// tap, back, a drag down): the server enabled two-factor at that point, and
  /// the caller must not report it as off. Before that it resolves `false`.
  ///
  /// Closed while a code is still being checked (a sheet dragged down), the
  /// Future resolves only when that [onConfirm] call settles, however long it
  /// takes: `true` if it accepted the code, `false` if it refused or threw.
  static Future<bool> show(
    BuildContext context, {
    required Map<String, dynamic> setupData,
    required Future<bool> Function(String code) onConfirm,
    String? Function()? refusal,
  }) {
    bool enabled = false;
    Future<bool>? inFlight;

    return ModalPresenter.show<bool>(
      context,
      builder: (_) => MagicStarterTwoFactorModal(
        setupData: setupData,
        onConfirm: (code) {
          final Future<bool> attempt = onConfirm(code).then((accepted) {
            enabled = accepted || enabled;

            return accepted;
          });
          inFlight = attempt;

          return attempt;
        },
        refusal: refusal,
      ),
    ).then((value) async {
      // A sheet dragged down while a code is being checked closes before the
      // server answers, and the answer decides whether two-factor is on. A
      // failed check enables nothing; the wizard's own handler logs it.
      final Future<bool>? pending = inFlight;
      if (pending != null) {
        await pending.catchError((Object _) => false);
      }

      return (value ?? false) || enabled;
    });
  }

  @override
  State<MagicStarterTwoFactorModal> createState() =>
      _MagicStarterTwoFactorModalState();
}

class _MagicStarterTwoFactorModalState
    extends State<MagicStarterTwoFactorModal> {
  final TextEditingController _otpController = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();

  int _currentStep = 0; // 0 = setup, 1 = recovery codes
  bool _isLoading = false;
  String? _errorMessage;

  static const _footerClassName = 'flex flex-row w-full justify-end gap-2 wrap';

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  /// 1. Shows the required error under an empty field and stops there.
  /// 2. Submits the entered OTP to the caller via [onConfirm].
  /// 3. If successful, advances to the recovery codes step.
  /// 4. If unsuccessful, displays an error message.
  Future<void> _handleConfirm() async {
    if (_isLoading) return;

    // Through the form, which also announces the error; the field alone does not.
    if (!_form.currentState!.validate()) {
      // The refusal of an earlier code says nothing about an empty field.
      setState(() => _errorMessage = null);
      return;
    }

    final code = _otpController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final success = await widget.onConfirm(code);

      if (mounted) {
        if (success) {
          setState(() {
            _currentStep = 1;
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage =
                widget.refusal?.call() ??
                trans('profile.two_factor.invalid_code');
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      Log.error('[MagicStarterTwoFactorModal] Setup failed: $e');
      if (mounted) {
        setState(() {
          _errorMessage = trans('common.error_occurred');
          _isLoading = false;
        });
      }
    }
  }

  void _handleCancel() {
    if (_isLoading) return;
    Navigator.of(context).pop(false);
  }

  void _handleDone() {
    Navigator.of(context).pop(true);
  }

  Widget _buildSetupStep() {
    final theme = MagicStarter.manager.modalTheme;
    final qrSvg = widget.setupData['qr_svg'] as String?;
    final secret = widget.setupData['secret'] as String?;

    return WDiv(
      className: 'flex flex-col gap-5',
      children: [
        WText(
          trans('profile.two_factor_setup_description'),
          className: theme.descriptionClassName,
        ),
        if (qrSvg != null && qrSvg.isNotEmpty)
          WDiv(
            className: 'flex justify-center',
            child: WDiv(
              className: 'p-3 bg-white dark:bg-white rounded-xl border border-gray-200 dark:border-gray-200',
              child: WSvg.string(qrSvg, className: 'preserve-colors w-48 h-48'),
            ),
          ),
        if (secret != null) ...[
          WText(
            trans('profile.two_factor_manual_entry'),
            className: 'text-sm font-medium text-fg',
          ),
          WDiv(
            className: 'w-full bg-surface-container-high rounded-lg px-4 py-3',
            child: WText(
              secret,
              className: 'font-mono text-sm text-fg selectable',
            ),
          ),
        ],
        Form(
          key: _form,
          child: WFormInput(
            controller: _otpController,
            onSubmitted: (_) => _handleConfirm(),
            label: trans('profile.two_factor_code_label'),
            placeholder: trans('profile.two_factor_code_placeholder'),
            type: InputType.number,
            validator: FormValidator.rules([const Required()], field: 'code'),
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            labelClassName: 'text-sm font-medium text-fg mb-1',
            className: '${theme.inputClassName} error:border-red-500',
            errorClassName: theme.errorClassName,
          ),
        ),
        if (_errorMessage != null)
          MagicStarterRefusalText(
            _errorMessage!,
            className: theme.errorClassName,
            tone: '',
          ),
      ],
    );
  }

  Widget _buildSetupFooter() {
    final theme = MagicStarter.manager.modalTheme;

    return WDiv(
      className: _footerClassName,
      children: [
        WAnchor(
          onTap: _isLoading ? null : _handleCancel,
          child: WDiv(
            className: theme.secondaryButtonClassName,
            child: WText(trans('common.cancel')),
          ),
        ),
        WButton(
          onTap: _isLoading ? null : _handleConfirm,
          isLoading: _isLoading,
          className: theme.primaryButtonClassName,
          child: WText(trans('common.confirm')),
        ),
      ],
    );
  }

  Widget _buildRecoveryStep() {
    final theme = MagicStarter.manager.modalTheme;
    final recoveryCodes =
        (widget.setupData['recovery_codes'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    return WDiv(
      className: 'flex flex-col gap-5',
      children: [
        WText(
          trans('profile.two_factor_recovery_codes_description'),
          className: theme.descriptionClassName,
        ),
        WDiv(
          className: 'wrap gap-2',
          children: [
            ...recoveryCodes.map(
              (code) => WDiv(
                className: 'font-mono text-sm bg-surface-container-high text-fg px-2 py-1 rounded',
                child: WText(code),
              ),
            ),
            WDiv(
              className: 'w-full mt-2',
              children: [
                MSButton(
                  onPressed: () async {
                    final codes = recoveryCodes.join('\n');
                    await Clipboard.setData(ClipboardData(text: codes));
                    Magic.toast(trans('profile.copy_recovery_codes_success'));
                  },
                  intent: ButtonIntent.secondary,
                  fullWidth: true,
                  child: WText(
                    trans('profile.two_factor.copy_codes'),
                    className: 'text-center',
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecoveryFooter() {
    final theme = MagicStarter.manager.modalTheme;

    return WDiv(
      className: _footerClassName,
      children: [
        WButton(
          onTap: _handleDone,
          className: theme.primaryButtonClassName,
          child: WText(trans('common.done')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool setup = _currentStep == 0;

    // On the shared MSDialog shell, so the sheet presentation draws the sheet
    // panel here too; each step's actions sit in the sticky footer. Back and a
    // scrim tap follow Cancel, off while a code is being checked.
    return codeSurface(
      PopScope(
        canPop: !_isLoading,
        child: MSDialog(
          title: trans('profile.two_factor_auth'),
          body: setup ? _buildSetupStep() : _buildRecoveryStep(),
          footerBuilder: (_) =>
              setup ? _buildSetupFooter() : _buildRecoveryFooter(),
        ),
      ),
    );
  }
}
