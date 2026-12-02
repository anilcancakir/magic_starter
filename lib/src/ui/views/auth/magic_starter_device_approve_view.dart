import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show ButtonIntent, ButtonSize, MSButton, MSSpinner, SpinnerSize;

import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_device_approve_controller.dart';
import '../../../support/confirms_identity.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The approval page of the device-code sign-in
/// (`/auth/device/approve?code=&entry=`), opened on a signed-in phone or
/// desktop.
///
/// Opening it only looks the code up, once, with the route's `code` and
/// `entry`: it never approves. With no code it shows a field to type the one
/// on the TV. With one it shows what the server knows (the client that asked,
/// the name that client gave itself marked as reported, both countries, how
/// long ago), asks the person to approve only if the code is the one on the
/// TV, and puts Approve and Deny side by side at the same size.
///
/// A link that came from another network arrives with its code cleared and a
/// strong warning: the code has to be typed from the TV. An account with
/// two-factor confirmed is asked to prove who is approving, in the dialog the
/// profile screens use, and the approval is sent again with the proof.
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
  bool _started = false;

  // The route state cannot be read in initState, and the lookup notifies the
  // controller's listeners, which cannot happen inside this frame: it starts
  // after it.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final MagicRouter router = MagicRouter.instance;
    final String? code = router.queryParameterOf(context, 'code');
    final String? entry = router.queryParameterOf(context, 'entry');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.open(code: code, entry: entry);
    });
  }

  /// A code left on screen dies with the screen.
  @override
  void onClose() => controller.forget();

  @override
  Widget build(BuildContext context) {
    return MagicStarterAuthFormCard(
      title: trans('magic_starter.titles.device_approve'),
      subtitle: trans('magic_starter.device_approve.subtitle'),
      errorMessage: controller.error,
      child: switch (controller.status) {
        MagicStarterDeviceApproveStatus.entering => _buildEntering(),
        MagicStarterDeviceApproveStatus.looking => _buildLooking(),
        MagicStarterDeviceApproveStatus.ready => _buildReady(),
        MagicStarterDeviceApproveStatus.approved => _buildDone(
          'magic_starter.device_approve.approved',
        ),
        MagicStarterDeviceApproveStatus.denied => _buildDone(
          'magic_starter.device_approve.denied',
        ),
      },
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
        _buildCodeField(),
        ListenableBuilder(
          listenable: controller.codeController,
          builder: (context, _) => MSButton(
            onPressed: controller.codeController.text.trim().isEmpty
                ? null
                : controller.lookup,
            size: ButtonSize.lg,
            className: MagicStarter.formTheme.primaryButtonClassName,
            child: WText(
              trans('magic_starter.device_approve.lookup_button'),
              className: 'text-center',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReady() {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        if (controller.mustType) _buildLinkWarning(),
        _buildFacts(controller.facts!),
        if (controller.mustType) _buildCodeField() else _buildCodeToMatch(),
        WText(
          trans('magic_starter.device_approve.confirm_prompt'),
          className: 'text-center font-medium text-gray-900 dark:text-white',
        ),
        _buildDecision(),
      ],
    );
  }

  /// Equal in size and width: neither answer is the quieter one to miss.
  Widget _buildDecision() {
    return ListenableBuilder(
      listenable: controller.codeController,
      builder: (context, _) => WDiv(
        className: 'w-full flex flex-col items-stretch gap-3',
        children: [
          MSButton(
            onPressed: controller.canApprove ? _approve : null,
            isLoading: controller.isBusy,
            size: ButtonSize.lg,
            className: 'w-full',
            child: WText(
              trans('magic_starter.device_approve.approve_button'),
              className: 'text-center',
            ),
          ),
          MSButton(
            onPressed: controller.isBusy ? null : controller.deny,
            intent: ButtonIntent.secondary,
            size: ButtonSize.lg,
            className: 'w-full',
            child: WText(
              trans('magic_starter.device_approve.deny_button'),
              className: 'text-center',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkWarning() {
    return WDiv(
      className: MagicStarter.authTheme.errorBannerClassName,
      child: WText(trans('magic_starter.device_approve.link_warning')),
    );
  }

  Widget _buildCodeField() {
    return WFormInput(
      label: trans('magic_starter.device_approve.code_label'),
      controller: controller.codeController,
      placeholder: trans('magic_starter.device_approve.code_placeholder'),
      type: InputType.text,
      className: MagicStarter.formTheme.inputClassName,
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
          className: 'text-sm text-gray-600 dark:text-gray-400',
        ),
        WText(
          controller.codeController.text,
          className:
              'text-4xl font-mono font-bold tracking-widest text-gray-900 '
              'dark:text-white',
        ),
      ],
    );
  }

  Widget _buildFacts(MagicStarterDeviceApproveFacts facts) {
    final String unknownCountry = trans(
      'magic_starter.device_approve.country_unknown',
    );

    return WDiv(
      className: 'w-full flex flex-col gap-1',
      children: [
        WText(
          facts.device.isEmpty
              ? trans('magic_starter.device_approve.unknown_device')
              : facts.device,
          className: 'text-lg font-semibold text-gray-900 dark:text-white',
        ),
        if (facts.reportedName != null)
          WText(
            trans('magic_starter.device_approve.reported_name', {
              'name': facts.reportedName!,
            }),
            className: 'text-sm text-gray-600 dark:text-gray-400',
          ),
        WText(
          trans('magic_starter.device_approve.issue_country', {
            'country': facts.issueCountry ?? unknownCountry,
          }),
          className: 'text-sm text-gray-600 dark:text-gray-400',
        ),
        WText(
          trans('magic_starter.device_approve.approver_country', {
            'country': facts.approverCountry ?? unknownCountry,
          }),
          className: 'text-sm text-gray-600 dark:text-gray-400',
        ),
        WText(
          trans('magic_starter.device_approve.issued', {
            'minutes': '${controller.issuedMinutesAgo}',
          }),
          className: 'text-sm text-gray-600 dark:text-gray-400',
        ),
      ],
    );
  }

  Widget _buildDone(String messageKey) {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-4',
      children: [
        WText(
          trans(messageKey),
          className: 'text-center text-gray-900 dark:text-white',
        ),
        MSButton(
          onPressed: controller.close,
          size: ButtonSize.lg,
          className: MagicStarter.formTheme.primaryButtonClassName,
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
  Future<void> _approve() async {
    final MagicStarterDeviceApproveOutcome outcome = await controller.approve();
    if (outcome != MagicStarterDeviceApproveOutcome.needsProof || !mounted) {
      return;
    }

    await confirmIdentity(
      context,
      title: trans('magic_starter.device_approve.step_up_title'),
      description: trans('magic_starter.device_approve.step_up_description'),
      attempt: (Map<String, String> proof) async {
        final MagicStarterDeviceApproveOutcome next = await controller.approve(
          proof: proof,
        );
        if (next != MagicStarterDeviceApproveOutcome.needsProof) return null;

        return controller.proofError ??
            trans('magic_starter.device_approve.proof_refused');
      },
    );
  }
}
