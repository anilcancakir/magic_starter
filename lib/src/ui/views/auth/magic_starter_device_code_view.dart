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
  /// A window shorter than this draws the waiting state tighter: a television
  /// is 720 logical points high, and at full size the code, QR, address and
  /// both actions run past its bottom edge under a host's header.
  static const double _shortScreenHeight = 800;

  /// The card width from which the QR fits beside a code-wide text column.
  static const double _besideMinWidth = 400;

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
    final bool compact = MediaQuery.sizeOf(context).height < _shortScreenHeight;

    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.device_code'),
      subtitle: trans('magic_starter.device_code.subtitle'),
      child: WDiv(
        className:
            'w-full flex flex-col items-center ${compact ? 'gap-4' : 'gap-6'}',
        children: [
          switch (controller.status) {
            MagicStarterDeviceCodeStatus.issuing => _buildIssuing(),
            MagicStarterDeviceCodeStatus.waiting => _buildWaiting(compact),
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

  // The QR sits beside the code when the card is wide enough for both, which
  // is measured here rather than read off a breakpoint: a breakpoint reads the
  // window, and a 1280 wide window can hold a 480 wide guest card.
  Widget _buildWaiting(bool compact) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool beside = constraints.maxWidth >= _besideMinWidth;
        final String align = beside ? 'items-start' : 'items-center';

        return WDiv(
          className: beside
              ? 'w-full flex flex-row items-center ${compact ? 'gap-4' : 'gap-6'}'
              : 'w-full flex flex-col items-center ${compact ? 'gap-4' : 'gap-6'}',
          children: [
            _buildQr(compact),
            WDiv(
              className:
                  '${beside ? 'flex-1 ' : ''}flex flex-col $align '
                  '${compact ? 'gap-2' : 'gap-3'}',
              children: [
                WText(
                  controller.userCode!,
                  className:
                      '${compact ? 'text-3xl' : 'text-4xl'} font-mono '
                      'font-bold tracking-widest $_fg',
                ),
                WDiv(
                  className: 'flex flex-col $align gap-1',
                  children: [
                    WText(
                      trans('magic_starter.device_code.url_label'),
                      className: 'text-sm $_fgMuted',
                    ),
                    WText(
                      controller.verificationUri!,
                      className:
                          '${compact ? 'text-base' : 'text-lg'} font-medium '
                          '$_fg',
                    ),
                  ],
                ),
                // The one part that moves every second, so the only part a
                // tick rebuilds: the QR code beside it is costly to lay out.
                ValueListenableBuilder<int>(
                  valueListenable: controller.remaining,
                  builder: (context, seconds, _) => WText(
                    trans('magic_starter.device_code.expires_in', {
                      'time': _clock(seconds),
                    }),
                    className: 'text-sm $_fgMuted',
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  // The quiet zone and the white ground stay on a dark theme: a QR code
  // inverted by the theme is one a phone camera cannot read.
  Widget _buildQr(bool compact) {
    return WDiv(
      className:
          '${compact ? 'p-2' : 'p-3'} bg-white dark:bg-white rounded-xl '
          'border border-gray-200 dark:border-gray-200',
      child: WDiv(
        className: compact ? 'w-32 h-32' : 'w-44 h-44',
        child: PrettyQrView.data(
          data: controller.verificationUriComplete!,
          errorCorrectLevel: QrErrorCorrectLevel.M,
        ),
      ),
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
