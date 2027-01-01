import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_team_controller.dart';
import '../../components/button/index.dart';
import '../../components/page_container/page_container.dart';
import '../../components/spinner/index.dart';
import '../../theme/magic_starter_tokens.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

/// The invitation page (`/invitations/:token/accept`), open to anyone.
///
/// Loads the invitation's public preview, then asks for exactly one click:
/// a guest (no session, or an anonymous guest-auth one) creates an account or
/// signs in and comes back through `next`; the invitee joins; anyone else
/// signed in confirms joining with this account or switches account. An
/// expired or unknown invitation says so and offers the way out.
class MagicStarterTeamInvitationAcceptView
    extends MagicStatefulView<MagicStarterTeamController> {
  const MagicStarterTeamInvitationAcceptView({super.key});

  @override
  State<MagicStarterTeamInvitationAcceptView> createState() =>
      _MagicStarterTeamInvitationAcceptViewState();
}

/// The registry key's header and footer slots, built once per build.
typedef _Slots = ({Widget? header, Widget? footer});

class _MagicStarterTeamInvitationAcceptViewState
    extends
        MagicStatefulViewState<
          MagicStarterTeamController,
          MagicStarterTeamInvitationAcceptView
        > {
  /// The `:token` of THIS page's own route. Null until [didChangeDependencies]
  /// has read it.
  String? _token;

  @override
  void onInit() {
    controller.resetQuietly();
  }

  // The route state cannot be read in initState. The first call reads the token
  // and loads the preview, without notifying mid-build. A later one loads it
  // again when an invitation opened over this page left its own on the shared
  // controller: the button here would join another team than the one named.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool onTop = ModalRoute.isCurrentOf(context) ?? true;
    final String? token = _token;
    // No token at all is a controller of the app's that does not record one,
    // not another invitation.
    final String? shown = controller.invitationToken ?? token;
    if (token != null && (!onTop || shown == token)) return;

    _token ??= MagicRouter.instance.pathParameterOf(context, 'token') ?? '';
    controller.fetchInvitationPreview(_token!, quietStart: true);
  }

  /// A device-bound guest session cannot hold a team seat of its own, so it
  /// gets the signed-out choices.
  bool get _signedIn => Auth.check() && !MagicStarter.isGuest();

  String get _userEmail {
    final Model? user = Auth.user<Model>();

    return user?.get<String>('email') ?? user?.get<String>('phone') ?? '';
  }

  String get _invitationPath =>
      MagicStarterConfig.invitationAcceptRoute(_token!);

  @override
  Widget build(BuildContext context) {
    final _Slots slots = (
      header: MagicStarter.view.buildSlot(
        'teams.invitation_accept',
        'header',
        context,
      ),
      footer: MagicStarter.view.buildSlot(
        'teams.invitation_accept',
        'footer',
        context,
      ),
    );

    // Its own scroll, like every other starter screen gets from
    // `MSPageScaffold`: a host whose content box does not scroll hands this
    // view a bounded height, and the card overflowed a short one. Not the
    // ambient primary controller, for the reason `MSPageScaffold` gives.
    return SingleChildScrollView(
      primary: false,
      child: MSPageContainer(
        child: controller.renderState(
          (_) => _buildSuccess(slots),
          onLoading: _buildInvitation(slots),
          onEmpty: _buildInvitation(slots),
          onError: (message) => _buildFailure(message, slots),
        ),
      ),
    );
  }

  /// The preview with the choices that fit the visitor; a spinner while it
  /// loads. [errorMessage] shows a failed accept above the choices.
  Widget _buildInvitation(_Slots slots, {String? errorMessage}) {
    final MagicStarterInvitationPreview? preview = controller.invitationPreview;
    if (preview == null) return _buildPending(slots);
    if (!_signedIn) return _buildGuest(preview, slots);

    final bool sameEmail =
        _userEmail.toLowerCase() == preview.email.toLowerCase();
    if (!sameEmail ||
        controller.invitationIssue ==
            MagicStarterInvitationIssue.emailMismatch) {
      return _buildMismatch(preview, slots, errorMessage: errorMessage);
    }

    return _buildJoin(preview, slots, errorMessage: errorMessage);
  }

  Widget _buildFailure(String message, _Slots slots) {
    return switch (controller.invitationIssue) {
      MagicStarterInvitationIssue.notFound => _buildDead(
        slots,
        title: trans('teams.invitation_not_found_title'),
        body: trans('teams.invitation_not_found'),
      ),
      MagicStarterInvitationIssue.expired => _buildDead(
        slots,
        title: trans('teams.invitation_expired_title'),
        body: trans('teams.invitation_expired'),
      ),
      MagicStarterInvitationIssue.wrongEmail => _buildWrongEmail(
        message,
        slots,
      ),
      _ when controller.invitationPreview != null => _buildInvitation(
        slots,
        errorMessage: message,
      ),
      _ => _buildError(message, slots),
    };
  }

  Widget _buildPending(_Slots slots) {
    return _buildCard(
      slots,
      children: const [
        WDiv(
          className: 'flex flex-col items-center py-4',
          child: MSSpinner(size: SpinnerSize.lg),
        ),
      ],
    );
  }

  Widget _buildGuest(MagicStarterInvitationPreview preview, _Slots slots) {
    final String next = _invitationPath;

    return _buildCard(
      slots,
      children: [
        ..._describe(preview),
        _buttons([
          if (MagicStarterConfig.hasRegistrationFeatures())
            _primary(
              trans('auth.register_title'),
              () => MagicRoute.to(
                '${MagicStarterConfig.authPrefix()}/register',
                query: {
                  'next': next,
                  'email': preview.email,
                  'invitation': _token!,
                },
              ),
            ),
          _secondary(
            trans('auth.sign_in'),
            () => MagicRoute.to(
              MagicStarterConfig.loginRoute(),
              query: {'next': next},
            ),
          ),
        ]),
      ],
    );
  }

  Widget _buildJoin(
    MagicStarterInvitationPreview preview,
    _Slots slots, {
    String? errorMessage,
  }) {
    return _buildCard(
      slots,
      errorMessage: errorMessage,
      children: [
        ..._describe(preview),
        _buttons([
          _primary(
            trans('teams.invitation_join', {'team': preview.teamName}),
            () => controller.doAcceptInvitation(token: _token!),
            isLoading: controller.isLoading,
          ),
        ]),
      ],
    );
  }

  Widget _buildMismatch(
    MagicStarterInvitationPreview preview,
    _Slots slots, {
    String? errorMessage,
  }) {
    final String invited =
        controller.invitationIssue == MagicStarterInvitationIssue.emailMismatch
        ? controller.invitationMaskedEmail ?? preview.email
        : preview.email;

    return _buildCard(
      slots,
      errorMessage: errorMessage,
      children: [
        _invitedBy(preview),
        _note(
          trans('teams.invitation_mismatch', {
            'email': invited,
            'account': _userEmail,
          }),
        ),
        _buttons([
          _primary(
            trans('teams.invitation_join_anyway'),
            () => controller.doAcceptInvitation(
              token: _token!,
              confirmEmailMismatch: true,
            ),
            isLoading: controller.isLoading,
          ),
          _secondary(
            trans('teams.invitation_use_another_account'),
            () => controller.useAnotherAccount(_token!),
          ),
        ]),
      ],
    );
  }

  Widget _buildWrongEmail(String message, _Slots slots) {
    return _buildCard(
      slots,
      errorMessage: message,
      children: [
        _buttons([
          _secondary(
            trans('teams.invitation_use_another_account'),
            () => controller.useAnotherAccount(_token!),
          ),
        ]),
      ],
    );
  }

  /// An invitation that can no longer be accepted, with the way out.
  Widget _buildDead(
    _Slots slots, {
    required String title,
    required String body,
  }) {
    return MagicStarterAuthFormCard(
      title: title,
      subtitle: body,
      child: WDiv(
        className: 'flex flex-col items-center gap-4',
        children: [
          ?slots.header,
          _icon(
            Icons.link_off,
            'bg-red-50 dark:bg-red-900/20',
            'text-red-600 dark:text-red-400',
          ),
          _exitLink(),
          ?slots.footer,
        ],
      ),
    );
  }

  Widget _buildSuccess(_Slots slots) {
    return MagicStarterAuthFormCard(
      title: trans('teams.accept_invitation'),
      subtitle: trans('teams.accept_invitation_subtitle'),
      child: WDiv(
        className: 'flex flex-col items-center gap-4',
        children: [
          ?slots.header,
          _icon(
            Icons.check_circle_outline,
            'bg-green-50 dark:bg-green-900/20',
            'text-green-600 dark:text-green-400',
          ),
          WText(
            trans('teams.invite_accepted'),
            className: 'text-sm text-fg-muted text-center',
          ),
          const WSpacer(className: 'h-2'),
          WAnchor(
            onTap: () => MagicRoute.to(MagicStarterConfig.homeRoute()),
            child: WText(
              trans('common.go_to_dashboard'),
              className: 'text-sm font-semibold $_brandText',
            ),
          ),
          ?slots.footer,
        ],
      ),
    );
  }

  Widget _buildError(String message, _Slots slots) {
    return MagicStarterAuthFormCard(
      title: trans('teams.accept_invitation'),
      subtitle: trans('teams.accept_invitation_subtitle'),
      errorMessage: message,
      child: WDiv(
        className: 'flex flex-col items-center gap-4',
        children: [
          ?slots.header,
          _icon(
            Icons.error_outline,
            'bg-red-50 dark:bg-red-900/20',
            'text-red-600 dark:text-red-400',
          ),
          const WSpacer(className: 'h-2'),
          _exitLink(),
          ?slots.footer,
        ],
      ),
    );
  }

  /// The accept card around [children], between the slots.
  Widget _buildCard(
    _Slots slots, {
    required List<Widget> children,
    String? errorMessage,
  }) {
    return MagicStarterAuthFormCard(
      title: trans('teams.accept_invitation'),
      subtitle: trans('teams.accept_invitation_subtitle'),
      errorMessage: errorMessage,
      child: WDiv(
        className: 'flex flex-col items-center gap-4',
        children: [
          ?slots.header,
          _icon(
            Icons.group_add_outlined,
            'bg-primary/10 dark:bg-primary/10',
            _brandText,
          ),
          ...children,
          ?slots.footer,
        ],
      ),
    );
  }

  /// Who invited the visitor to which team, and the invited address.
  List<Widget> _describe(MagicStarterInvitationPreview preview) {
    return [
      _invitedBy(preview),
      _note(trans('teams.invitation_sent_to', {'email': preview.email})),
    ];
  }

  Widget _invitedBy(MagicStarterInvitationPreview preview) {
    final String? inviter = preview.inviterName;

    return WText(
      inviter == null
          ? trans('teams.invitation_invited', {'team': preview.teamName})
          : trans('teams.invitation_invited_by', {
              'team': preview.teamName,
              'inviter': inviter,
            }),
      className: 'text-base font-semibold text-fg text-center',
    );
  }

  Widget _note(String text) {
    return WText(text, className: 'text-sm text-fg-muted text-center');
  }

  /// Home for a signed-in user; the sign-in screen for anyone else.
  Widget _exitLink() {
    final bool signedIn = _signedIn;

    return WAnchor(
      onTap: () => MagicRoute.to(
        signedIn
            ? MagicStarterConfig.homeRoute()
            : MagicStarterConfig.loginRoute(),
      ),
      child: WText(
        trans(signedIn ? 'common.go_to_dashboard' : 'auth.sign_in'),
        className: 'text-sm font-semibold $_brandText',
      ),
    );
  }

  /// The brand as text on a surface ([MagicStarterTokens.role]).
  String get _brandText =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), 'text-primary');

  Widget _icon(IconData icon, String backgroundClassName, String className) {
    return WDiv(
      className:
          'w-16 h-16 rounded-full $backgroundClassName flex items-center '
          'justify-center',
      child: WIcon(icon, className: 'text-[32px] $className'),
    );
  }

  Widget _buttons(List<Widget> buttons) {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-3',
      children: buttons,
    );
  }

  Widget _primary(
    String label,
    VoidCallback onPressed, {
    bool isLoading = false,
  }) {
    return MSButton(
      onPressed: onPressed,
      isLoading: isLoading,
      size: ButtonSize.lg,
      className: MagicStarter.formTheme.primaryButtonClassName,
      child: WText(label, className: 'text-center'),
    );
  }

  Widget _secondary(String label, VoidCallback onPressed) {
    return MSButton(
      onPressed: onPressed,
      intent: ButtonIntent.secondary,
      // The auth screens' secondary choice, so a host's auth theme reaches it.
      size: ButtonSize.md,
      className: MagicStarter.authTheme.guestButtonClassName,
      child: WText(label, className: 'text-center'),
    );
  }
}
