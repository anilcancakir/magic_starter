import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../../configuration/magic_starter_config.dart';
import '../../../../http/controllers/magic_starter_profile_controller.dart';
import '../../../../support/refusal_message.dart';
import '../../../components/button/index.dart';
import '../../../components/page_scaffold/index.dart';
import '../../../components/settings_section/index.dart';
import '../../../theme/magic_starter_tokens.dart';
import '../../../widgets/magic_starter_timezone_select.dart';

/// Timezone settings sub-page — debounced timezone selector persisted to the
/// profile.
///
/// Reuses [MagicStarterTimezoneSelect] (the same debounced, API-backed select
/// from the long-form profile view) and saves the chosen identifier via
/// [MagicStarterProfileController.doUpdateProfile] (the `timezone` field). The
/// controller restores auth state on success.
///
/// `doUpdateProfile` requires `name` and `email`; both are carried over from
/// the current authenticated user so a timezone-only save does not blank them.
class MagicStarterTimezoneView
    extends MagicStatefulView<MagicStarterProfileController> {
  const MagicStarterTimezoneView({super.key});

  @override
  State<MagicStarterTimezoneView> createState() =>
      _MagicStarterTimezoneViewState();
}

class _MagicStarterTimezoneViewState
    extends
        MagicStatefulViewState<
          MagicStarterProfileController,
          MagicStarterTimezoneView
        > {
  /// Single-field form for the timezone identifier.
  late final form = MagicFormData({'timezone': ''}, controller: controller);

  /// Isolated save-button spinner, decoupled from the controller's global
  /// loading flag (mirrors the source view's per-section notifier pattern).
  final ValueNotifier<bool> _saveLoading = ValueNotifier<bool>(false);

  /// Why the last save was refused, shown above the button.
  String? _error;

  @override
  void onInit() {
    final user = Auth.user();
    form.set('timezone', user?.get<String>('timezone') ?? '');
    controller.resetQuietly();
  }

  @override
  void onClose() {
    form.dispose();
    _saveLoading.dispose();
  }

  /// Persists the selected timezone through the profile controller.
  ///
  /// Carries `name`/`email` from the current user since `doUpdateProfile`
  /// requires them; the controller restores auth state on success.
  Future<void> _submit() async {
    if (controller.isSubmitting) return;

    setState(() => _error = null);
    final user = Auth.user();
    final bool saved;
    _saveLoading.value = true;
    try {
      saved = await controller.withoutNotifying(
        () => controller.doUpdateProfile(
          name: user?.get<String>('name') ?? '',
          email: user?.get<String>('email') ?? '',
          timezone: form.get('timezone'),
        ),
      );
    } finally {
      _saveLoading.value = false;
    }
    if (saved || !mounted) return;

    setState(() {
      _error = undrawnRefusal(
        controller,
        controller.rxStatus,
        subject: 'timezone',
        fallback: trans('profile.update_failed'),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final destructiveText = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-destructive',
    );

    return MSPageScaffold(
      title: trans('profile.timezone_label'),
      subtitle: trans('magic_starter.timezone.subtitle'),
      backLabel: trans('profile.settings'),
      backFallback: MagicStarterConfig.settingsHubRoute(),
      children: [
        MSSettingsSection(
          children: [
            WDiv(
              className: 'flex flex-col gap-4 px-5 py-4',
              children: [
                MagicStarterTimezoneSelect(
                  value: form.get('timezone'),
                  onChanged: (v) =>
                      setState(() => form.set('timezone', v ?? '')),
                  label: trans('profile.timezone_label'),
                ),
              ],
            ),
          ],
        ),
        if (_error != null)
          WText(_error!, className: 'text-sm $destructiveText px-1'),
        // Save action sits BELOW the card (outside the grouped section).
        WDiv(
          className: 'flex justify-end',
          children: [
            MagicBuilder<bool>(
              listenable: _saveLoading,
              builder: (isSaving) => MSButton(
                onPressed: _submit,
                isLoading: isSaving,
                child: WText(trans('common.save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
