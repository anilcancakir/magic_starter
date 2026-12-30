import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show
        ButtonIntent,
        ButtonSize,
        MagicStarterBreakpoints,
        MagicStarterDeviceDecisionLayout,
        MagicStarterDeviceFact,
        MagicStarterDeviceTheme,
        MagicStarterTokens,
        MSAvatar,
        MSButton,
        MSSpinner,
        SpinnerSize;

import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_device_approve_controller.dart';
import '../../../support/code_surface.dart';
import '../../../support/confirms_identity.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The approval page of the device-code sign-in
/// (`MagicStarterConfig.deviceApproveRoute()`, `?code=`), opened on a
/// signed-in phone or desktop.
///
/// Opening it only looks the route's `code` up, once per visit: it never
/// approves, and the URL's `entry` is not read. A visit with another `code`,
/// or with none, drops what the last one left and starts over. With no code it shows a field to type the one on the TV, unless the
/// host has just handed one over with
/// [MagicStarterDeviceApproveController.openTyped], which opens on its facts.
/// With one it shows what the device reported about itself (its
/// client and the name it gave, under one "reported" marker) apart from the
/// server's own facts (both countries, how long ago), asks the person to
/// approve only if the code is the one on the TV, and gives Approve and Deny
/// the same intent and size unless `MagicStarter.deviceTheme` gives Approve
/// another intent. The same theme styles the code and the facts, puts a glyph
/// before each warning and a mark above an approval.
///
/// Facts from another network come with a strong warning naming both
/// countries. A route code from another network also arrives with its field
/// cleared: the code has to be typed from the TV. A typed code other than the
/// one on screen hides the facts and turns Approve into a lookup. An account
/// with two-factor confirmed is asked to prove who is approving, in the dialog
/// the profile screens use, and the approval is sent again with the proof.
class MagicStarterDeviceApproveView
    extends MagicStatefulView<MagicStarterDeviceApproveController> {
  const MagicStarterDeviceApproveView({super.key});

  @override
  State<MagicStarterDeviceApproveView> createState() =>
      _MagicStarterDeviceApproveViewState();
}

class _MagicStarterDeviceApproveViewState
    extends
        MagicStatefulViewState<
          MagicStarterDeviceApproveController,
          MagicStarterDeviceApproveView
        > {
  /// The code this screen last opened on, once [_visited].
  String? _opened;
  bool _visited = false;

  /// Whether the controller has opened on [_opened]. Until then it still holds
  /// what came before this visit, which may be another account's.
  bool _isOpen = false;

  /// Whether the identity prompt [_approve] opened is still up.
  bool _prompting = false;

  // The route state cannot be read in initState, and the lookup notifies the
  // controller's listeners, which cannot happen inside this frame: it starts
  // after it.
  //
  // A move to this route that changes only the query rebuilds the page rather
  // than remounting it, so a new code is a new visit and opens afresh;
  // any other dependency (the theme, the window size) keeps the visit. A
  // prompt opened for the last visit's code closes with it.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not `GoRouterState.of`: it can freeze the app as this page leaves, which
    // magic's own reader no longer does once it carries anilcancakir/magic#514.
    final String? code = MagicRouter.instance.queryParameterOf(context, 'code');
    if (_visited && code == _opened) return;
    _visited = true;
    _opened = code;
    _isOpen = false;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_prompting) {
        // Both the dialog and the sheet form of the prompt are popup routes
        // on the root navigator.
        Navigator.of(
          context,
          rootNavigator: true,
        ).popUntil((Route<dynamic> route) => route is! PopupRoute);
      }
      _isOpen = true;
      controller.open(code: code);
    });
  }

  /// A code left on screen dies with the screen.
  @override
  void onClose() => controller.forget();

  // A host theme without the foreground aliases would have Wind drop a bare
  // `text-fg`; the role falls back to the shipped pair there.
  String get _fg =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), 'text-fg');

  String get _fgMuted =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), 'text-fg-muted');

  /// [base] with the device theme's action className appended, or [base]
  /// itself when the theme sets none.
  String _withActionClass(String base) {
    return '$base ${MagicStarter.deviceTheme.actionButtonClassName}'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final MagicStarterDeviceApproveStatus status = _isOpen
        ? controller.status
        : MagicStarterDeviceApproveStatus.looking;

    // Two columns carry the heading in their side column, so the card leaves
    // it out.
    final bool columns =
        status == MagicStarterDeviceApproveStatus.ready &&
        _isAtLeast(
          MagicStarter.deviceTheme.approveColumnsBreakpoint,
          'approveColumnsBreakpoint',
        );

    return codeSurface(
      MagicStarterAuthFormCard(
        title: columns ? null : trans('magic_starter.titles.device_approve'),
        subtitle: columns
            ? null
            : trans('magic_starter.device_approve.subtitle'),
        errorMessage: _isOpen ? controller.error : null,
        child: switch (status) {
          MagicStarterDeviceApproveStatus.entering => _buildEntering(),
          MagicStarterDeviceApproveStatus.looking => _buildLooking(),
          MagicStarterDeviceApproveStatus.ready => _buildReady(
            columns: columns,
          ),
          MagicStarterDeviceApproveStatus.approved => _buildDone(
            'magic_starter.device_approve.approved',
            approved: true,
          ),
          MagicStarterDeviceApproveStatus.denied => _buildDone(
            'magic_starter.device_approve.denied',
          ),
        },
      ),
    );
  }

  Widget _buildLooking() {
    return const WDiv(
      className: 'flex flex-col items-center py-4',
      child: MSSpinner(size: SpinnerSize.lg),
    );
  }

  Widget _buildEntering() {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        if (MagicStarter.deviceTheme.showApproverIdentity) _buildIdentity(),
        _buildCodeField(),
        ListenableBuilder(
          listenable: controller.codeController,
          builder: (context, _) => MSButton(
            onPressed: controller.codeController.text.trim().isEmpty
                ? null
                : controller.lookup,
            size: ButtonSize.lg,
            className: _withActionClass(
              MagicStarter.formTheme.primaryButtonClassName,
            ),
            child: WText(
              trans('magic_starter.device_approve.lookup_button'),
              className: 'text-center',
            ),
          ),
        ),
      ],
    );
  }

  // The field drives what is shown: facts that no longer match what is typed
  // are hidden, and Approve turns into a lookup for another code.
  //
  // In [columns] the heading, who approves, the warnings and the theme's aside
  // take the side column, and what is being decided takes the main one.
  Widget _buildReady({required bool columns}) {
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;

    return ListenableBuilder(
      listenable: controller.codeController,
      builder: (context, _) {
        final MagicStarterDeviceApproveFacts facts = controller.facts!;
        final bool showFacts = controller.factsMatchField;
        final List<Widget> standing = [
          if (theme.showApproverIdentity) _buildIdentity(),
          if (showFacts && !facts.sameNetwork) _buildNetworkWarning(facts),
          if (controller.mustType)
            _buildWarning('magic_starter.device_approve.link_warning'),
        ];
        final List<Widget> decision = [
          if (showFacts) _buildFacts(facts),
          if (controller.mustType) _buildCodeField() else _buildCodeToMatch(),
          if (showFacts)
            _lineAcross(
              WText(
                trans('magic_starter.device_approve.confirm_prompt'),
                className:
                    theme.confirmPromptClassName ??
                    'text-center font-medium $_fg',
              ),
            ),
          _buildDecision(),
        ];

        if (!columns) {
          return WDiv(
            className: 'w-full flex flex-col items-stretch gap-4',
            children: [...standing, ...decision],
          );
        }

        return WDiv(
          className: 'w-full flex flex-row items-start gap-8',
          children: [
            WDiv(
              className:
                  theme.approveSideClassName ?? 'flex-1 flex flex-col gap-4',
              children: [
                _buildHeading(),
                ...standing,
                if (theme.approveAside case final aside?) aside(context),
              ],
            ),
            WDiv(
              className:
                  theme.approveMainClassName ??
                  'flex-1 flex flex-col items-stretch gap-4',
              children: decision,
            ),
          ],
        );
      },
    );
  }

  /// The heading and subtitle the card draws in one column.
  Widget _buildHeading() {
    return WDiv(
      className: 'flex flex-col gap-1',
      children: [
        WText(
          trans('magic_starter.titles.device_approve'),
          className: MagicStarter.authTheme.titleClassName,
        ),
        WText(
          trans('magic_starter.device_approve.subtitle'),
          className: MagicStarter.authTheme.subtitleClassName,
        ),
      ],
    );
  }

  /// Who is approving: the signed-in account's avatar, name and email under
  /// "Signed in as".
  Widget _buildIdentity() {
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final WindThemeData? wind = WindTheme.maybeDataOf(context);
    final Authenticatable? user = Auth.user();
    final String name = user?.get<String>('name')?.trim() ?? '';
    final String email = user?.get<String>('email') ?? '';
    final String initialOf = name.isNotEmpty ? name : email;

    return WDiv(
      className:
          theme.approverIdentityClassName ?? 'w-full flex flex-col gap-2',
      children: [
        WText(
          trans('magic_starter.device_approve.signed_in_as'),
          className:
              theme.identityLabelClassName ?? 'text-xs font-medium $_fgMuted',
        ),
        WDiv(
          className: 'flex flex-row items-center gap-3',
          children: [
            MSAvatar(
              photoUrl: user?.get<String>('profile_photo_url'),
              className:
                  theme.identityAvatarClassName ??
                  'w-16 h-16 rounded-full '
                      '${MagicStarterTokens.role(wind, 'bg-primary')}',
              fallback: WText(
                initialOf.isEmpty
                    ? ''
                    : initialOf.characters.first.toUpperCase(),
                className:
                    theme.identityAvatarTextClassName ??
                    'text-2xl font-semibold '
                        '${MagicStarterTokens.role(wind, 'text-on-primary')}',
              ),
            ),
            WDiv(
              className: 'flex-1 flex flex-col gap-1',
              children: [
                if (name.isNotEmpty)
                  WText(
                    name,
                    className:
                        theme.signedInNameClassName ??
                        'text-base font-semibold $_fg',
                  ),
                if (email.isNotEmpty)
                  WText(
                    email,
                    className:
                        theme.signedInEmailClassName ?? 'text-sm $_fgMuted',
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// One intent and one size by default: neither answer is the quieter one to
  /// miss. A host theme may still make Approve the primary action, give Deny
  /// another intent, or put both in one row.
  Widget _buildDecision() {
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final bool row =
        theme.decisionLayout == MagicStarterDeviceDecisionLayout.row &&
        (theme.decisionRowBreakpoint == null ||
            _isAtLeast(theme.decisionRowBreakpoint, 'decisionRowBreakpoint'));
    final List<Widget> buttons = [
      if (controller.needsLookup)
        _buildDecisionButton(
          labelKey: 'magic_starter.device_approve.lookup_button',
          onPressed: controller.lookup,
        )
      else
        _buildDecisionButton(
          labelKey: 'magic_starter.device_approve.approve_button',
          onPressed: controller.canApprove ? _approve : null,
          isLoading: controller.isBusy,
          intent: theme.approveButtonIntent,
        ),
      _buildDecisionButton(
        labelKey: 'magic_starter.device_approve.deny_button',
        onPressed: controller.canDeny ? controller.deny : null,
        intent: theme.denyButtonIntent,
      ),
    ];

    // In a row each button gets an equal share, which its `w-full` fills.
    return WDiv(
      className: row
          ? 'w-full flex flex-row items-center gap-3'
          : 'w-full flex flex-col items-stretch gap-3',
      children: row
          ? [
              for (final Widget button in buttons)
                WDiv(className: 'flex-1', child: button),
            ]
          : buttons,
    );
  }

  /// [text] given its column's whole width, so a `text-center` in its
  /// className centres a short line: a Wind column stretches a box child but
  /// leaves a bare text at its own width, at the column's start.
  Widget _lineAcross(Widget text) => WDiv(className: 'w-full', child: text);

  /// Whether the window is at least as wide as the theme's breakpoint [name];
  /// false when the theme names none. [field] names the theme field in the
  /// error an unknown name throws.
  bool _isAtLeast(String? name, String field) {
    if (name == null) return false;

    return MagicStarterBreakpoints.isAtLeast(
      context,
      name,
      setting: 'MagicStarterDeviceTheme.$field',
    );
  }

  Widget _buildDecisionButton({
    required String labelKey,
    required VoidCallback? onPressed,
    bool isLoading = false,
    ButtonIntent intent = ButtonIntent.secondary,
  }) {
    return MSButton(
      onPressed: onPressed,
      isLoading: isLoading,
      intent: intent,
      size: ButtonSize.lg,
      className: _withActionClass('w-full'),
      child: WText(trans(labelKey), className: 'text-center'),
    );
  }

  /// Shown whenever the facts say another network, typed code or route code.
  Widget _buildNetworkWarning(MagicStarterDeviceApproveFacts facts) {
    final String unknownCountry = trans(
      'magic_starter.device_approve.country_unknown',
    );

    return _buildWarning('magic_starter.device_approve.network_warning', {
      'issue_country': facts.issueCountry ?? unknownCountry,
      'approver_country': facts.approverCountry ?? unknownCountry,
    });
  }

  Widget _buildWarning(String key, [Map<String, String>? replace]) {
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final IconData? icon = theme.noticeIcon;
    final Widget message = WText(trans(key, replace));

    return WDiv(
      className:
          theme.warningBannerClassName ??
          MagicStarter.authTheme.errorBannerClassName,
      child: icon == null
          ? message
          : WDiv(
              className: 'flex flex-row items-start gap-3',
              children: [
                WIcon(icon, className: theme.noticeIconClassName ?? 'text-xl'),
                WDiv(className: 'flex-1', child: message),
              ],
            ),
    );
  }

  /// Enter in the code field: the lookup the button on screen would run, if it
  /// is on, and nothing otherwise. It never approves: that takes a press on
  /// Approve, with the facts read.
  void _onCodeSubmitted(String code) {
    final bool canLookUp =
        controller.status == MagicStarterDeviceApproveStatus.entering
        ? code.trim().isNotEmpty
        : controller.needsLookup;
    if (canLookUp) controller.lookup();
  }

  Widget _buildCodeField() {
    return WFormInput(
      label: trans('magic_starter.device_approve.code_label'),
      controller: controller.codeController,
      onSubmitted: _onCodeSubmitted,
      placeholder: trans('magic_starter.device_approve.code_placeholder'),
      type: InputType.text,
      className:
          MagicStarter.deviceTheme.codeFieldClassName ??
          MagicStarter.formTheme.inputClassName,
      placeholderClassName: MagicStarter.formTheme.placeholderClassName,
      labelClassName: MagicStarter.formTheme.labelClassName,
    );
  }

  /// The code the lookup answered for, plain, to compare with the TV.
  Widget _buildCodeToMatch() {
    return WDiv(
      className: 'w-full flex flex-col items-center gap-1',
      children: [
        WText(
          trans('magic_starter.device_approve.code_label'),
          className: 'text-sm $_fgMuted',
        ),
        WText(
          controller.lookedUpCode!,
          className:
              MagicStarter.deviceTheme.approveCodeClassName ??
              'text-4xl font-mono font-bold tracking-widest $_fg',
        ),
      ],
    );
  }

  /// What the device said about itself, under one "reported" marker, then
  /// what the server read itself, each with the glyph the theme gives it.
  Widget _buildFacts(MagicStarterDeviceApproveFacts facts) {
    final String unknownCountry = trans(
      'magic_starter.device_approve.country_unknown',
    );
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final String detail = theme.factDetailClassName ?? 'text-sm $_fgMuted';
    final IconData? deviceIcon = theme.factIcons[MagicStarterDeviceFact.device];
    final String? divider = theme.factDividerClassName;

    Widget line(MagicStarterDeviceFact fact, String sentence) {
      final Widget text = WText(sentence, className: detail);
      final IconData? icon = theme.factIcons[fact];
      if (icon == null) return text;

      return WDiv(
        className: 'flex flex-row items-center gap-2',
        children: [
          _buildFactIcon(theme, icon),
          WDiv(className: 'flex-1', child: text),
        ],
      );
    }

    final Widget reported = WDiv(
      className: deviceIcon == null
          ? 'w-full flex flex-col gap-1'
          : 'flex-1 flex flex-col gap-1',
      children: [
        WText(
          trans('magic_starter.device_approve.reported_by_device'),
          className:
              theme.factLabelClassName ?? 'text-xs font-medium $_fgMuted',
        ),
        WText(
          facts.device.isEmpty
              ? trans('magic_starter.device_approve.unknown_device')
              : facts.device,
          className: theme.factValueClassName ?? 'text-lg font-semibold $_fg',
        ),
        if (facts.reportedName != null)
          WText(
            trans('magic_starter.device_approve.reported_name', {
              'name': facts.reportedName!,
            }),
            className: detail,
          ),
      ],
    );

    return WDiv(
      className: theme.factsClassName ?? 'w-full flex flex-col gap-3',
      children: [
        if (deviceIcon == null)
          reported
        else
          WDiv(
            className: 'w-full flex flex-row items-start gap-3',
            children: [_buildFactIcon(theme, deviceIcon), reported],
          ),
        if (divider != null) WDiv(className: divider),
        WDiv(
          className: 'w-full flex flex-col gap-1',
          children: [
            line(
              MagicStarterDeviceFact.issueCountry,
              trans('magic_starter.device_approve.issue_country', {
                'country': facts.issueCountry ?? unknownCountry,
              }),
            ),
            line(
              MagicStarterDeviceFact.approverCountry,
              trans('magic_starter.device_approve.approver_country', {
                'country': facts.approverCountry ?? unknownCountry,
              }),
            ),
            line(
              MagicStarterDeviceFact.issued,
              trans('magic_starter.device_approve.issued', {
                'minutes': '${controller.issuedMinutesAgo}',
              }),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFactIcon(MagicStarterDeviceTheme theme, IconData icon) {
    return WDiv(
      className: theme.factIconBoxClassName ?? 'shrink-0',
      child: WIcon(
        icon,
        className: theme.factIconClassName ?? 'text-lg $_fgMuted',
      ),
    );
  }

  /// The approved or denied sentence and Close. Only an approval takes the
  /// theme's done mark: a denial is not a success to celebrate.
  Widget _buildDone(String messageKey, {bool approved = false}) {
    final MagicStarterDeviceTheme theme = MagicStarter.deviceTheme;
    final IconData? mark = approved ? theme.doneMarkIcon : null;

    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        if (mark != null)
          WDiv(
            className: 'flex flex-col items-center',
            child: WDiv(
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
          ),
        if (approved && theme.showApprovedDetail)
          WDiv(
            className: 'w-full flex flex-col items-stretch gap-1',
            children: [
              _lineAcross(
                WText(
                  trans('magic_starter.device_approve.approved_title'),
                  className:
                      theme.approveDoneTextClassName ?? 'text-center $_fg',
                ),
              ),
              _lineAcross(
                WText(
                  trans('magic_starter.device_approve.approved_detail'),
                  className:
                      theme.approveDoneDetailClassName ??
                      'text-center text-sm $_fgMuted',
                ),
              ),
            ],
          )
        else
          _lineAcross(
            WText(
              trans(messageKey),
              className: theme.approveDoneTextClassName ?? 'text-center $_fg',
            ),
          ),
        MSButton(
          onPressed: controller.close,
          size: ButtonSize.lg,
          className: _withActionClass(
            MagicStarter.formTheme.primaryButtonClassName,
          ),
          child: WText(
            trans('magic_starter.device_approve.close_button'),
            className: 'text-center',
          ),
        ),
      ],
    );
  }

  /// Approves, and on a 423 asks who is approving and sends it again with the
  /// proof the account can give. The prompt stays open on a refused proof and
  /// closes on any other end, the controller's error then on the page.
  ///
  /// The prompt belongs to the code and the visit it was opened for: a proof
  /// given after either moved (another `code` in the route) is never sent, and
  /// the prompt closes.
  Future<void> _approve() async {
    final String? code = controller.lookedUpCode;
    final String? visit = _opened;
    bool stillShown() =>
        mounted && _opened == visit && controller.lookedUpCode == code;

    final MagicStarterDeviceApproveOutcome outcome = await controller.approve();
    if (outcome != MagicStarterDeviceApproveOutcome.needsProof ||
        !mounted ||
        !stillShown()) {
      return;
    }

    _prompting = true;
    try {
      await confirmIdentity(
        context,
        title: trans('magic_starter.device_approve.step_up_title'),
        description: trans('magic_starter.device_approve.step_up_description'),
        attempt: (Map<String, String> proof) async {
          // Answering null closes the prompt; the proof goes nowhere.
          if (!stillShown()) return null;

          final MagicStarterDeviceApproveOutcome next = await controller
              .approve(proof: proof);
          if (next != MagicStarterDeviceApproveOutcome.needsProof) return null;

          return controller.proofError ??
              trans('magic_starter.device_approve.proof_refused');
        },
      );
    } finally {
      _prompting = false;
    }
  }
}
