import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show
        ButtonSize,
        MSAvatar,
        MSButton,
        MSSpinner,
        MagicStarterDeviceActionLayout,
        MagicStarterDeviceQrSide,
        MagicStarterDeviceStatusLayout,
        MagicStarterDeviceTheme,
        MagicStarterTokens,
        SpinnerSize;
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../configuration/magic_starter_theme.dart'
    show MagicStarterDeviceCodeParts;
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_device_code_controller.dart';
import '../../../http/controllers/magic_starter_guest_auth_controller.dart';
import '../../../support/wait_clock.dart';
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
/// `MagicStarter.deviceTheme` styles and arranges the page: the classNames of
/// its text and QR code, the side the QR code takes, the action layout, a
/// waiting line, and a signed-in state that says who signed in before the
/// page moves on. A theme that sets nothing leaves the page as described
/// above.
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

  /// The most of the QR code's width a `qrCenterBuilder` widget takes.
  static const double _qrMarkShare = 24 / 128;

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
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final bool signedIn =
        controller.status == MagicStarterDeviceCodeStatus.signedIn;
    final bool headingInColumn =
        theme.headingInCodeColumn &&
        controller.status == MagicStarterDeviceCodeStatus.waiting;

    // The signed-in state carries its own heading, as a result page does, and
    // a waiting code may draw it in its text column.
    final bool cardHeading = !signedIn && !headingInColumn;

    return MagicStarterAuthFormCard(
      title: cardHeading ? trans('magic_starter.titles.device_code') : null,
      titleClassName: theme.codeTitleClassName,
      subtitle: cardHeading
          ? trans('magic_starter.device_code.subtitle')
          : null,
      child: WDiv(
        className:
            'w-full flex flex-col items-center ${compact ? 'gap-4' : 'gap-6'}',
        children: [
          switch (controller.status) {
            MagicStarterDeviceCodeStatus.issuing => _buildIssuing(),
            MagicStarterDeviceCodeStatus.waiting => _buildWaiting(
              theme,
              compact,
              headingInColumn: headingInColumn,
            ),
            MagicStarterDeviceCodeStatus.denied => _buildRetry(
              'magic_starter.device_code.denied',
            ),
            MagicStarterDeviceCodeStatus.expired => _buildRetry(
              'magic_starter.device_code.expired',
            ),
            MagicStarterDeviceCodeStatus.failed => _buildRetry(
              'magic_starter.device_code.failed',
            ),
            MagicStarterDeviceCodeStatus.signedIn => _buildSignedIn(theme),
          },
          if (!signedIn) _buildAlternatives(theme),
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
  //
  // [headingInColumn] draws the heading and subtitle the card left out: at the
  // top of the text column beside the QR, above everything stacked.
  Widget _buildWaiting(
    MagicStarterDeviceTheme theme,
    bool compact, {
    required bool headingInColumn,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool beside = constraints.maxWidth >= _besideMinWidth;
        final String align = beside ? 'items-start' : 'items-center';
        final String gap =
            theme.codeRowGapClassName ?? (compact ? 'gap-4' : 'gap-6');
        final Widget qr = _buildQr(theme, compact);
        final Widget? heading = headingInColumn
            ? _buildHeading(theme, align)
            : null;
        final Widget text = WDiv(
          className:
              '${beside ? '${theme.codeColumnClassName ?? 'flex-1'} ' : ''}'
              'flex flex-col $align ${compact ? 'gap-2' : 'gap-3'}',
          children: [
            if (beside && heading != null) heading,
            ..._buildCode(context, theme, compact, beside: beside),
            ..._buildStatus(theme, beside: beside),
          ],
        );

        return WDiv(
          className: beside
              ? 'w-full flex flex-row items-center $gap'
              : 'w-full flex flex-col items-center $gap',
          children: [
            if (!beside && heading != null) heading,
            ...theme.qrSide == MagicStarterDeviceQrSide.start
                ? [qr, text]
                : [text, qr],
          ],
        );
      },
    );
  }

  /// The code and the address: the host's own drawing, or one under the other.
  List<Widget> _buildCode(
    BuildContext context,
    MagicStarterDeviceTheme theme,
    bool compact, {
    required bool beside,
  }) {
    if (theme.codeBuilder case final builder?) {
      final parts = MagicStarterDeviceCodeParts(
        userCode: controller.userCode!,
        verificationUri: controller.verificationUri!,
        isBeside: beside,
        isCompact: compact,
      );

      // Built below this layout, so a builder that throws leaves the QR code
      // of the stacked screen. Beside the column its error box is too tall for
      // the row.
      return [
        Builder(builder: (BuildContext context) => builder(context, parts)),
      ];
    }

    return [
      // Typed by hand, so it is never cut or broken across lines: a column too
      // narrow for it draws it smaller.
      FittedBox(
        fit: BoxFit.scaleDown,
        child: WText(
          controller.userCode!,
          className:
              theme.codeClassName ??
              '${compact ? 'text-3xl' : 'text-4xl'} font-mono '
                  'font-bold tracking-widest $_fg',
        ),
      ),
      WDiv(
        className:
            'flex flex-col ${beside ? 'items-start' : 'items-center'} gap-1',
        children: [
          WText(
            trans('magic_starter.device_code.url_label'),
            className: theme.urlLabelClassName ?? 'text-sm $_fgMuted',
          ),
          WText(
            controller.verificationUri!,
            className:
                theme.urlClassName ??
                '${compact ? 'text-base' : 'text-lg'} font-medium $_fg',
          ),
        ],
      ),
    ];
  }

  /// The heading and subtitle the card draws on every other state, drawn here
  /// with the same classNames.
  Widget _buildHeading(MagicStarterDeviceTheme theme, String align) {
    return WDiv(
      className: 'flex flex-col $align gap-1',
      children: [
        WText(
          trans('magic_starter.titles.device_code'),
          className:
              theme.codeTitleClassName ?? MagicStarter.authTheme.titleClassName,
        ),
        WText(
          trans('magic_starter.device_code.subtitle'),
          className: MagicStarter.authTheme.subtitleClassName,
        ),
      ],
    );
  }

  /// The waiting line, when the theme shows it, and the countdown: one under
  /// the other, or on one row while both fit in it.
  List<Widget> _buildStatus(
    MagicStarterDeviceTheme theme, {
    required bool beside,
  }) {
    // The one part that moves every second, so the only part a tick
    // rebuilds: the QR code beside it is costly to lay out.
    final Widget countdown = ValueListenableBuilder<int>(
      valueListenable: controller.remaining,
      builder: (context, seconds, _) => WText(
        trans('magic_starter.device_code.expires_in', {
          'time': magicStarterWaitClock(seconds),
        }),
        className: theme.countdownClassName ?? 'text-sm $_fgMuted',
      ),
    );

    if (theme.statusLayout == MagicStarterDeviceStatusLayout.stacked) {
      return [if (theme.showWaitingLine) _buildWaitingLine(theme), countdown];
    }

    return [
      WDiv(
        className:
            'wrap items-center ${beside ? 'justify-start' : 'justify-center'} '
            'gap-x-4 gap-y-1',
        children: [
          if (theme.showWaitingLine) _buildWaitingLine(theme),
          countdown,
        ],
      ),
    ];
  }

  /// "Waiting for approval" with a dot before it. Drawn only in the waiting
  /// state, so it goes with the code.
  Widget _buildWaitingLine(MagicStarterDeviceTheme theme) {
    final String dot = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'bg-primary',
    );

    return WDiv(
      className: 'flex flex-row items-center gap-2',
      children: [
        WDiv(
          className: theme.waitingDotClassName ?? 'w-2 h-2 rounded-full $dot',
        ),
        WText(
          trans('magic_starter.device_code.waiting'),
          className: theme.waitingClassName ?? 'text-sm $_fgMuted',
        ),
      ],
    );
  }

  // The quiet zone and the white ground stay on a dark theme: a QR code
  // inverted by the theme is one a phone camera cannot read.
  //
  // A centre mark hides modules, so the code carries level H, which reads
  // with up to 30 percent of it covered, instead of M.
  Widget _buildQr(MagicStarterDeviceTheme theme, bool compact) {
    final bool marked =
        theme.qrCenterBuilder != null || theme.qrCenterIcon != null;
    final Widget code = PrettyQrView.data(
      data: controller.verificationUriComplete!,
      errorCorrectLevel: marked ? QrErrorCorrectLevel.H : QrErrorCorrectLevel.M,
    );

    return WDiv(
      className:
          theme.qrFrameClassName ??
          '${compact ? 'p-2' : 'p-3'} bg-white dark:bg-white rounded-xl '
              'border border-gray-200 dark:border-gray-200',
      child: WDiv(
        className:
            theme.qrSizeClassName ?? (compact ? 'w-32 h-32' : 'w-44 h-44'),
        child: !marked
            ? code
            : Stack(
                fit: StackFit.expand,
                children: [
                  code,
                  LayoutBuilder(
                    builder: (context, constraints) => Center(
                      child: _buildQrMark(
                        theme,
                        constraints.biggest.shortestSide,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// The brand mark over a QR code drawn [codeSide] wide, in its box.
  ///
  /// A builder's widget is held to 24/128 of the code, the default glyph's
  /// share of a short window's code, and scaled down into it, since a widget
  /// can paint past the size it is given. The `Center` loosens whatever the
  /// box hands down first: a sized box without `flex` would otherwise force
  /// its own size on the widget.
  Widget _buildQrMark(MagicStarterDeviceTheme theme, double codeSide) {
    final WidgetBuilder? builder = theme.qrCenterBuilder;

    return ExcludeSemantics(
      child: WDiv(
        className:
            theme.qrCenterClassName ?? 'p-2 rounded-lg bg-white dark:bg-white',
        child: builder != null
            ? Center(
                widthFactor: 1,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints.loose(
                    Size.square(codeSide * _qrMarkShare),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Builder(builder: builder),
                  ),
                ),
              )
            : WIcon(
                theme.qrCenterIcon!,
                className:
                    theme.qrCenterIconClassName ??
                    'text-2xl text-gray-900 dark:text-gray-900',
              ),
      ),
    );
  }

  Widget _buildRetry(String messageKey) {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        // A Wind column stretches a box child but leaves a bare text at its
        // own width, at the column's start: the box gives `text-center` the
        // column's width to centre in.
        WDiv(
          className: 'w-full',
          child: WText(trans(messageKey), className: 'text-center $_fg'),
        ),
        MSButton(
          onPressed: controller.start,
          size: ButtonSize.lg,
          className: _withActionClass(
            MagicStarter.formTheme.primaryButtonClassName,
          ),
          child: WText(
            trans('magic_starter.device_code.new_code_button'),
            className: 'text-center',
          ),
        ),
      ],
    );
  }

  /// Who the approval signed in, and Continue, which concludes the session and
  /// leaves as an approval does without this state.
  Widget _buildSignedIn(MagicStarterDeviceTheme theme) {
    final String? name = controller.signedInName;
    final String? email = controller.signedInEmail;
    final IconData? mark = theme.doneMarkIcon;
    final Widget account = WDiv(
      // Beside the avatar the account takes the rest of the row, so a long
      // email wraps there instead of running past the card.
      className: theme.showSignedInAvatar
          ? 'flex-1 flex flex-col items-start gap-1'
          : 'flex flex-col items-center gap-1',
      children: [
        if (name != null && name.isNotEmpty)
          WText(
            name,
            className:
                theme.signedInNameClassName ??
                'text-lg font-semibold $_fg text-center',
          ),
        if (email != null && email.isNotEmpty)
          WText(
            email,
            className:
                theme.signedInEmailClassName ?? 'text-sm $_fgMuted text-center',
          ),
      ],
    );
    final Widget proceed = MSButton(
      onPressed: controller.continueSignIn,
      autofocus: true,
      size: ButtonSize.lg,
      className: _withFillClass(MagicStarter.formTheme.primaryButtonClassName),
      child: WText(
        trans('magic_starter.device_code.continue_button'),
        className: 'text-center',
      ),
    );

    return WDiv(
      className:
          theme.signedInClassName ?? 'w-full flex flex-col items-center gap-4',
      children: [
        if (mark != null)
          WDiv(
            className:
                theme.doneMarkClassName ??
                MagicStarter.authTheme.successMarkClassName,
            child: WIcon(
              mark,
              className:
                  theme.doneMarkIconClassName ??
                  MagicStarter.authTheme.successMarkIconClassName,
            ),
          ),
        WText(
          trans('magic_starter.device_code.signed_in_as'),
          className:
              theme.codeTitleClassName ?? MagicStarter.authTheme.titleClassName,
        ),
        if (theme.showSignedInAvatar)
          WDiv(
            className: 'flex flex-row items-center gap-4',
            children: [_buildAvatar(theme, name, email), account],
          )
        else
          account,
        if (theme.actionButtonFill)
          WDiv(className: 'w-full flex flex-col items-stretch', child: proceed)
        else
          proceed,
      ],
    );
  }

  /// The account's photo in the theme's avatar box, or its initial when the
  /// approval answer carries none or the photo fails to load.
  Widget _buildAvatar(
    MagicStarterDeviceTheme theme,
    String? name,
    String? email,
  ) {
    final WindThemeData? wind = WindTheme.maybeDataOf(context);
    final String source = (name != null && name.isNotEmpty)
        ? name
        : (email ?? '');

    return MSAvatar(
      photoUrl: controller.signedInPhotoUrl,
      className:
          theme.identityAvatarClassName ??
          'w-16 h-16 rounded-full ${MagicStarterTokens.role(wind, 'bg-primary')}',
      fallback: WText(
        source.isEmpty ? '' : source.characters.first.toUpperCase(),
        className:
            theme.identityAvatarTextClassName ??
            'text-2xl font-semibold '
                '${MagicStarterTokens.role(wind, 'text-on-primary')}',
      ),
    );
  }

  Widget _buildAlternatives(MagicStarterDeviceTheme theme) {
    final bool row = theme.actionLayout == MagicStarterDeviceActionLayout.row;
    final bool fill = theme.actionButtonFill;
    final List<Widget> actions = [
      MSButton(
        onPressed: controller.useEmail,
        intent: theme.actionButtonIntent,
        size: ButtonSize.lg,
        className: _withFillClass('w-full'),
        child: WText(
          trans('magic_starter.device_code.email_button'),
          className: 'text-center',
        ),
      ),
      if (theme.showNewCodeWhileWaiting &&
          controller.status == MagicStarterDeviceCodeStatus.waiting)
        MSButton(
          onPressed: controller.start,
          intent: theme.actionButtonIntent,
          size: ButtonSize.lg,
          className: _withFillClass('w-full'),
          child: WText(
            trans('magic_starter.device_code.new_code_button'),
            className: 'text-center',
          ),
        ),
      if (MagicStarterConfig.hasGuestAuthFeatures() && !theme.hideGuestButton)
        MSButton(
          onPressed: MagicStarterGuestAuthController.instance.doGuestLogin,
          intent: theme.actionButtonIntent,
          size: ButtonSize.md,
          className: _withFillClass(
            MagicStarter.authTheme.guestButtonClassName,
          ),
          child: WText(
            trans('magic_starter.auth.continue_as_guest'),
            className: 'text-center',
          ),
        ),
    ];

    // In a row each filling button gets an equal share: their `w-full` then
    // fills that share instead of an unbounded row. Buttons at their own width
    // take no share, so their row wraps when the card cannot hold them all,
    // and a stacked column lines them up at its start.
    return WDiv(
      className: switch ((row, fill)) {
        (true, true) => 'w-full flex flex-row items-center gap-3',
        (true, false) => 'w-full wrap items-center gap-3',
        (false, true) => 'w-full flex flex-col items-stretch gap-3',
        (false, false) => 'w-full flex flex-col items-start gap-3',
      },
      children: row && fill
          ? [
              for (final Widget action in actions)
                WDiv(className: 'flex-1', child: action),
            ]
          : actions,
    );
  }

  /// [base] with the device theme's action className appended, or [base]
  /// itself when the theme sets none.
  String _withActionClass(String base) {
    return '$base ${MagicStarter.deviceTheme.actionButtonClassName}'.trim();
  }

  /// [_withActionClass] for an action that fills its width only while
  /// `actionButtonFill` is on: off, a bare `w-full` token in [base] (the stock
  /// Continue and guest classNames carry one) is dropped before the action
  /// className is appended, so the button takes its own width or the host's.
  /// A prefixed token (`md:w-full`) or another width (`max-w-full`) stays.
  String _withFillClass(String base) {
    if (MagicStarter.deviceTheme.actionButtonFill) {
      return _withActionClass(base);
    }

    return _withActionClass(
      base
          .split(RegExp(r'\s+'))
          .where((String token) => token.isNotEmpty && token != 'w-full')
          .join(' '),
    );
  }
}
