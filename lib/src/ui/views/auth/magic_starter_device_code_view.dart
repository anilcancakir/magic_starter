import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show
        ButtonIntent,
        ButtonSize,
        MSButton,
        MSSpinner,
        MagicStarterTokens,
        SpinnerSize;
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_device_code_controller.dart';
import '../../../http/controllers/magic_starter_guest_auth_controller.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The device-code sign-in page (`/auth/device`), made to be read from a sofa.
///
/// Opens by asking [MagicStarterDeviceCodeController.start] for a code, once.
/// While it waits it shows the code big and plain, the verification address
/// plain, a QR code of the address with the code in it, and the time the code
/// has left. A code that is declined, expired or never issued turns the page
/// into that message with "Get a new code": nothing is issued again unless the
/// viewer presses it. "Sign in with email" (and "Continue as guest" when guest
/// sign-in is on) stay in reach in every state.
///
/// Leaving the page stops the poll.
class MagicStarterDeviceCodeView
    extends MagicStatefulView<MagicStarterDeviceCodeController> {
  const MagicStarterDeviceCodeView({super.key});

  @override
  State<MagicStarterDeviceCodeView> createState() =>
      _MagicStarterDeviceCodeViewState();
}

class _MagicStarterDeviceCodeViewState
    extends
        MagicStatefulViewState<
          MagicStarterDeviceCodeController,
          MagicStarterDeviceCodeView
        > {
  // The first request notifies the controller's listeners, which cannot happen
  // inside this frame: it starts after it.
  @override
  void onInit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.start();
    });
  }

  @override
  void onClose() => controller.cancel();

  // A host theme without the foreground aliases would have Wind drop a bare
  // `text-fg`; the role falls back to the shipped pair there.
  String get _fg =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), 'text-fg');

  String get _fgMuted =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), 'text-fg-muted');

  @override
  Widget build(BuildContext context) {
    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.device_code'),
      subtitle: trans('magic_starter.device_code.subtitle'),
      child: WDiv(
        className: 'w-full flex flex-col items-center gap-6',
        children: [
          switch (controller.status) {
            MagicStarterDeviceCodeStatus.issuing => _buildIssuing(),
            MagicStarterDeviceCodeStatus.waiting => _buildWaiting(),
            MagicStarterDeviceCodeStatus.denied => _buildRetry(
              'magic_starter.device_code.denied',
            ),
            MagicStarterDeviceCodeStatus.expired => _buildRetry(
              'magic_starter.device_code.expired',
            ),
            MagicStarterDeviceCodeStatus.failed => _buildRetry(
              'magic_starter.device_code.failed',
            ),
          },
          _buildAlternatives(),
        ],
      ),
    );
  }

  Widget _buildIssuing() {
    return const WDiv(
      className: 'flex flex-col items-center py-4',
      child: MSSpinner(size: SpinnerSize.lg),
    );
  }

  // From `md` up the QR sits beside the code: a television is a wide, short
  // screen (1280 by 720 logical points under a 1.5x scale), and stacked the
  // code, QR, address and actions run past its bottom edge.
  Widget _buildWaiting() {
    return WDiv(
      className:
          'w-full flex flex-col md:flex-row items-center justify-center gap-6',
      children: [
        // The quiet zone and the white ground stay on a dark theme: a QR code
        // inverted by the theme is one a phone camera cannot read.
        WDiv(
          className:
              'p-3 bg-white dark:bg-white rounded-xl border border-gray-200 '
              'dark:border-gray-200',
          child: WDiv(
            className: 'w-44 h-44',
            child: PrettyQrView.data(
              data: controller.verificationUriComplete!,
              errorCorrectLevel: QrErrorCorrectLevel.M,
            ),
          ),
        ),
        WDiv(
          className: 'flex flex-col items-center md:items-start gap-3',
          children: [
            WText(
              controller.userCode!,
              className: 'text-4xl font-mono font-bold tracking-widest $_fg',
            ),
            WDiv(
              className: 'flex flex-col items-center md:items-start gap-1',
              children: [
                WText(
                  trans('magic_starter.device_code.url_label'),
                  className: 'text-sm $_fgMuted',
                ),
                WText(
                  controller.verificationUri!,
                  className: 'text-lg font-medium $_fg',
                ),
              ],
            ),
            WText(
              trans('magic_starter.device_code.expires_in', {
                'time': _clock(controller.secondsRemaining),
              }),
              className: 'text-sm $_fgMuted',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRetry(String messageKey) {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        WText(trans(messageKey), className: 'text-center $_fg'),
        MSButton(
          onPressed: controller.start,
          size: ButtonSize.lg,
          className: MagicStarter.formTheme.primaryButtonClassName,
          child: WText(
            trans('magic_starter.device_code.new_code_button'),
            className: 'text-center',
          ),
        ),
      ],
    );
  }

  Widget _buildAlternatives() {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-3',
      children: [
        MSButton(
          onPressed: controller.useEmail,
          intent: ButtonIntent.secondary,
          size: ButtonSize.lg,
          className: 'w-full',
          child: WText(
            trans('magic_starter.device_code.email_button'),
            className: 'text-center',
          ),
        ),
        if (MagicStarterConfig.hasGuestAuthFeatures())
          MSButton(
            onPressed: MagicStarterGuestAuthController.instance.doGuestLogin,
            intent: ButtonIntent.secondary,
            size: ButtonSize.md,
            className: MagicStarter.authTheme.guestButtonClassName,
            child: WText(
              trans('magic_starter.auth.continue_as_guest'),
              className: 'text-center',
            ),
          ),
      ],
    );
  }

  /// [seconds] as `m:ss`.
  static String _clock(int seconds) {
    final String rest = '${seconds % 60}'.padLeft(2, '0');

    return '${seconds ~/ 60}:$rest';
  }
}
