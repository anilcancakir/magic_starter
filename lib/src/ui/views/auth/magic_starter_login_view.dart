import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show
        ButtonIntent,
        ButtonSize,
        MSButton,
        MSSocialDivider,
        MagicStarterPasswordToggle;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/concerns/navigates_routes.dart';
import '../../../http/controllers/magic_starter_auth_controller.dart';
import '../../../http/controllers/magic_starter_guest_auth_controller.dart';
import '../../components/page_header/tap_area.dart';
import '../../theme/magic_starter_tokens.dart';
import '../../widgets/magic_starter_auth_form_card.dart';
import '../../widgets/magic_starter_social_buttons.dart';

/// Login view with dynamic identity field support.
///
/// Renders the appropriate identity input (email, phone, or a toggle between
/// both) based on [MagicStarterConfig.emailIdentity] and
/// [MagicStarterConfig.phoneIdentity] at runtime.
class MagicStarterLoginView
    extends MagicStatefulView<MagicStarterAuthController> {
  const MagicStarterLoginView({super.key});

  @override
  State<MagicStarterLoginView> createState() => _MagicStarterLoginViewState();
}

class _MagicStarterLoginViewState
    extends
        MagicStatefulViewState<
          MagicStarterAuthController,
          MagicStarterLoginView
        > {
  /// Both email and phone fields are always declared — the controller decides
  /// which one to include in the payload based on identity mode.
  late final form = MagicFormData({
    'email': '',
    'phone': '',
    'password': '',
    'remember_me': false,
  }, controller: controller);

  bool _obscurePassword = true;

  /// Tracks whether the user has toggled to phone input in "both" mode.
  bool _usePhone = false;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then. Magic already dropped
    // the validation errors.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
  }

  bool _nextRead = false;

  // A link may send the visitor here with `?next=`; any sign-in from this page
  // then ends there. Read once, here because initState has no route state.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nextRead) return;
    _nextRead = true;

    // A host may pump the view with no router above it, and the query reader
    // throws there.
    if (GoRouter.maybeOf(context) == null) return;

    MagicStarterNextPath.remember(
      MagicRouter.instance.queryParameterOf(context, 'next'),
    );
  }

  @override
  void onClose() => form.dispose();

  Future<void> _submit() async {
    if (!form.validate()) return;

    await controller.doLogin(
      email: form.get('email'),
      phone: form.get('phone'),
      password: form.get('password'),
      rememberMe: form.value<bool>('remember_me'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return controller.renderState(
      (_) => _buildForm(),
      onEmpty: _buildForm(),
      // The group must outlive the request: leaving the tree cancels it, and a
      // save after the response would find no credentials to commit.
      onLoading: _buildForm(),
      onError: (message) => _buildForm(errorMessage: message),
    );
  }

  Widget _buildForm({String? errorMessage}) {
    final isLoading = controller.isLoading;

    final headerSlot = MagicStarter.view.buildSlot(
      'auth.login',
      'header',
      context,
    );
    final formFooterSlot = MagicStarter.view.buildSlot(
      'auth.login',
      'formFooter',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.login',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans('auth.login_title'),
      subtitle: trans('auth.login_subtitle'),
      errorMessage: errorMessage,
      child: MagicForm(
        formData: form,
        child: AutofillGroup(
          // Cancel, never commit: the default commit offers to save a wrong
          // password when the viewer leaves after a failed attempt.
          onDisposeAction: AutofillContextAction.cancel,
          child: WDiv(
            className: 'flex flex-col items-stretch',
            children: [
              ?headerSlot,

              // Social login over the fields, which the theme hides unless a
              // host moves the block here.
              ?_buildSocialBlock(aboveFields: true),
              _buildIdentityField(),
              const WSpacer(className: 'h-4'),
              WFormInput(
                label: trans('attributes.password'),
                controller: form['password'],
                onSubmitted: (_) => _submit(),
                placeholder: trans('fields.password_placeholder'),
                type: _obscurePassword ? InputType.password : InputType.text,
                autofillHints: const [AutofillHints.password],
                validator: rules([Required()], field: 'password'),
                suffix: MagicStarterPasswordToggle(
                  obscured: _obscurePassword,
                  onToggle: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                className: MagicStarter.formTheme.authInputClassName,
                placeholderClassName:
                    MagicStarter.formTheme.placeholderClassName,
                labelClassName: MagicStarter.formTheme.labelClassName,
              ),
              // Both controls carry 12 of the gap above and below, for a thumb.
              const WSpacer(className: 'h-2'),
              WDiv(
                className: 'flex flex-row items-center justify-between',
                children: [
                  WFormCheckbox(
                    value: form.value<bool>('remember_me'),
                    onChanged: (value) => form.setValue('remember_me', value),
                    className:
                        '${MagicStarter.formTheme.focusRingOf(context)} '
                        'focus:rounded',
                    // A class token rather than a Flexible: the theme's class
                    // is the host's, and WText wraps itself when it carries a
                    // flex token of its own, which a second wrapper would turn
                    // into a ParentDataWidget error.
                    label: WText(
                      trans('auth.remember_me'),
                      className:
                          'flex-initial py-3 ${MagicStarter.formTheme.checkboxLabelClassName}',
                    ),
                  ),
                  magicStarterTouchTarget(
                    WAnchor(
                      onTap: () => MagicRoute.to(
                        '${MagicStarterConfig.authPrefix()}/forgot-password',
                      ),
                      // A WText paints no ring, so the div around it does. The
                      // padding is inside it: the outline is as tall as the link.
                      child: WDiv(
                        className:
                            '${MagicStarter.formTheme.focusRingOf(context)} py-3',
                        child: WText(
                          trans('auth.forgot_password'),
                          className: MagicStarter.formTheme.linkClassName,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const WSpacer(className: 'h-3'),
              // Submit. The container's `items-*` sets the button's width:
              // Wind stretches only a Wind child, so the button sits in a
              // bare WDiv.
              WDiv(
                className:
                    MagicStarter.authTheme.loginSubmitContainerClassName ??
                    MagicStarter.authTheme.submitContainerClassName,
                children: [
                  WDiv(
                    child: MSButton(
                      isLoading: isLoading,
                      onPressed: _submit,
                      size: ButtonSize.lg,
                      className:
                          MagicStarter.authTheme.loginSubmitButtonClassName ??
                          MagicStarter.authTheme.submitButtonClassName ??
                          MagicStarter.formTheme.primaryButtonClassName,
                      child: WText(
                        trans('auth.login_title'),
                        className: 'text-center',
                      ),
                    ),
                  ),
                ],
              ),
              if (MagicStarterConfig.hasGuestAuthFeatures()) ...[
                const WSpacer(className: 'h-4'),
                MSButton(
                  onPressed:
                      MagicStarterGuestAuthController.instance.doGuestLogin,
                  isLoading: isLoading,
                  intent: ButtonIntent.secondary,
                  size: ButtonSize.md,
                  className: MagicStarter.authTheme.guestButtonClassName,
                  child: WText(
                    trans('magic_starter.auth.continue_as_guest'),
                    className: 'text-center',
                  ),
                ),
              ],
              ?formFooterSlot,

              // Social login under the submit.
              ?_buildSocialBlock(aboveFields: false),
              if (MagicStarterConfig.hasRegistrationFeatures()) ...[
                magicStarterTouchTarget(
                  WAnchor(
                    // Sign in and sign up swap places, so Back leaves both.
                    onTap: () => MagicRoute.replace(
                      '${MagicStarterConfig.authPrefix()}/register',
                    ),
                    // The gap above is part of the link, for a thumb.
                    child: WDiv(
                      // A column, since a row gives the line no width to wrap in.
                      className: 'flex flex-col items-center pt-6',
                      // The ring hugs the line rather than the full-width row.
                      child: WDiv(
                        className:
                            'wrap justify-center gap-x-1 '
                            '${MagicStarter.formTheme.focusRingOf(context)}',
                        children: [
                          WText(
                            trans('auth.dont_have_account'),
                            className: MagicStarter
                                .authTheme
                                .registrationLinkClassName,
                          ),
                          WText(
                            trans('auth.sign_up'),
                            className: MagicStarter
                                .authTheme
                                .registrationLinkTextClassName,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              ?footerSlot,
            ],
          ),
        ),
      ),
    );
  }

  /// The social sign-in block in one of its two places: the provider buttons
  /// over a divider [aboveFields], a divider over the buttons under the
  /// submit. The theme's classes decide which of the two shows, per
  /// breakpoint. Null while social login is off or no bridge is set.
  Widget? _buildSocialBlock({required bool aboveFields}) {
    final socialAuth = MagicStarter.socialAuth;
    if (!MagicStarterConfig.hasSocialLoginFeatures() || socialAuth == null) {
      return null;
    }

    final theme = MagicStarter.authTheme;
    final buttons = MagicStarterSocialButtons(
      socialAuth: socialAuth,
      onSelected: controller.doSocialSignIn,
      isLoading: controller.isLoading,
      busyProvider: controller.pendingSocialProvider,
    );

    if (aboveFields) {
      return WDiv(
        className: theme.socialAboveFieldsClassName,
        children: [
          buttons,
          MSSocialDivider(labelKey: theme.socialAboveFieldsDividerLabelKey),
        ],
      );
    }

    return WDiv(
      className: theme.socialBelowSubmitClassName,
      children: [
        MSSocialDivider(labelKey: theme.socialBelowSubmitDividerLabelKey),
        buttons,
      ],
    );
  }

  /// Builds the identity input section based on the active mode.
  ///
  /// - Email-only: renders a single email `WFormInput`.
  /// - Phone-only: renders a single phone `WFormInput`.
  /// - Both: renders a tab-style toggle and the selected input below.
  Widget _buildIdentityField() {
    final emailMode = MagicStarterConfig.emailIdentity();
    final phoneMode = MagicStarterConfig.phoneIdentity();

    if (emailMode && phoneMode) {
      return _buildIdentityToggle();
    }

    if (phoneMode) {
      return _buildPhoneInput();
    }

    // Default: email-only.
    return _buildEmailInput();
  }

  /// Email input field.
  Widget _buildEmailInput() {
    final formTheme = MagicStarter.formTheme;

    return WFormInput(
      label: trans('attributes.email'),
      controller: form['email'],
      placeholder: trans('fields.email_placeholder'),
      type: InputType.email,
      autofillHints: const [AutofillHints.username, AutofillHints.email],
      validator: rules([Required(), Email()], field: 'email'),
      className: formTheme.authInputClassName,
      placeholderClassName: formTheme.placeholderClassName,
      labelClassName: formTheme.labelClassName,
    );
  }

  /// Phone input field.
  Widget _buildPhoneInput() {
    final formTheme = MagicStarter.formTheme;

    return WFormInput(
      label: trans('attributes.phone'),
      controller: form['phone'],
      placeholder: trans('fields.phone_placeholder'),
      type: InputType.text,
      autofillHints: const [AutofillHints.telephoneNumber],
      validator: rules([Required()], field: 'phone'),
      className: formTheme.authInputClassName,
      placeholderClassName: formTheme.placeholderClassName,
      labelClassName: formTheme.labelClassName,
    );
  }

  /// Segmented-control toggle + dynamic input for "both" identity mode.
  ///
  /// Renders an iOS-style pill selector with icons above the active input.
  Widget _buildIdentityToggle() {
    return WDiv(
      className: 'flex flex-col gap-4',
      children: [
        // Segmented control track.
        WDiv(
          className: 'gap-2 flex flex-row',
          children: [
            _buildSegment(
              icon: Icons.email_outlined,
              label: trans('attributes.email'),
              isActive: !_usePhone,
              onTap: () => setState(() => _usePhone = false),
            ),
            _buildSegment(
              icon: Icons.phone_outlined,
              label: trans('attributes.phone'),
              isActive: _usePhone,
              onTap: () => setState(() => _usePhone = true),
            ),
          ],
        ),
        if (_usePhone) _buildPhoneInput() else _buildEmailInput(),
      ],
    );
  }

  /// Single segment pill inside the identity toggle.
  Widget _buildSegment({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    // flex-1 must be on a direct Flex child — WAnchor breaks the chain,
    // so the Expanded wrapper lives outside the gesture detector.
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );

    return WDiv(
      className: 'flex-1',
      children: [
        WAnchor(
          onTap: onTap,
          child: WDiv(
            className: isActive
                ? 'py-2.5 px-3 rounded-lg border border-color-border bg-surface-container-high shadow-sm'
                : 'py-2.5 px-3 rounded-lg border border-color-border',
            children: [
              WDiv(
                className: 'flex flex-row items-center justify-center gap-2',
                children: [
                  WIcon(
                    icon,
                    className: isActive
                        ? '$brand text-lg'
                        : 'text-fg-muted text-lg',
                  ),
                  WText(
                    label,
                    className: isActive
                        ? 'text-sm font-semibold text-fg'
                        : 'text-sm font-medium text-fg-muted',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
