import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart' show ButtonSize, MSButton;

import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_auth_controller.dart';
import '../../widgets/magic_starter_auth_form_card.dart';

class MagicStarterForgotPasswordView
    extends MagicStatefulView<MagicStarterAuthController> {
  const MagicStarterForgotPasswordView({super.key});

  @override
  State<MagicStarterForgotPasswordView> createState() =>
      _MagicStarterForgotPasswordViewState();
}

class _MagicStarterForgotPasswordViewState
    extends
        MagicStatefulViewState<
          MagicStarterAuthController,
          MagicStarterForgotPasswordView
        > {
  static const _iconCheck = Icons.check_circle_outline;

  late final form = MagicFormData({'email': ''}, controller: controller);

  @override
  void onInit() {
    controller.clearErrors();
    controller.setEmpty();
  }

  @override
  void onClose() => form.dispose();

  Future<void> _submit() async {
    if (!form.validate()) return;
    await controller.doForgotPassword(email: form.get('email'));
  }

  @override
  Widget build(BuildContext context) {
    return controller.renderState(
      (_) => _buildSuccess(context),
      onEmpty: _buildForm(context),
      onError: (message) => _buildForm(context, errorMessage: message),
    );
  }

  Widget _buildSuccess(BuildContext context) {
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans('auth.forgot_password_title'),
      subtitle: trans('auth.forgot_password_subtitle'),
      child: WDiv(
        className: 'flex flex-col items-center gap-4',
        children: [
          WDiv(
            className: MagicStarter.authTheme.successMarkClassName,
            child: WIcon(
              _iconCheck,
              className: MagicStarter.authTheme.successMarkIconClassName,
            ),
          ),
          WText(
            trans('auth.reset_link_sent'),
            className: MagicStarter.authTheme.successMessageClassName,
          ),
          const WSpacer(className: 'h-2'),
          WAnchor(
            onTap: () => MagicRoute.to('/auth/login'),
            child: WDiv(
              className: MagicStarter.formTheme.focusRingClassName,
              child: WText(
                trans('auth.back_to_login'),
                className: MagicStarter.formTheme.linkClassName,
              ),
            ),
          ),
          if (footerSlot != null) ...[
            const WSpacer(className: 'h-2'),
            footerSlot,
          ],
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, {String? errorMessage}) {
    final isLoading = controller.isLoading;
    final headerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.forgot_password',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans('auth.forgot_password_title'),
      subtitle: trans('auth.forgot_password_subtitle'),
      errorMessage: errorMessage,
      child: MagicForm(
        formData: form,
        child: WDiv(
          className: 'flex flex-col items-stretch',
          children: [
            if (headerSlot != null) ...[
              headerSlot,
              const WSpacer(className: 'h-4'),
            ],
            WFormInput(
              label: trans('attributes.email'),
              controller: form['email'],
              placeholder: trans('fields.email_placeholder'),
              type: InputType.email,
              autofillHints: const [AutofillHints.email],
              validator: rules([Required(), Email()], field: 'email'),
              className: MagicStarter.formTheme.inputClassName,
              placeholderClassName: MagicStarter.formTheme.placeholderClassName,
              labelClassName: MagicStarter.formTheme.labelClassName,
            ),
            const WSpacer(className: 'h-6'),
            // The container's `items-*` sets the button's width: Wind
            // stretches only a Wind child, so the button sits in a bare WDiv.
            WDiv(
              className: MagicStarter.authTheme.submitContainerClassName,
              children: [
                WDiv(
                  child: MSButton(
                    isLoading: isLoading,
                    onPressed: _submit,
                    size: ButtonSize.lg,
                    className:
                        MagicStarter.authTheme.submitButtonClassName ??
                        MagicStarter.formTheme.primaryButtonClassName,
                    child: WText(
                      trans('auth.send_reset_link'),
                      className: 'text-center',
                    ),
                  ),
                ),
              ],
            ),
            const WSpacer(className: 'h-6'),
            WAnchor(
              onTap: () => MagicRoute.to('/auth/login'),
              child: WDiv(
                className: MagicStarter.authTheme.linkRowClassName,
                child: WDiv(
                  className: MagicStarter.formTheme.focusRingClassName,
                  child: WText(
                    trans('auth.back_to_login'),
                    className: MagicStarter.formTheme.linkClassName,
                  ),
                ),
              ),
            ),
            if (footerSlot != null) ...[
              const WSpacer(className: 'h-4'),
              footerSlot,
            ],
          ],
        ),
      ),
    );
  }
}
