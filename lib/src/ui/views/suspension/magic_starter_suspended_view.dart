import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_profile_controller.dart';
import '../../../models/magic_starter_suspension.dart';
import '../../components/button/index.dart';
import '../../components/card/index.dart';
import '../../theme/magic_starter_tokens.dart';
import '../settings/security/magic_starter_sessions_view.dart'
    show confirmAndDeleteAccount;

/// The page the app stops at while the server refuses the signed-in account
/// (`account.suspended`).
///
/// Says why and until when, and offers what the server still allows: the
/// appeal when it names one, a new check, deleting the account, the billing
/// page while `billing` is on and the app mounts it, and signing out. The page
/// leaves by itself once the server lifts the suspension.
///
/// ## Failure mode
///
/// An appeal that does not open, a check that finds the account still
/// suspended and one the server did not answer each add a line that a screen
/// reader announces.
class MagicStarterSuspendedView extends StatefulWidget {
  /// Creates a [MagicStarterSuspendedView].
  const MagicStarterSuspendedView({super.key, required this.suspension});

  /// What the server said about the account.
  final MagicStarterSuspension suspension;

  @override
  State<MagicStarterSuspendedView> createState() =>
      _MagicStarterSuspendedViewState();
}

class _MagicStarterSuspendedViewState extends State<MagicStarterSuspendedView> {
  bool _appealFailed = false;
  bool _isChecking = false;

  /// What the last check found, `null` before one and while one runs.
  MagicStarterSuspensionCheck? _found;

  Future<void> _openAppeal() async {
    final bool opened = await widget.suspension.openAppeal();
    if (mounted) setState(() => _appealFailed = !opened);
  }

  Future<void> _checkAgain() async {
    if (_isChecking) return;
    setState(() {
      _isChecking = true;
      _found = null;
    });

    final MagicStarterSuspensionCheck found = await widget.suspension
        .checkAgain();
    if (!mounted) return;

    setState(() {
      _isChecking = false;
      _found = found;
    });
  }

  /// Pushed rather than opened with `MagicRoute.to`, so this page stays under
  /// it for every kind of back.
  Future<void> _deleteAccount() async {
    final String? page = MagicStarterConfig.accountDeletionRoute();
    if (page != null) {
      MagicRoute.push(page);
      return;
    }

    await confirmAndDeleteAccount(
      context,
      Magic.findOrPut(MagicStarterProfileController.new),
    );
  }

  /// Whether the app has a page at [path] that opens over this one.
  static bool _canOpen(String path) =>
      MagicStarterConfig.isOpenWhileSuspended(Uri(path: path).path) &&
      MagicRouter.instance.allRoutes.any((route) => route.fullPath == path);

  static bool get _canDelete {
    final String? page = MagicStarterConfig.accountDeletionRoute();

    return Gate.allows('starter.delete-account') &&
        (page == null || _canOpen(page));
  }

  static bool get _canManageSubscription =>
      MagicStarterConfig.hasBillingFeatures() &&
      _canOpen(MagicStarterConfig.billingRoute());

  @override
  Widget build(BuildContext context) {
    return MagicStarter.view.makeLayout(
      'layout.guest',
      child: SafeArea(
        child: MSCard(
          child: WDiv(
            className: 'w-full flex flex-col items-stretch gap-6',
            children: [_buildFacts(), _buildActions()],
          ),
        ),
      ),
    );
  }

  Widget _buildFacts() {
    final String message = widget.suspension.message;
    final DateTime? until = widget.suspension.until;

    return WDiv(
      className: 'w-full flex flex-col gap-2',
      children: [
        Semantics(
          header: true,
          child: WText(
            trans('magic_starter.suspended.title'),
            className: 'text-2xl font-bold ${_role('text-fg')}',
          ),
        ),
        WText(
          message.isEmpty
              ? trans('magic_starter.suspended.description')
              : message,
          className: 'text-base ${_role('text-fg')}',
        ),
        WText(
          until == null
              ? trans('magic_starter.suspended.no_end')
              : trans('magic_starter.suspended.until', {
                  'date': Jiffy.parseFromDateTime(
                    MagicStarter.dateInTimeZone(until),
                  ).yMMMMdjm,
                }),
          className: 'text-sm ${_role('text-fg-muted')}',
        ),
      ],
    );
  }

  Widget _buildActions() {
    return WDiv(
      className: 'w-full flex flex-col items-stretch gap-3',
      children: [
        if (widget.suspension.appealUrl != null)
          _buildButton('magic_starter.suspended.appeal', _openAppeal),
        if (_appealFailed)
          _buildLine('magic_starter.suspended.appeal_failed', isError: true),
        _buildButton(
          'magic_starter.suspended.check',
          _checkAgain,
          intent: ButtonIntent.secondary,
          isLoading: _isChecking,
        ),
        if (_found == MagicStarterSuspensionCheck.stillSuspended)
          _buildLine('magic_starter.suspended.still_suspended'),
        if (_found == MagicStarterSuspensionCheck.failed)
          _buildLine('magic_starter.suspended.check_failed', isError: true),
        if (_canManageSubscription)
          _buildButton(
            'magic_starter.suspended.subscription',
            () => MagicRoute.push(MagicStarterConfig.billingRoute()),
            intent: ButtonIntent.ghost,
          ),
        if (_canDelete)
          _buildButton(
            'magic_starter.profile.delete_account.button',
            _deleteAccount,
            intent: ButtonIntent.ghost,
          ),
        _buildButton(
          'auth.logout',
          MagicStarter.signOut,
          intent: ButtonIntent.ghost,
        ),
      ],
    );
  }

  Widget _buildButton(
    String label,
    VoidCallback onPressed, {
    ButtonIntent intent = ButtonIntent.primary,
    bool isLoading = false,
  }) {
    return MSButton(
      onPressed: onPressed,
      intent: intent,
      size: ButtonSize.lg,
      fullWidth: true,
      isLoading: isLoading,
      child: WText(trans(label), className: 'text-center'),
    );
  }

  Widget _buildLine(String label, {bool isError = false}) {
    return Semantics(
      liveRegion: true,
      child: WText(
        trans(label),
        className:
            'text-sm ${_role(isError ? 'text-destructive' : 'text-fg-muted')}',
      ),
    );
  }

  String _role(String role) =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), role);
}
