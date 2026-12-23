import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_team_controller.dart';
import '../../../support/refusal_message.dart';
import '../../components/button/index.dart';
import '../../components/card/card.dart';
import '../../components/page_scaffold/page_scaffold.dart';
import '../../theme/magic_starter_tokens.dart';

class MagicStarterTeamCreateView
    extends MagicStatefulView<MagicStarterTeamController> {
  const MagicStarterTeamCreateView({super.key});

  @override
  State<MagicStarterTeamCreateView> createState() =>
      _MagicStarterTeamCreateViewState();
}

class _MagicStarterTeamCreateViewState
    extends
        MagicStatefulViewState<
          MagicStarterTeamController,
          MagicStarterTeamCreateView
        > {
  late final form = MagicFormData({'name': ''}, controller: controller);

  /// Why the last create was refused, when the name field does not say it.
  String? _error;

  @override
  void onInit() {
    controller.resetQuietly();
  }

  @override
  void onClose() => form.dispose();

  Future<void> _submit() async {
    if (controller.isSubmitting) return;

    setState(() => _error = null);
    if (!form.validate()) return;

    final success = await controller.doCreate(name: form.get('name'));
    if (success) {
      MagicRoute.to(MagicStarterConfig.teamSettingsRoute());
      return;
    }
    if (!mounted) return;

    setState(() {
      _error = undrawnRefusal(
        controller,
        controller.rxStatus,
        drawn: const <String>{'name'},
        fallback: trans('teams.create_failed'),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final headerSlot = MagicStarter.view.buildSlot(
      'teams.create',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'teams.create',
      'footer',
      context,
    );

    return MSPageScaffold(
      title: trans('teams.create_team'),
      subtitle: trans('teams.create_team_subtitle'),
      backLabel: trans('teams.settings'),
      backFallback: MagicStarterConfig.teamSettingsRoute(),
      children: [?headerSlot, _buildForm(), ?footerSlot],
    );
  }

  Widget _buildForm() {
    final formTheme = MagicStarter.formTheme;
    final destructiveText = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-destructive',
    );

    return MagicForm(
      formData: form,
      child: MSCard(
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
            if (_error != null)
              WText(_error!, className: 'text-sm $destructiveText'),
            WDiv(
              className: 'flex justify-end',
              children: [
                MSButton(
                  onPressed: _submit,
                  isLoading: controller.isLoading,
                  child: WText(trans('teams.create_team')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
