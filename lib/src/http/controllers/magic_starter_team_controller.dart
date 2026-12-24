import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../models/magic_starter_team.dart';
import '../../support/refusal_message.dart';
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

  /// The team [members] were loaded for, or null while none were: a reader
  /// that acts on the active team checks the list is that team's.
  dynamic get membersTeamId => _membersTeamId;
  dynamic _membersTeamId;

  /// Pending invitations.
  final ValueNotifier<List<Map<String, dynamic>>> invitations = ValueNotifier(
    [],
  );

  /// The invitation the accept screen shows; null until
  /// [fetchInvitationPreview] has a `200` for it.
  MagicStarterInvitationPreview? invitationPreview;

  /// The token [fetchInvitationPreview] was last called with, or null before
  /// the first call. A page that finds another token here shows another
  /// invitation than its own and reads again.
  String? get invitationToken => _invitationToken;
  String? _invitationToken;

  /// Counts the preview reads, so that only the last one started is shown, and
  /// a refused accept that answers after a newer one is not.
  int _previewRead = 0;

  /// What stands between the visitor and the team, or null while nothing
  /// does. Set by [fetchInvitationPreview] and [doAcceptInvitation].
  MagicStarterInvitationIssue? invitationIssue;

  /// The invited address as the server masked it in an `email_mismatch`
  /// answer; null otherwise.
  String? invitationMaskedEmail;

  /// Whether a write is in flight. Every write refuses to start while one is,
  /// answering false without sending, so a caller that reports a false as a
  /// failure checks this first.
  bool get isSubmitting => _isSubmitting;

  /// Why the last read of [members] failed, or null when it did not. A list
  /// that could not be read is not an empty one.
  String? get membersError => _membersError;
  String? _membersError;

  /// Why the last read of [invitations] failed, or null when it did not.
  String? get invitationsError => _invitationsError;
  String? _invitationsError;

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
    _membersError = null;
    _invitationsError = null;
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
      if (membersResponse.successful) {
        final data = membersResponse['data'];
        if (data is List) {
          _membersTeamId = teamId;
          members.value = data
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } else {
        _membersError = refusalMessage(
          membersResponse,
          fallback: trans('errors.unexpected'),
        );
      }
      if (invitationsResponse.successful) {
        final data = invitationsResponse['data'];
        if (data is List) {
          invitations.value = data
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } else {
        _invitationsError = refusalMessage(
          invitationsResponse,
          fallback: trans('errors.unexpected'),
        );
      }
      if (_membersError ?? _invitationsError case final String error) {
        setError(error);
      } else {
        setSuccess(true);
      }
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.loadMembersAndInvitations] $e\n$stackTrace',
      );
      if (_memberReads.isCurrent(token)) {
        _membersError = trans('errors.unexpected');
        _invitationsError = trans('errors.unexpected');
        setError(trans('errors.unexpected'));
      }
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.cancel_invite_failed'),
          ),
        );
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.create_failed'),
          ),
        );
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.update_failed'),
          ),
        );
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
  /// current team to the next one, so the session follows it before this
  /// returns (see [_leaveDeletedTeam]). Once the DELETE succeeded the answer
  /// is `true`: the team is gone whatever happens while settling the session.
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.delete_failed'),
          ),
        );
        return false;
      }

      await _leaveDeletedTeam(teamId);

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

  /// Puts the session on a team that still exists once [deletedId] is gone.
  ///
  /// The delete answer carries no user, so the user is read back and applied
  /// through [_applySwitchedUser]. When the read fails or names no signed-in
  /// user, `Auth.restore()` is not the first answer: it puts the CACHED user
  /// back, still on the deleted team, and the session identity waits for a
  /// background sync. A remaining team is switched to instead, and the restore
  /// is left for when that is not possible either (see [_switchAfterDelete]).
  /// Whatever happens, [currentTeamId] does not end on [deletedId]; a failure
  /// is logged, not rethrown, since the team is already gone.
  Future<void> _leaveDeletedTeam(Object deletedId) async {
    try {
      // 1. Follow the team the server already moved the user to.
      final Map<String, dynamic>? user = await _readServerUser();
      if (user != null && _isSignedInUser(user)) {
        await _applySwitchedUser({'data': user});
      } else {
        // 2. Nothing to follow: move the server to a remaining team ourselves.
        // Pointed there first, so a throw on the way does not leave
        // [activeTeamId] falling back to a resolver still on the old team.
        final MagicStarterTeam? next = _teamToLandOnAfter(deletedId);
        currentTeamId.value = next?.id;
        await _switchAfterDelete(next);
      }

      // 3. A resolver that still calls the deleted team current (a switch
      // answer with no user falls back to the restore) is not followed.
      final Object? current = MagicStarter.teamResolver?.currentTeam()?.id;
      currentTeamId.value = current != null && '$current' != '$deletedId'
          ? current
          : _teamToLandOnAfter(deletedId)?.id;
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.deleteTeam] settling the session after '
        'the delete failed: $e\n$stackTrace',
      );
      if ('${currentTeamId.value}' == '$deletedId') currentTeamId.value = null;
    }
  }

  /// Reads the signed-in user from the server, or null when the read fails
  /// or its answer holds no user.
  ///
  /// Through the active guard's own `userEndpoint` and `extractUserData` when
  /// it is a [BaseGuard], so the read matches the guard's own sync; any other
  /// guard reads `auth.endpoints.user` (`/auth/user` by default) and takes the
  /// user from `data`.
  Future<Map<String, dynamic>?> _readServerUser() async {
    final Guard guard = Auth.guard();
    final String endpoint =
        (guard is BaseGuard ? guard.userEndpoint : null) ??
        Config.get<String>('auth.endpoints.user') ??
        '/auth/user';

    final MagicResponse response = await Http.get(endpoint);
    if (!response.successful) {
      Log.error(
        '[MagicStarterTeamController.deleteTeam] user read after the delete '
        'failed (${response.statusCode})',
      );
      return null;
    }

    final Object? body = response.data;
    if (body is! Map<String, dynamic>) return null;
    if (guard is BaseGuard) return guard.extractUserData(body);

    final Object? user = body['data'];
    return user is Map<String, dynamic> ? user : null;
  }

  /// The team to land on once [deletedId] is gone: the personal team, else
  /// the first other team the resolver lists; null when it lists none.
  MagicStarterTeam? _teamToLandOnAfter(Object deletedId) {
    final List<MagicStarterTeam> remaining = [
      ...?MagicStarter.teamResolver?.allTeams().where(
        (MagicStarterTeam team) => '${team.id}' != '$deletedId',
      ),
    ];
    if (remaining.isEmpty) return null;

    return remaining.firstWhere(
      (MagicStarterTeam team) => team.isPersonalTeam,
      orElse: () => remaining.first,
    );
  }

  /// Switches the server's current team to [team] and applies the answer the
  /// way [switchTeam] does.
  ///
  /// When there is no team or the switch fails (the connection that lost the
  /// user read usually loses this too), the session is handed to
  /// `Auth.restore()`: it keeps the cached user for now, but queues the user
  /// sync that nothing else would start, and the server already moved the
  /// user off the deleted team when it answered the DELETE.
  Future<void> _switchAfterDelete(MagicStarterTeam? team) async {
    if (team == null) {
      Log.error(
        '[MagicStarterTeamController.deleteTeam] no remaining team to switch '
        'to after the delete',
      );
      await Auth.restore();
      return;
    }

    final MagicResponse response = await Http.put(
      '/user/current-team',
      data: {'team_id': team.id},
    );
    if (!response.successful) {
      Log.error(
        '[MagicStarterTeamController.deleteTeam] switch to team ${team.id} '
        'after the delete failed (${response.statusCode})',
      );
      await Auth.restore();
      return;
    }

    await _applySwitchedUser(response.data);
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.invite_failed'),
          ),
        );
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.member_remove_failed'),
          ),
        );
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.switch_failed'),
          ),
        );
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
  /// (`404` not found, `410` expired). Needs no session. The answer of an
  /// earlier call still out is dropped: it may be of another invitation than
  /// the one the screen accepts.
  ///
  /// [quietStart] sets the loading state without notifying, for a caller in
  /// a view's build phase; the answer notifies after the await.
  Future<void> fetchInvitationPreview(
    String token, {
    bool quietStart = false,
  }) async {
    final int read = ++_previewRead;
    _invitationToken = token;
    invitationPreview = null;
    invitationIssue = null;
    invitationMaskedEmail = null;
    validationErrors = {};
    setState(null, status: const RxStatus.loading(), notify: !quietStart);

    try {
      final response = await Http.get('/invitations/$token');
      if (read != _previewRead) return;

      if (_settleDeadInvitation(response)) return;

      final Object? data = response['data'];
      if (!response.successful || data is! Map<String, dynamic>) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('teams.invitation_load_failed'),
          ),
        );
        return;
      }

      invitationPreview = MagicStarterInvitationPreview.fromMap(data);
      setEmpty();
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterTeamController.fetchInvitationPreview] $e\n$stackTrace',
      );
      if (read != _previewRead) return;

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
  /// server's message as the error. A refusal that arrives after another
  /// [fetchInvitationPreview] started is not shown: the screen has moved on to
  /// the invitation read there.
  Future<bool> doAcceptInvitation({
    required String token,
    bool confirmEmailMismatch = false,
  }) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;
    final int read = _previewRead;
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
        if (read == _previewRead) _settleRefusedAccept(response);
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
      if (read == _previewRead) setError(trans('errors.unexpected'));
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
      setError(
        refusalMessage(
          response,
          fallback: trans('teams.invitation_wrong_email'),
        ),
      );
      return;
    }

    handleApiError(
      response,
      fallback: refusalMessage(
        response,
        fallback: trans('teams.accept_invite_failed'),
      ),
    );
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
    _membersTeamId = null;
    _membersError = null;
    _invitationsError = null;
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
