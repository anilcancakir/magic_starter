import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import 'concerns/navigates_routes.dart';

/// Team controller for Magic Starter plugin.
class MagicStarterTeamController extends MagicController
    with MagicStateMixin<bool>, ValidatesRequests, NavigatesRoutes
    implements SessionScoped {
  static MagicStarterTeamController get instance =>
      Magic.findOrPut(MagicStarterTeamController.new);

  bool _isSubmitting = false;

  /// Team context used by team-scoped endpoints.
  final ValueNotifier<dynamic> currentTeamId = ValueNotifier(null);

  /// Current team members.
  final ValueNotifier<List<Map<String, dynamic>>> members = ValueNotifier([]);

  /// Pending invitations.
  final ValueNotifier<List<Map<String, dynamic>>> invitations = ValueNotifier(
    [],
  );

  /// The invitation the accept screen shows; null until
  /// [fetchInvitationPreview] has a `200` for it.
  MagicStarterInvitationPreview? invitationPreview;

  /// What stands between the visitor and the team, or null while nothing
  /// does. Set by [fetchInvitationPreview] and [doAcceptInvitation].
  MagicStarterInvitationIssue? invitationIssue;

  /// The invited address as the server masked it in an `email_mismatch`
  /// answer; null otherwise.
  String? invitationMaskedEmail;

  /// Count of currently mounted [MagicStarterTeamSettingsView] instances.
  ///
  /// [resetForSession] only refetches [members] and [invitations] while this
  /// is above zero: no other screen in this controller renders those rows, so
  /// a switch that lands with no settings screen showing would fetch data
  /// nobody reads. A count rather than a bool, so a settings screen pushed
  /// onto itself (two mounted instances) does not read as unmounted the
  /// moment either one's `onClose` runs. Incremented in the settings view's
  /// `onInit`, decremented in its `onClose`.
  int settingsViewMountCount = 0;

  /// Get the active team ID — from explicit value or team resolver.
  dynamic get activeTeamId =>
      currentTeamId.value ?? MagicStarter.teamResolver?.currentTeam()?.id;

  /// Get the active team name, consistent with [activeTeamId].
  ///
  /// When a team has been explicitly selected or just created
  /// ([currentTeamId] set), the name is resolved from the resolver's
  /// `allTeams()` by matching [activeTeamId]. This keeps the displayed name in
  /// step with [activeTeamId] so the settings view opens the newly created (or
  /// switched) team, not the resolver's previously current one. Falls back to
  /// the resolver's `currentTeam()` when no local selection or match exists.
  String? get activeTeamName {
    final resolver = MagicStarter.teamResolver;
    if (resolver == null) return null;

    final localId = currentTeamId.value;
    if (localId != null) {
      // Compared as strings: `MagicStarter.switchTeam` takes a String id while
      // a resolver's teams usually carry the backend's int.
      for (final team in resolver.allTeams()) {
        if ('${team.id}' == '$localId') return team.name;
      }
    }

    return resolver.currentTeam()?.name;
  }

  /// Render create team view via registry key.
  Widget create() => MagicStarter.view.make('teams.create');

  /// Render team settings view via registry key.
  Widget edit() => MagicStarter.view.make('teams.settings');

  /// Render invitation accept view via registry key.
  Widget acceptInvitation() =>
      MagicStarter.view.make('teams.invitation_accept');

  /// Clears errors and returns to the empty state without notifying.
  ///
  /// For a view's `onInit`, which runs while its route is being built. Team
  /// create is stacked over team settings (the team selector opens it from
  /// there), and both bind this controller, so a notifying reset marked the
  /// settings view dirty in the middle of the new route's build. Same defect
  /// and same cure as `MagicStarterProfileController.resetQuietly`.
  void resetQuietly() {
    validationErrors = {};
    setState(null, status: const RxStatus.empty(), notify: false);
  }

  /// Load members and invitations for the active team.
  ///
  /// [quietStart] sets the loading state without notifying, for a caller in
  /// a view's `onInit`, which runs while its route is being built. Team
  /// settings is stacked over team create after a successful create, and both
  /// bind this controller, so a notifying start marked the create view dirty
  /// in the middle of the settings route's build (#163). The calling view
  /// reads the loading state in its own first build; the result still
  /// notifies, after the await, outside any build.
  ///
  /// One read per team at a time. A read for another team (the session moved
  /// while it was in flight) supersedes it rather than waiting behind it, and
  /// the superseded answer publishes nothing: landing a team's members on the
  /// next team's screen would aim a removal at the wrong team.
  Future<void> loadMembersAndInvitations({bool quietStart = false}) async {
    final teamId = activeTeamId;
    if (teamId == null) return;
    if (_loadingMembersFor != null && '$_loadingMembersFor' == '$teamId') {
      return;
    }
    _loadingMembersFor = teamId;
    final int token = _memberReads.begin();
    if (quietStart) {
      setState(null, status: const RxStatus.loading(), notify: false);
    } else {
      setLoading();
    }
    try {
      final results = await Future.wait([
        Http.get('/teams/$teamId/members'),
        Http.get('/teams/$teamId/invitations'),
      ]);
      if (!_memberReads.isCurrent(token)) return;
      final membersResponse = results[0];
      final invitationsResponse = results[1];
      var hasFailure = false;
      if (membersResponse.successful) {
        final data = membersResponse['data'];
        if (data is List) {
          members.value = data
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } else {
        hasFailure = true;
      }
      if (invitationsResponse.successful) {
        final data = invitationsResponse['data'];
        if (data is List) {
          invitations.value = data
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } else {
        hasFailure = true;
      }
      if (hasFailure) {
        setError(trans('errors.unexpected'));
      } else {
        setSuccess(true);
      }
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.loadMembersAndInvitations] $e\n$stackTrace',
      );
      if (_memberReads.isCurrent(token)) setError(trans('errors.unexpected'));
    } finally {
      if (_memberReads.isCurrent(token)) _loadingMembersFor = null;
    }
  }

  /// Drops a members read superseded by a newer one or a session reset.
  final LatestRead _memberReads = LatestRead();

  /// The team whose members read is in flight, or null when none is.
  Object? _loadingMembersFor;

  /// Cancel a pending invitation.
  Future<bool> cancelInvitation(dynamic invitationId) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;

    final teamId = activeTeamId;
    if (teamId == null) {
      _isSubmitting = false;
      setError(trans('teams.no_team_selected'));
      return false;
    }

    setLoading();
    clearErrors();

    try {
      final response = await Http.delete(
        '/teams/$teamId/invitations/$invitationId',
      );

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.cancel_invite_failed'));
        return false;
      }

      invitations.value = invitations.value
          .where((inv) => inv['id'] != invitationId)
          .toList();
      Magic.toast(trans('teams.invite_canceled'));
      setSuccess(true);
      return true;
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.cancelInvitation] $e\n$stackTrace',
      );
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Create new team.
  Future<bool> doCreate({required String name}) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;
    setLoading();
    clearErrors();

    try {
      final response = await Http.post('/teams', data: {'name': name});

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.create_failed'));
        return false;
      }

      final data = response['data'] as Map<String, dynamic>?;
      final createdTeamId = data?['id'];

      if (createdTeamId != null) {
        // Switch the backend's current team to the newly created one
        // (Jetstream create-then-switch). Without this the server keeps
        // current_team_id on the previous team, so the resolver-driven sidebar
        // name + active highlight show the OLD team while local state and the
        // member fetch point at the new one (inconsistent state, REPORT #14).
        final switchResponse = await Http.put(
          '/user/current-team',
          data: {'team_id': createdTeamId},
        );
        if (switchResponse.successful) {
          currentTeamId.value = createdTeamId;
          // Applies the fresh user the switch answered with, same as
          // [switchTeam]: `Auth.restore()` would re-apply the CACHED user,
          // still on the previous team, and leave the identity flip to a
          // background sync that may never land. See [_applySwitchedUser].
          await _applySwitchedUser(switchResponse.data);
        } else {
          Log.error(
            '[MagicStarterTeamController.doCreate] team $createdTeamId created '
            'but current-team switch failed (${switchResponse.statusCode})',
          );
          await Auth.restore();
        }
      } else {
        await Auth.restore();
      }

      Magic.toast(trans('teams.created'));
      setSuccess(true);
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.doCreate] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Update current team settings.
  Future<bool> doUpdate({required String name}) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;

    final teamId = activeTeamId;
    if (teamId == null) {
      _isSubmitting = false;
      setError(trans('teams.no_team_selected'));
      return false;
    }

    setLoading();
    clearErrors();

    try {
      final response = await Http.put('/teams/$teamId', data: {'name': name});

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.update_failed'));
        return false;
      }

      await Auth.restore();
      Magic.toast(trans('teams.updated'));
      setSuccess(true);
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.doUpdate] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Delete the active team.
  ///
  /// The server refuses a personal team, and a team a subscription still
  /// bills, with a `422` on `team`: the message lands in `getError('team')`
  /// and the error state. On success the server has already moved the user's
  /// current team to the next one, so the user is read back before this
  /// returns (see [_applyServerUser]) and [currentTeamId] follows it.
  Future<bool> deleteTeam() async {
    if (_isSubmitting) return false;
    _isSubmitting = true;

    final teamId = activeTeamId;
    if (teamId == null) {
      _isSubmitting = false;
      setError(trans('teams.no_team_selected'));
      return false;
    }

    setLoading();
    clearErrors();

    try {
      final response = await Http.delete('/teams/$teamId');

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.delete_failed'));
        return false;
      }

      await _applyServerUser();
      // A session reset only re-points this when the identity moved, and the
      // deleted team must not stay selected either way.
      currentTeamId.value = MagicStarter.teamResolver?.currentTeam()?.id;

      final Object? message = response['message'];
      Magic.toast(
        message is String && message.isNotEmpty
            ? message
            : trans('teams.deleted'),
      );
      setSuccess(true);
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.deleteTeam] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Reads the signed-in user back from the server and applies it through
  /// [_applySwitchedUser], for a write whose answer carries no user while the
  /// server moved the current team. `Auth.restore()` alone would put the
  /// CACHED user back, still on the team that is gone.
  ///
  /// Reads the endpoint magic's own guards sync from (`auth.endpoints.user`,
  /// `/auth/user` by default). A failed read falls back to the restore.
  Future<void> _applyServerUser() async {
    final String endpoint =
        Config.get<String>('auth.endpoints.user') ?? '/auth/user';
    final MagicResponse response = await Http.get(endpoint);
    if (!response.successful) {
      Log.error(
        '[MagicStarterTeamController] user read after a team delete failed '
        '(${response.statusCode})',
      );
    }

    await _applySwitchedUser(response.successful ? response.data : null);
  }

  /// Invite member to current team.
  Future<bool> doInvite({required String email, required String role}) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;

    final teamId = activeTeamId;
    if (teamId == null) {
      _isSubmitting = false;
      setError(trans('teams.no_team_selected'));
      return false;
    }

    setLoading();
    clearErrors();

    try {
      final response = await Http.post(
        '/teams/$teamId/invitations',
        data: {'email': email, 'role': role},
      );

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.invite_failed'));
        return false;
      }

      Magic.toast(trans('teams.invite_sent'));
      setSuccess(true);

      // Refresh invitations list
      await loadMembersAndInvitations();
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.doInvite] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Remove a member from current team.
  Future<bool> removeMember(dynamic memberId) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;

    final teamId = activeTeamId;
    if (teamId == null) {
      _isSubmitting = false;
      setError(trans('teams.no_team_selected'));
      return false;
    }

    setLoading();
    clearErrors();

    try {
      final response = await Http.delete('/teams/$teamId/members/$memberId');

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.member_remove_failed'));
        return false;
      }

      Magic.toast(trans('teams.member_removed'));
      setSuccess(true);

      // Refresh members list
      members.value = members.value.where((m) => m['id'] != memberId).toList();
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.removeMember] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Switch active team.
  Future<bool> switchTeam(dynamic teamId) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;
    setLoading();
    clearErrors();

    try {
      final response = await Http.put(
        '/user/current-team',
        data: {'team_id': teamId},
      );

      if (!response.successful) {
        handleApiError(response, fallback: trans('teams.switch_failed'));
        return false;
      }

      currentTeamId.value = teamId;
      await _applySwitchedUser(response.data);
      setSuccess(true);
      return true;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterTeamController.switchTeam] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Puts the session on the team the switch landed on, before [switchTeam],
  /// [doCreate] or [deleteTeam] returns.
  ///
  /// `PUT /user/current-team` answers the fresh user in `data`, and applying
  /// it here is what flips the session identity: `Auth.restore()` would put
  /// back the CACHED user, still on the old team, and leave the change to a
  /// background `/auth/user` sync. When that sync fails, `SessionScope` never
  /// sees a new identity, so every scoped cache and the store rail stay on the
  /// team that was left. A body whose `data` is not the signed-in user (an
  /// empty map, a team record, another account) falls back to the restore:
  /// applied, it would cache a user with no id, or the wrong one, and put the
  /// session identity on `null:<team>`.
  ///
  /// `guard.setUser(user)` bumps `Auth.stateNotifier` synchronously, and that
  /// bump is what magic's `SessionScope.sync()` listens for once an app has
  /// called `SessionScope.attach()`: it resets this controller's own
  /// [resetForSession] (and any other scoped controller) for the team the
  /// switch landed on, with no remount. `AuthRestored` used to be dispatched
  /// here for the same purpose, driving `_ReloadOnAuthRestored`'s
  /// `Magic.reload()` (`magic_starter_service_provider.dart`); that remounted
  /// the whole app a frame after every switch, costly enough on its own (a
  /// "switched team" toast from a push deeplink never survived it) that a
  /// switch no longer dispatches the event at all. See `_ReloadOnAuthRestored`
  /// for the one path that still does.
  Future<void> _applySwitchedUser(Object? body) async {
    final Object? fresh = body is Map<String, dynamic> ? body['data'] : null;
    if (fresh is! Map<String, dynamic> || !_isSignedInUser(fresh)) {
      await Auth.restore();
      return;
    }

    final Authenticatable user = MagicStarter.createUser(fresh);
    final Guard guard = Auth.guard();
    guard.setUser(user);
    if (guard is BaseGuard) await guard.cacheUser(user);

    // An app that never attached SessionScope gets no reset from the bump
    // above, and without the remount this controller used to rely on, every
    // team screen would keep the team that was left.
    if (!SessionScope.isAttached) await _resetScopedControllers();
  }

  /// Whether [data] is the signed-in user, compared by id as strings because
  /// the backend may key users by int or by UUID.
  bool _isSignedInUser(Map<String, dynamic> data) {
    final Object? id = data['id'];
    return id != null && '$id' == '${Auth.id()}';
  }

  /// Resets this controller and every [SessionScoped] controller [Magic]
  /// holds (billing, and a host's own team-scoped screens), the same set
  /// `SessionScope.sync()` resets once attached.
  ///
  /// Each reset is isolated: one that throws is logged and the others still
  /// run, because the switch itself has already landed on the backend and
  /// reporting it as failed would be wrong.
  Future<void> _resetScopedControllers() async {
    final Set<SessionScoped> scoped = <SessionScoped>{
      this,
      ...Magic.controllers.whereType<SessionScoped>(),
    };

    await Future.wait<void>(
      scoped.map(
        (SessionScoped holder) =>
            holder.resetForSession().catchError((Object error) {
              Log.error(
                '[MagicStarterTeamController] session reset failed: $error',
              );
            }),
      ),
    );
  }

  /// Loads the public preview of the invitation behind [token] into
  /// [invitationPreview], or names why there is none in [invitationIssue]
  /// (`404` not found, `410` expired). Needs no session.
  ///
  /// [quietStart] sets the loading state without notifying, for a caller in
  /// a view's build phase; the answer notifies after the await.
  Future<void> fetchInvitationPreview(
    String token, {
    bool quietStart = false,
  }) async {
    invitationPreview = null;
    invitationIssue = null;
    invitationMaskedEmail = null;
    validationErrors = {};
    setState(null, status: const RxStatus.loading(), notify: !quietStart);

    try {
      final response = await Http.get('/invitations/$token');

      if (_settleDeadInvitation(response)) return;

      final Object? data = response['data'];
      if (!response.successful || data is! Map<String, dynamic>) {
        handleApiError(
          response,
          fallback: trans('teams.invitation_load_failed'),
        );
        return;
      }

      invitationPreview = MagicStarterInvitationPreview.fromMap(data);
      setEmpty();
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.fetchInvitationPreview] $e\n$stackTrace',
      );
      setError(trans('errors.unexpected'));
    }
  }

  /// Accept a team invitation by token, answering whether the team was joined.
  ///
  /// The server switches the user's current team itself, so a join restores
  /// the session and lands through [navigateHome], minus any intended url that
  /// points back at this invitation. A `409 email_mismatch` is not an error:
  /// it sets [invitationIssue] to [MagicStarterInvitationIssue.emailMismatch]
  /// and [invitationMaskedEmail], and the caller repeats with
  /// [confirmEmailMismatch] once the user agrees. A `403 wrong_email` keeps the
  /// server's message as the error.
  Future<bool> doAcceptInvitation({
    required String token,
    bool confirmEmailMismatch = false,
  }) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;
    setLoading();
    clearErrors();

    try {
      final response = await Http.post(
        '/invitations/$token/accept',
        data: confirmEmailMismatch
            ? <String, dynamic>{'confirm_email_mismatch': true}
            : null,
      );

      if (!response.successful) {
        _settleRefusedAccept(response);
        return false;
      }

      invitationIssue = null;
      invitationMaskedEmail = null;
      await Auth.restore();
      Magic.toast(trans('teams.invite_accepted'));
      setSuccess(true);
      // A sign-in that came through this invitation stored it as the intended
      // url, and landing back on a spent invitation would be a dead end.
      forgetIntendedPath(MagicStarterConfig.invitationAcceptRoute(token));
      navigateHome();
      return true;
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.doAcceptInvitation] $e\n$stackTrace',
      );
      setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
    }
  }

  /// Signs the current account out and opens the sign-in screen with a `next`
  /// back to the invitation behind [token].
  ///
  /// The `next` rides in the url because a sign-out drops the stored intended
  /// url (see `MagicStarterServiceProvider`).
  Future<void> useAnotherAccount(String token) async {
    await MagicStarter.signOut();
    navigateTo(
      MagicStarterConfig.loginRoute(),
      query: {'next': MagicStarterConfig.invitationAcceptRoute(token)},
    );
  }

  /// Records a `404` or `410` answer as a dead invitation; true when it was
  /// one.
  bool _settleDeadInvitation(MagicResponse response) {
    final MagicStarterInvitationIssue? issue = switch (response.statusCode) {
      404 => MagicStarterInvitationIssue.notFound,
      410 => MagicStarterInvitationIssue.expired,
      _ => null,
    };
    if (issue == null) return false;

    invitationIssue = issue;
    setError(
      trans(
        issue == MagicStarterInvitationIssue.expired
            ? 'teams.invitation_expired'
            : 'teams.invitation_not_found',
      ),
    );

    return true;
  }

  /// Turns a refused accept into the state the screen shows.
  void _settleRefusedAccept(MagicResponse response) {
    if (_settleDeadInvitation(response)) return;

    final Object? code = response['code'];
    if (response.statusCode == 409 && code == 'email_mismatch') {
      invitationIssue = MagicStarterInvitationIssue.emailMismatch;
      final Object? masked = response['masked_email'];
      invitationMaskedEmail = masked is String ? masked : null;
      setEmpty();
      return;
    }

    if (response.statusCode == 403 && code == 'wrong_email') {
      invitationIssue = MagicStarterInvitationIssue.wrongEmail;
      setError(response.errorMessage ?? trans('teams.invitation_wrong_email'));
      return;
    }

    handleApiError(response, fallback: trans('teams.accept_invite_failed'));
  }

  /// Drops the previous session's team members and invitations, re-points
  /// [currentTeamId] at whatever the team resolver now calls current, then
  /// refetches only while a settings screen is actually showing.
  ///
  /// Called on login and on team switch (see [SessionScoped]). [currentTeamId]
  /// is re-read from the resolver rather than left alone: a plain login as a
  /// DIFFERENT user leaves it holding whichever team the previous user last
  /// explicitly switched or created into, and [activeTeamId] prefers a
  /// non-null [currentTeamId] over the resolver, so a leftover value would
  /// keep pointing this controller at that team under the new identity. A
  /// team switch by the SAME user already set [currentTeamId] to the team it
  /// landed on before this runs (see [switchTeam]'s call order into
  /// [_applySwitchedUser]), and the resolver ordinarily agrees by the time
  /// this fires: `guard.setUser` applies the fresh user BEFORE it bumps the
  /// notifier this reset listens through, so a resolver reading `Auth.user()`
  /// already sees the new team.
  ///
  /// Clears members and invitations BEFORE any refetch, same reasoning as
  /// [MagicStarterBillingController.resetForSession]: a failed refetch across
  /// an identity change must leave the screen empty, never populated with the
  /// previous session's rows.
  ///
  /// Reloads only while [settingsViewMountCount] is above zero: nothing else
  /// in this controller renders [members] or [invitations], so refetching
  /// with no settings screen mounted would spend a request nobody reads.
  @override
  Future<void> resetForSession() async {
    _memberReads.invalidate();
    _loadingMembersFor = null;
    members.value = [];
    invitations.value = [];
    currentTeamId.value = MagicStarter.teamResolver?.currentTeam()?.id;
    clearErrors();
    refreshUI();

    if (settingsViewMountCount > 0) {
      await loadMembersAndInvitations(quietStart: true);
    }
  }

  @override
  void dispose() {
    currentTeamId.dispose();
    members.dispose();
    invitations.dispose();
    super.dispose();
  }
}

/// Why an invitation cannot be accepted as it stands.
enum MagicStarterInvitationIssue {
  /// The token names no invitation (`404`).
  notFound,

  /// The invitation has expired (`410`).
  expired,

  /// The signed-in email differs from the invited one and the server asks the
  /// user to confirm (`409 email_mismatch`).
  emailMismatch,

  /// The signed-in email differs and the server does not allow a confirmed
  /// mismatch (`403 wrong_email`).
  wrongEmail,
}

/// The public preview of an invitation, as `GET /invitations/{token}` answers
/// it.
@immutable
class MagicStarterInvitationPreview {
  /// The inviting team's name.
  final String teamName;

  /// Who sent the invitation; null when the server names nobody.
  final String? inviterName;

  /// The address the invitation was sent to.
  final String email;

  /// The role the invitee joins with.
  final String role;

  /// When the invitation stops being acceptable; null when it does not expire.
  final DateTime? expiresAt;

  const MagicStarterInvitationPreview({
    required this.teamName,
    required this.email,
    required this.role,
    this.inviterName,
    this.expiresAt,
  });

  /// Reads the `data` object of a preview answer; a missing field reads as
  /// empty rather than throwing, since the answer comes off the wire.
  factory MagicStarterInvitationPreview.fromMap(Map<String, dynamic> data) {
    final Object? team = data['team'];
    final Object? inviter = data['inviter'];
    final Object? expiresAt = data['expires_at'];

    return MagicStarterInvitationPreview(
      teamName: team is Map ? '${team['name'] ?? ''}' : '',
      inviterName: inviter is Map && inviter['name'] is String
          ? inviter['name'] as String
          : null,
      email: '${data['email'] ?? ''}',
      role: '${data['role'] ?? ''}',
      expiresAt: expiresAt is String ? DateTime.tryParse(expiresAt) : null,
    );
  }
}
