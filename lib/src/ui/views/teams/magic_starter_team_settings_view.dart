import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_team_controller.dart';
import '../../../models/magic_starter_team.dart';
import '../../../support/refusal_message.dart';
import '../../components/button/index.dart';
import '../../components/card/card.dart';
import '../../components/page_scaffold/page_scaffold.dart';
import '../../theme/magic_starter_tokens.dart';
import '../../widgets/magic_starter_confirm_dialog.dart';
import '../../widgets/magic_starter_refusal_text.dart';

class MagicStarterTeamSettingsView
    extends MagicStatefulView<MagicStarterTeamController> {
  const MagicStarterTeamSettingsView({super.key});

  @override
  State<MagicStarterTeamSettingsView> createState() =>
      _MagicStarterTeamSettingsViewState();
}

/// The writes of the page, each with the sentence for a refusal without one.
enum _TeamWrite {
  rename('teams.update_failed'),
  removeMember('teams.member_remove_failed'),
  cancelInvitation('teams.cancel_invite_failed'),
  invite('teams.invite_failed'),
  delete('teams.delete_failed');

  const _TeamWrite(this.fallbackKey);

  final String fallbackKey;
}

class _MagicStarterTeamSettingsViewState
    extends
        MagicStatefulViewState<
          MagicStarterTeamController,
          MagicStarterTeamSettingsView
        > {
  late final MagicFormData form = MagicFormData({
    'name': '',
  }, controller: controller);

  late final MagicFormData inviteForm = MagicFormData({
    'email': '',
    'role': 'member',
  }, controller: controller);

  /// The team id the name field was last seeded from, so
  /// [_reseedNameOnTeamChange] can tell a session reset that landed on a
  /// DIFFERENT team from any other controller notification.
  dynamic _seededTeamId;

  /// The last refused write and why, shown on the card it was asked from; null
  /// while there is nothing a field does not already say.
  ({_TeamWrite write, String message})? _refusal;

  @override
  void onInit() {
    _seededTeamId = controller.activeTeamId;
    _seedNameField();
    controller.settingsViewMountCount++;
    controller.addListener(_reseedNameOnTeamChange);
    controller.loadMembersAndInvitations(quietStart: true);
  }

  @override
  void onClose() {
    controller.removeListener(_reseedNameOnTeamChange);
    controller.settingsViewMountCount--;
    form.dispose();
    inviteForm.dispose();
  }

  /// Re-seeds the name field from [MagicStarterTeamController.activeTeamName]
  /// once a session reset (`resetForSession`, fired by a team switch or a
  /// plain login) moves [MagicStarterTeamController.activeTeamId] while this
  /// view is mounted.
  ///
  /// Compares against [_seededTeamId] rather than reseeding on every
  /// notification: this view is also notified by an unrelated `refreshUI`
  /// (a member removed, an invite sent), and reseeding then would clobber a
  /// name the user is mid-typing for the SAME team.
  void _reseedNameOnTeamChange() {
    final activeId = controller.activeTeamId;
    if (activeId == _seededTeamId) return;
    _seededTeamId = activeId;
    _refusal = null;
    _seedNameField();
  }

  void _seedNameField() {
    final teamName = controller.activeTeamName;
    if (teamName != null && teamName.isNotEmpty) {
      form.set('name', teamName);
    }
  }

  /// Runs [send] and keeps why it was refused for [_buildRefusal]. [form] is
  /// checked first, and [drawn] names its fields that show their own error.
  Future<bool> _send(
    _TeamWrite write,
    Future<bool> Function() send, {
    MagicFormData? form,
    Set<String> drawn = const <String>{},
    String? subject,
  }) async {
    if (controller.isSubmitting) return false;

    setState(() => _refusal = null);
    if (form != null && !form.validate()) return false;

    final bool done = await send();
    if (done || !mounted) return done;

    final String? message = undrawnRefusal(
      controller,
      controller.rxStatus,
      drawn: drawn,
      subject: subject,
      fallback: trans(write.fallbackKey),
    );
    setState(() {
      _refusal = message == null ? null : (write: write, message: message);
    });

    return false;
  }

  Future<void> _submit() => _send(
    _TeamWrite.rename,
    () => controller.doUpdate(name: form.get('name')),
    form: form,
    drawn: const <String>{'name'},
  );

  Future<void> _sendInvite() async {
    final success = await _send(
      _TeamWrite.invite,
      () => controller.doInvite(
        email: inviteForm.get('email'),
        role: inviteForm.get('role'),
      ),
      form: inviteForm,
      drawn: const <String>{'email'},
    );

    if (success) {
      inviteForm.set('email', '');
    }
  }

  Future<void> _confirmDeleteTeam(String teamName) async {
    final confirmed = await MagicStarterConfirmDialog.show(
      context,
      title: trans('teams.delete_team_confirm_title', {'name': teamName}),
      description: trans('teams.delete_team_confirm_description'),
      confirmLabel: trans('teams.delete_team'),
      variant: ConfirmDialogVariant.danger,
    );
    if (!confirmed || !mounted) return;

    final deleted = await _send(
      _TeamWrite.delete,
      controller.deleteTeam,
      subject: 'team',
    );
    if (deleted && mounted) {
      controller.navigateTo(MagicStarterConfig.homeRoute());
    }
  }

  /// The active team as the team resolver knows it, or null when it does
  /// not know it.
  MagicStarterTeam? _activeTeam() {
    final resolver = MagicStarter.teamResolver;
    final activeId = controller.activeTeamId;
    if (resolver == null || activeId == null) return null;

    for (final team in resolver.allTeams()) {
      if ('${team.id}' == '$activeId') return team;
    }

    final current = resolver.currentTeam();
    return current != null && '${current.id}' == '$activeId' ? current : null;
  }

  /// Whether the signed-in user owns the team [members] belongs to.
  ///
  /// Read off the member list, where the server puts the owner with the
  /// `owner` role: a [MagicStarterTeam] names no owner. Ids are compared as
  /// strings because a backend may key users by int or by UUID.
  bool _ownsTeam(List<Map<String, dynamic>> members) {
    final owners = members.where((member) => member['role'] == 'owner');
    if (owners.isEmpty || !Auth.check()) return false;

    final userId = '${Auth.id()}';
    return owners.any((member) => '${member['id']}' == userId);
  }

  @override
  Widget build(BuildContext context) {
    if (!MagicStarterConfig.hasTeamFeatures()) {
      return WDiv(
        key: const ValueKey('teams-feature-disabled'),
        className: 'flex items-center justify-center p-6',
        child: WText(
          trans('teams.feature_disabled'),
          className: 'text-sm text-fg-muted',
        ),
      );
    }

    final headerSlot = MagicStarter.view.buildSlot(
      'teams.settings',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'teams.settings',
      'footer',
      context,
    );
    final afterMembersSlot = MagicStarter.view.buildSlot(
      'teams.settings',
      'afterSection:members',
      context,
    );

    return MSPageScaffold(
      title: trans('teams.settings'),
      subtitle: trans('teams.settings_subtitle'),
      children: [
        ?headerSlot,
        _buildGeneralSection(),
        _buildMembersSection(),
        ?afterMembersSlot,
        ?_buildDangerZone(),
        ?footerSlot,
      ],
    );
  }

  /// Why [write] was refused, or null when it was not the last one refused.
  Widget? _buildRefusal(_TeamWrite write, {String className = ''}) {
    final refusal = _refusal;
    if (refusal == null || refusal.write != write) return null;

    return _buildError(refusal.message, className: className);
  }

  Widget _buildError(String message, {String className = ''}) =>
      MagicStarterRefusalText(message, className: 'text-sm $className');

  // -- General Section --------------------------------------------------------

  Widget _buildGeneralSection() {
    final formTheme = MagicStarter.formTheme;

    return MagicForm(
      formData: form,
      child: MSCard(
        title: trans('teams.general_settings'),
        child: WDiv(
          className: 'flex flex-col gap-4',
          children: [
            WFormInput(
              controller: form['name'],
              label: trans('teams.team_name'),
              validator: rules([Required(), Min(2), Max(255)], field: 'name'),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            ?_buildRefusal(_TeamWrite.rename),
            WDiv(
              className: 'flex justify-end',
              children: [
                MSButton(
                  onPressed: _submit,
                  isLoading: controller.isLoading,
                  child: WText(trans('common.save')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // -- Members Section --------------------------------------------------------

  Widget _buildMembersSection() {
    return WDiv(
      className: 'flex flex-col gap-6',
      children: [
        // Members list
        ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: controller.members,
          builder: (context, members, _) {
            if (members.isEmpty) {
              return MSCard(
                child: WDiv(
                  className: 'w-full flex flex-col items-center gap-2 py-4',
                  children: [
                    WIcon(
                      Icons.group_outlined,
                      className: 'text-[32px] text-fg-disabled',
                    ),
                    if (controller.membersError case final String error)
                      _buildError(error, className: 'text-center')
                    else
                      WText(
                        trans('teams.no_members'),
                        className: 'text-sm text-fg-muted',
                      ),
                  ],
                ),
              );
            }

            return MSCard(
              title: trans('teams.current_members'),
              noPadding: true,
              child: WDiv(
                className: 'flex flex-col',
                children: [
                  ...members.map((member) => _buildMemberRow(member)),
                  if (controller.membersError case final String error)
                    _buildError(error, className: 'px-6 py-4'),
                  ?_buildRefusal(
                    _TeamWrite.removeMember,
                    className: 'px-6 py-4',
                  ),
                ],
              ),
            );
          },
        ),

        // Pending invitations
        ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: controller.invitations,
          builder: (context, invitations, _) {
            if (invitations.isEmpty) {
              return MSCard(
                child: WDiv(
                  className: 'w-full flex flex-col items-center gap-2 py-4',
                  children: [
                    WIcon(
                      Icons.mail_outline,
                      className: 'text-[32px] text-fg-disabled',
                    ),
                    if (controller.invitationsError case final String error)
                      _buildError(error, className: 'text-center')
                    else
                      WText(
                        trans('teams.no_invitations'),
                        className: 'text-sm text-fg-muted',
                      ),
                  ],
                ),
              );
            }

            return MSCard(
              title: trans('teams.pending_invitations'),
              noPadding: true,
              child: WDiv(
                className: 'flex flex-col',
                children: [
                  ...invitations.map(
                    (invitation) => _buildInvitationRow(invitation),
                  ),
                  if (controller.invitationsError case final String error)
                    _buildError(error, className: 'px-6 py-4'),
                  ?_buildRefusal(
                    _TeamWrite.cancelInvitation,
                    className: 'px-6 py-4',
                  ),
                ],
              ),
            );
          },
        ),

        // Invite form
        Builder(
          builder: (context) {
            final formTheme = MagicStarter.formTheme;

            return MagicForm(
              formData: inviteForm,
              child: MSCard(
                title: trans('teams.invite_member'),
                child: WDiv(
                  className: 'flex flex-col gap-4',
                  children: [
                    WFormInput(
                      controller: inviteForm['email'],
                      label: trans('attributes.email'),
                      type: InputType.email,
                      validator: rules([Required(), Email()], field: 'email'),
                      labelClassName: formTheme.labelClassName,
                      className: formTheme.inputClassName,
                    ),
                    WFormSelect<String>(
                      value: inviteForm.get('role'),
                      label: trans('attributes.role'),
                      placeholder: trans('common.select_option'),
                      options: [
                        SelectOption(
                          value: 'member',
                          label: trans('teams.role_member'),
                        ),
                        SelectOption(
                          value: 'admin',
                          label: trans('teams.role_admin'),
                        ),
                      ],
                      onChange: (value) =>
                          inviteForm.set('role', value ?? 'member'),
                      labelClassName: formTheme.labelClassName,
                      className: formTheme.inputClassName,
                      itemBuilder: MagicStarter.menuTheme.optionBuilder,
                      menuClassName:
                          'bg-surface-container-high border border-color-border '
                          '${MagicStarter.menuTheme.panelClassName}',
                    ),
                    ?_buildRefusal(_TeamWrite.invite),
                    WDiv(
                      className: 'flex justify-end',
                      children: [
                        WButton(
                          onTap: _sendInvite,
                          isLoading: controller.isLoading,
                          className:
                              MagicStarter.modalTheme.primaryButtonClassName,
                          child: WText(trans('teams.send_invite')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // -- Danger Zone ------------------------------------------------------------

  /// Delete team, for the owner of a team that is not personal: the server
  /// refuses everyone else, so nobody else is offered it. Null while hidden,
  /// so the page's section gap does not open around nothing.
  ///
  /// Reads [MagicStarterTeamController.members] directly rather than through
  /// a listenable builder, which could not return null. A load or a session
  /// reset notifies the controller after writing the list; `removeMember`
  /// notifies just before its write, in the same synchronous step, so the
  /// rebuild still sees the new list, and it never removes the owner anyway.
  Widget? _buildDangerZone() {
    final team = _activeTeam();
    if (team == null || team.isPersonalTeam) return null;
    if ('${controller.membersTeamId}' != '${team.id}') return null;
    if (!_ownsTeam(controller.members.value)) return null;

    return MSCard(
      title: trans('teams.delete_team'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WText(
            trans('teams.delete_team_description'),
            className: 'text-sm text-fg-muted',
          ),
          ?_buildRefusal(_TeamWrite.delete),
          WDiv(
            className: 'flex justify-end',
            children: [
              MSButton(
                intent: ButtonIntent.destructive,
                onPressed: () => _confirmDeleteTeam(team.name ?? ''),
                isLoading: controller.isLoading,
                child: WText(trans('teams.delete_team')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -- Member Row -------------------------------------------------------------

  Widget _buildMemberRow(Map<String, dynamic> member) {
    final name = member['name'] as String? ?? '';
    final email = member['email'] as String? ?? '';
    final role = member['role'] as String? ?? 'member';
    final memberId = member['id'];
    final isOwner = role == 'owner';
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );

    return WDiv(
      className: 'px-6 py-4 flex items-center justify-between border-b border-color-border-subtle',
      children: [
        Expanded(
          child: WDiv(
            className: 'flex items-center gap-3 min-w-0',
            children: [
              WDiv(
                className: 'w-10 h-10 rounded-full bg-surface-container-high flex items-center justify-center',
                child: WText(
                  name.isNotEmpty
                      ? name[0].toUpperCase()
                      : trans('common.unknown'),
                  className: 'text-sm font-semibold text-fg-muted',
                ),
              ),
              Expanded(
                child: WDiv(
                  className: 'flex flex-col min-w-0',
                  children: [
                    WText(
                      name,
                      className: 'text-sm font-medium text-fg truncate',
                    ),
                    WText(email, className: 'text-xs text-fg-muted truncate'),
                  ],
                ),
              ),
            ],
          ),
        ),
        WDiv(
          className: 'flex items-center gap-2',
          children: [
            WDiv(
              className: isOwner
                  ? 'px-2 py-1 rounded-md text-xs font-medium bg-primary/10 dark:bg-primary/10 $brand'
                  : 'px-2 py-1 rounded-md text-xs font-medium bg-surface-container-high text-fg-muted',
              child: WText(_roleLabel(role)),
            ),
            if (!isOwner)
              WAnchor(
                onTap: () async {
                  final confirmed = await MagicStarterConfirmDialog.show(
                    context,
                    title: trans('teams.remove_member_label'),
                    description: trans('teams.confirm_remove_member'),
                    confirmLabel: trans('teams.remove'),
                    variant: ConfirmDialogVariant.danger,
                  );
                  if (!confirmed || !mounted) return;

                  await _send(
                    _TeamWrite.removeMember,
                    () => controller.removeMember(memberId),
                  );
                },
                child: WIcon(
                  Icons.close,
                  semanticLabel: trans('teams.remove_member_label'),
                  className: 'text-[18px] text-fg-muted hover:text-red-500',
                ),
              ),
          ],
        ),
      ],
    );
  }

  // -- Invitation Row ---------------------------------------------------------

  Widget _buildInvitationRow(Map<String, dynamic> invitation) {
    final email = invitation['email'] as String? ?? '';
    final role = invitation['role'] as String? ?? 'member';
    final invitationId = invitation['id'];

    return WDiv(
      className: 'px-6 py-4 flex items-center justify-between border-b border-color-border-subtle',
      children: [
        Expanded(
          child: WDiv(
            className: 'flex items-center gap-3 min-w-0',
            children: [
              WDiv(
                className: 'w-10 h-10 rounded-full bg-amber-100 dark:bg-amber-900/30 flex items-center justify-center',
                child: WIcon(
                  Icons.mail_outline,
                  className: 'text-[18px] text-amber-600 dark:text-amber-400',
                ),
              ),
              Expanded(
                child: WDiv(
                  className: 'flex flex-col min-w-0',
                  children: [
                    WText(
                      email,
                      className: 'text-sm font-medium text-fg truncate',
                    ),
                    WText(
                      trans('teams.pending'),
                      className: 'text-xs text-amber-600 dark:text-amber-400',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        WDiv(
          className: 'flex items-center gap-2',
          children: [
            WDiv(
              className: 'px-2 py-1 rounded-md bg-surface-container-high text-xs font-medium text-fg-muted',
              child: WText(_roleLabel(role)),
            ),
            WAnchor(
              onTap: () async {
                final confirmed = await MagicStarterConfirmDialog.show(
                  context,
                  title: trans('teams.cancel_invite_label'),
                  description: trans('teams.confirm_cancel_invite'),
                  variant: ConfirmDialogVariant.danger,
                );
                if (!confirmed || !mounted) return;

                await _send(
                  _TeamWrite.cancelInvitation,
                  () => controller.cancelInvitation(invitationId),
                );
              },
              child: WIcon(
                Icons.close,
                semanticLabel: trans('teams.cancel_invite_label'),
                className: 'text-[18px] text-fg-muted hover:text-red-500',
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _roleLabel(String role) {
    final key = 'teams.role_$role';
    final translated = trans(key);

    if (translated == key) {
      if (role.isEmpty) return role;
      return '${role[0].toUpperCase()}${role.substring(1)}';
    }

    return translated;
  }
}
