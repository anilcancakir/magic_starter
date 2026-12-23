import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../facades/magic_starter.dart';
import '../../../models/magic_starter_required_update.dart';
import '../../components/button/index.dart';
import '../../components/card/index.dart';
import '../../theme/magic_starter_tokens.dart';

/// The page the app stops at while the installed build is below the backend's
/// minimum (`app_update.required`).
///
/// Says why, names the installed and the required version, and sends the
/// person to the store. It offers no way past itself: the gate that shows it
/// opens on its own once a later read finds the build supported again.
///
/// ## Failure mode
///
/// A store page that does not open, or that is unknown because the App Store
/// id is not configured, adds a line telling the person to open the store
/// themselves.
class MagicStarterRequiredUpdateView extends StatefulWidget {
  /// Creates a [MagicStarterRequiredUpdateView].
  const MagicStarterRequiredUpdateView({super.key, required this.required});

  /// What the installed build is measured against, and where to update it.
  final MagicStarterRequiredUpdate required;

  @override
  State<MagicStarterRequiredUpdateView> createState() =>
      _MagicStarterRequiredUpdateViewState();
}

class _MagicStarterRequiredUpdateViewState
    extends State<MagicStarterRequiredUpdateView> {
  bool _storeFailed = false;

  Future<void> _openStore() async {
    final bool opened = await widget.required.openStore();
    if (mounted) setState(() => _storeFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final MagicStarterRequiredUpdate required = widget.required;

    return MagicStarter.view.makeLayout(
      'layout.guest',
      child: SafeArea(
        child: MSCard(
          child: WDiv(
            className: 'w-full flex flex-col items-stretch gap-6',
            children: [
              WDiv(
                className: 'w-full flex flex-col gap-2',
                children: [
                  Semantics(
                    header: true,
                    child: WText(
                      trans('magic_starter.required_update.title'),
                      className: 'text-2xl font-bold ${_role('text-fg')}',
                    ),
                  ),
                  WText(
                    trans('magic_starter.required_update.description'),
                    className: 'text-sm ${_role('text-fg-muted')}',
                  ),
                ],
              ),
              WDiv(
                className: 'w-full flex flex-col gap-3',
                children: [
                  _buildVersion(
                    'magic_starter.required_update.installed',
                    required.installedVersion,
                    required.installedBuild,
                  ),
                  _buildVersion(
                    'magic_starter.required_update.required',
                    required.minimumVersion,
                    required.minimumBuild,
                  ),
                ],
              ),
              MSButton(
                onPressed: _openStore,
                size: ButtonSize.lg,
                fullWidth: true,
                child: WText(
                  trans('magic_starter.required_update.button'),
                  className: 'text-center',
                ),
              ),
              if (_storeFailed)
                Semantics(
                  liveRegion: true,
                  child: WText(
                    trans('magic_starter.required_update.store_failed'),
                    className: 'text-sm ${_role('text-destructive')}',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// [label] over the version with its build, or the build alone when the
  /// version is unknown. Stacked rather than side by side, so both stay whole
  /// on a narrow screen with large text.
  Widget _buildVersion(String label, String? version, int build) {
    return WDiv(
      className: 'w-full flex flex-col gap-0.5',
      children: [
        WText(trans(label), className: 'text-xs ${_role('text-fg-muted')}'),
        WText(
          version == null ? '$build' : '$version ($build)',
          className: 'text-base font-medium ${_role('text-fg')}',
        ),
      ],
    );
  }

  String _role(String role) =>
      MagicStarterTokens.role(WindTheme.maybeDataOf(context), role);
}
