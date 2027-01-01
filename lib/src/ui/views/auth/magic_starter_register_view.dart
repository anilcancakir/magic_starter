import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart'
    show
        ButtonSize,
        MSButton,
        MSSocialDivider,
        MagicStarterAuthTheme,
        MagicStarterPasswordToggle;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/concerns/navigates_routes.dart';
import '../../../http/controllers/magic_starter_auth_controller.dart';
import '../../components/page_header/tap_area.dart';
import '../../theme/magic_starter_tokens.dart';
import '../../widgets/magic_starter_auth_form_card.dart';
import '../../widgets/magic_starter_social_buttons.dart';

/// Registration view with dynamic identity field support.
///
/// Renders the appropriate identity input (email, phone, or both fields
/// together) based on [MagicStarterConfig.emailIdentity] and
/// [MagicStarterConfig.phoneIdentity] at runtime.
class MagicStarterRegisterView
    extends MagicStatefulView<MagicStarterAuthController> {
  const MagicStarterRegisterView({super.key});

  @override
  State<MagicStarterRegisterView> createState() =>
      _MagicStarterRegisterViewState();
}

class _MagicStarterRegisterViewState
    extends
        MagicStatefulViewState<
          MagicStarterAuthController,
          MagicStarterRegisterView
        > {
  /// Both email and phone fields are always declared — the controller decides
  /// which one to include in the payload based on identity mode.
  late final form = MagicFormData({
    'name': '',
    'email': '',
    'phone': '',
    'password': '',
    'password_confirmation': '',
  }, controller: controller);

  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  bool _subscribeNewsletter = false;

  @override
  void onInit() {
    // Quietly: this runs while the route is being built, and a page beneath on
    // the same controller cannot be marked dirty then. Magic already dropped
    // the validation errors.
    controller.setState(null, status: const RxStatus.empty(), notify: false);
  }

  bool _nextRead = false;

  // A link may send the visitor here with `?next=`; the sign-up (or a social
  // sign-in) from this page then ends there. Read once, here because
  // initState has no route state.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nextRead) return;
    _nextRead = true;

    // A host may pump the view with no router above it, and the query reader
    // throws there.
    if (GoRouter.maybeOf(context) == null) return;

    final MagicRouter router = MagicRouter.instance;
    MagicStarterNextPath.remember(router.queryParameterOf(context, 'next'));

    // An invitation link sends `email` and `invitation`: the address it was
    // sent to fills the form, and the token lets the server verify that
    // address and join the team when the visitor keeps it.
    final String? email = router.queryParameterOf(context, 'email');
    if (email != null && email.isNotEmpty) form.set('email', email);
    _invitation = router.queryParameterOf(context, 'invitation');
  }

  String? _invitation;

  @override
  void onClose() => form.dispose();

  Future<void> _submit() async {
    if (!form.validate()) return;

    await controller.doRegister(
      name: form.get('name'),
      email: form.get('email'),
      phone: form.get('phone'),
      invitation: _invitation,
      subscribeNewsletter: _subscribeNewsletter,
      password: form.get('password'),
      passwordConfirmation: form.get('password_confirmation'),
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
      'auth.register',
      'header',
      context,
    );
    final formFooterSlot = MagicStarter.view.buildSlot(
      'auth.register',
      'formFooter',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'auth.register',
      'footer',
      context,
    );

    return MagicStarterAuthFormCard(
      title: trans('auth.register_title'),
      subtitle: trans('auth.register_subtitle'),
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

              // The fields are the box's direct children, so a host grid
              // lays each one in its own cell.
              WDiv(
                className: MagicStarter.authTheme.registerFieldsClassName,
                children: [
                  // Name
                  WFormInput(
                    label: trans('attributes.name'),
                    controller: form['name'],
                    autofillHints: const [AutofillHints.name],
                    placeholder: trans('fields.name_placeholder'),
                    validator: rules([Required(), Min(2)], field: 'name'),
                    className: MagicStarter.formTheme.authInputClassName,
                    placeholderClassName:
                        MagicStarter.formTheme.placeholderClassName,
                    labelClassName: MagicStarter.formTheme.labelClassName,
                  ),

                  // Identity fields, dynamic based on mode.
                  ..._buildIdentityFields(),

                  // Password
                  WFormInput(
                    label: trans('attributes.password'),
                    controller: form['password'],
                    placeholder: trans('fields.password_placeholder'),
                    type: _obscurePassword
                        ? InputType.password
                        : InputType.text,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: rules([Required(), Min(8)], field: 'password'),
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

                  // Password Confirmation
                  WFormInput(
                    label: trans('attributes.password_confirmation'),
                    controller: form['password_confirmation'],
                    onSubmitted: (_) => _submit(),
                    placeholder: trans(
                      'fields.password_confirmation_placeholder',
                    ),
                    type: _obscureConfirmation
                        ? InputType.password
                        : InputType.text,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: rules([
                      Required(),
                    ], field: 'password_confirmation'),
                    suffix: MagicStarterPasswordToggle(
                      obscured: _obscureConfirmation,
                      onToggle: () => setState(
                        () => _obscureConfirmation = !_obscureConfirmation,
                      ),
                    ),
                    className: MagicStarter.formTheme.authInputClassName,
                    placeholderClassName:
                        MagicStarter.formTheme.placeholderClassName,
                    labelClassName: MagicStarter.formTheme.labelClassName,
                  ),
                ],
              ),
              const WSpacer(className: 'h-6'),

              if (MagicStarterConfig.hasNewsletterFeatures()) ...[
                WDiv(
                  className: 'mb-6',
                  child: WFormCheckbox(
                    value: _subscribeNewsletter,
                    onChanged: (value) =>
                        setState(() => _subscribeNewsletter = value),
                    className:
                        '${MagicStarter.formTheme.focusRingOf(context)} '
                        'focus:rounded',
                    label: Flexible(
                      child: WText(
                        MagicStarter.manager.newsletterLabel ??
                            trans('magic_starter.newsletter.subscribe_label'),
                        className: 'text-sm text-fg-muted ml-1',
                      ),
                    ),
                  ),
                ),
              ],

              // Legal links (Terms / Privacy)
              _buildLegalLinks(),
              const WSpacer(className: 'h-6'),

              // Submit. The container's `items-*` sets the button's width:
              // Wind stretches only a Wind child, so the button sits in a
              // bare WDiv.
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
                        trans('auth.register_title'),
                        className: 'text-center',
                      ),
                    ),
                  ),
                ],
              ),

              ?formFooterSlot,

              // Social login under the submit.
              ?_buildSocialBlock(aboveFields: false),

              // Login link
              magicStarterTouchTarget(
                WAnchor(
                  // Sign in and sign up swap places, so Back leaves both.
                  onTap: () =>
                      MagicRoute.replace(MagicStarterConfig.loginRoute()),
                  // The gap above is part of the link, for a thumb.
                  child: WDiv(
                    className: 'pt-6',
                    child: WDiv(
                      className: MagicStarter.authTheme.linkRowClassName,
                      // The ring hugs the line rather than the full-width row.
                      child: WDiv(
                        className:
                            '${MagicStarter.authTheme.linkRowContentClassName} '
                            '${MagicStarter.formTheme.focusRingOf(context)}',
                        children: [
                          WText(
                            trans('auth.already_have_account'),
                            className: MagicStarter
                                .authTheme
                                .registrationLinkClassName,
                          ),
                          WText(
                            trans('auth.sign_in'),
                            className: MagicStarter
                                .authTheme
                                .registrationLinkTextClassName,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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

  /// Builds the identity inputs for the active mode, as separate fields so
  /// each takes its own cell of the fields box.
  ///
  /// - Email-only: a single email [WFormInput].
  /// - Phone-only: a single phone [WFormInput].
  /// - Both: the email AND phone fields, neither required; the backend
  ///   enforces the either-or requirement.
  List<Widget> _buildIdentityFields() {
    final emailMode = MagicStarterConfig.emailIdentity();
    final phoneMode = MagicStarterConfig.phoneIdentity();

    if (emailMode && phoneMode) {
      return [
        _buildEmailInput(required: false),
        _buildPhoneInput(required: false),
      ];
    }

    if (phoneMode) {
      return [_buildPhoneInput()];
    }

    // Default: email-only.
    return [_buildEmailInput()];
  }

  /// Email input field.
  Widget _buildEmailInput({bool required = true}) {
    return WFormInput(
      label: trans('attributes.email'),
      controller: form['email'],
      placeholder: trans('fields.email_placeholder'),
      type: InputType.email,
      autofillHints: const [AutofillHints.email],
      validator: rules(
        required ? [Required(), Email()] : [Email()],
        field: 'email',
      ),
      className: MagicStarter.formTheme.authInputClassName,
      placeholderClassName: MagicStarter.formTheme.placeholderClassName,
      labelClassName: MagicStarter.formTheme.labelClassName,
    );
  }

  /// Phone input field.
  Widget _buildPhoneInput({bool required = true}) {
    return WFormInput(
      label: trans('attributes.phone'),
      controller: form['phone'],
      placeholder: trans('fields.phone_placeholder'),
      type: InputType.text,
      autofillHints: const [AutofillHints.telephoneNumber],
      validator: rules(required ? [Required()] : [], field: 'phone'),
      className: MagicStarter.formTheme.authInputClassName,
      placeholderClassName: MagicStarter.formTheme.placeholderClassName,
      labelClassName: MagicStarter.formTheme.labelClassName,
    );
  }

  /// Builds the legal links section (Terms of Service / Privacy Policy).
  ///
  /// Returns [SizedBox.shrink] when no legal URLs are configured.
  Widget _buildLegalLinks() {
    if (!MagicStarterConfig.hasLegalLinks()) {
      return const SizedBox.shrink();
    }

    final termsUrl = MagicStarterConfig.termsUrl();
    final privacyUrl = MagicStarterConfig.privacyUrl();
    final theme = MagicStarter.authTheme;
    final String linkClassName = _legalLinkClassName(theme);

    return WDiv(
      className: theme.legalClassName,
      children: [
        WText(
          trans('auth.agree_to_legal'),
          className: theme.legalTextClassName,
        ),
        if (termsUrl != null)
          magicStarterTouchTarget(
            WAnchor(
              onTap: () => Launch.url(termsUrl),
              child: WDiv(
                className: MagicStarter.formTheme.focusRingOf(context),
                child: WText(
                  trans('auth.terms_of_service'),
                  className: linkClassName,
                ),
              ),
            ),
          ),
        if (termsUrl != null && privacyUrl != null)
          WText(trans('auth.legal_and'), className: theme.legalTextClassName),
        if (privacyUrl != null)
          magicStarterTouchTarget(
            WAnchor(
              onTap: () => Launch.url(privacyUrl),
              child: WDiv(
                className: MagicStarter.formTheme.focusRingOf(context),
                child: WText(
                  trans('auth.privacy_policy'),
                  className: linkClassName,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The legal links' classes. The shipped value paints the bare `text-primary`,
  /// so it takes the brand of a host `bg-primary` instead
  /// ([MagicStarterTokens.role]); a host's own value is drawn as written.
  String _legalLinkClassName(MagicStarterAuthTheme theme) {
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );
    const String stock = 'text-xs font-semibold';
    final bool shipped =
        theme.legalLinkClassName ==
        const MagicStarterAuthTheme().legalLinkClassName;

    return shipped && brand != 'text-primary'
        ? '$stock $brand'
        : theme.legalLinkClassName;
  }
}
