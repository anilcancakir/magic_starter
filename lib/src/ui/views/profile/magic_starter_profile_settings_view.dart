import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_picker/magic_picker.dart';
import 'package:magic_starter/magic_starter.dart'
    show MagicStarterPasswordToggle;

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../http/controllers/magic_starter_profile_controller.dart';
import '../../components/avatar/avatar.dart';
import '../../components/button/index.dart';
import '../../components/switch/switch.dart';
import '../../components/card/card.dart';
import '../../components/page_scaffold/page_scaffold.dart';
import '../../widgets/magic_starter_confirm_dialog.dart';
import '../../widgets/magic_starter_refusal_text.dart';
import '../../../support/code_surface.dart';
import '../../../support/confirms_identity.dart';
import '../../../support/refusal_message.dart';
import '../../widgets/magic_starter_two_factor_modal.dart';
import '../../../http/controllers/magic_starter_newsletter_controller.dart';
import '../../widgets/magic_starter_timezone_select.dart';
import '../../../support/session_device_title.dart';
import '../settings/security/magic_starter_sessions_view.dart'
    show openAccountDeletion;

/// Profile settings view --- multi-section page for managing user profile.
///
/// Sections are gated by two mechanisms:
///
/// 1. **Feature toggles** via [MagicStarterConfig] (e.g. `hasProfilePhotoFeatures`)
/// 2. **Gate abilities** (e.g. `starter.update-password`) — guests are denied by
///    default; host apps can override by re-defining any `starter.*` ability.
///
/// See [MagicStarterServiceProvider] for the default Gate ability definitions.
class MagicStarterProfileSettingsView
    extends MagicStatefulView<MagicStarterProfileController> {
  const MagicStarterProfileSettingsView({super.key});

  @override
  State<MagicStarterProfileSettingsView> createState() =>
      _MagicStarterProfileSettingsViewState();
}

class _MagicStarterProfileSettingsViewState
    extends
        MagicStatefulViewState<
          MagicStarterProfileController,
          MagicStarterProfileSettingsView
        > {
  static const _iconDesktop = Icons.computer;
  static const _iconMobile = Icons.phone_android;

  // -- Profile & password forms -----------------------------------------------

  late final profileForm = MagicFormData({
    'name': '',
    'email': '',
    'phone': '',
    'timezone': '',
    'language': '',
  }, controller: controller);

  late final passwordForm = MagicFormData({
    'current_password': '',
    'password': '',
    'password_confirmation': '',
  }, controller: controller);

  /// Why the last password change failed, when no field says it.
  String? _passwordError;

  /// Why the last photo upload or removal failed.
  String? _photoError;

  /// Why the last profile save was refused, when no field says it.
  String? _profileError;

  /// Why the last guest upgrade was refused, when no field says it.
  String? _upgradeError;

  /// Why the last verification mail was not sent.
  String? _verificationError;

  /// Why the sessions could not be read; an unread list is not an empty one.
  String? _sessionsError;

  late final upgradeForm = MagicFormData({
    'email': '',
    'password': '',
    'password_confirmation': '',
  }, controller: controller);

  bool _obscureUpgradePassword = true;
  bool _obscureUpgradeConfirmation = true;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirmation = true;

  // -- 2FA UI state: 'disabled' | 'enabled' ----------------------------------

  String _twoFactorState = 'disabled';
  List<String> _recoveryCodes = [];

  // -- Section-level loading notifiers (isolated per section) ----------------

  /// Per-section loading notifiers prevent cross-section spinner leaks.
  ///
  /// The profile page shares a single [MagicStarterProfileController] whose
  /// [MagicStateMixin.isLoading] flag is global. When any controller
  /// method calls [setLoading], the parent [MagicStarterAppLayout]
  /// rebuilds (via [Auth.stateNotifier] bumped by [Auth.restore]),
  /// causing every button bound to [controller.isLoading] to show a
  /// spinner simultaneously. These per-section notifiers decouple each
  /// section's loading indicator from the controller's global state.
  final ValueNotifier<bool> _photoLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _emailVerificationLoading = ValueNotifier<bool>(
    false,
  );
  final ValueNotifier<bool> _twoFactorLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _sessionActionLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _newsletterLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _profileSaveLoading = ValueNotifier<bool>(false);

  // -- Sessions state --------------------------------------------------------

  List<Map<String, dynamic>> _sessions = [];
  bool _sessionsLoading = false;
  // -- Lifecycle -------------------------------------------------------------

  @override
  void onInit() {
    final user = Auth.user();
    if (user != null) {
      profileForm.set('name', user.get<String>('name') ?? '');
      profileForm.set('email', user.get<String>('email') ?? '');
      profileForm.set('phone', user.get<String>('phone') ?? '');
      profileForm.set('timezone', user.get<String>('timezone') ?? '');
      profileForm.set('language', user.get<String>('locale') ?? '');
    }
    controller.resetQuietly();

    if (MagicStarterConfig.hasSessionsFeatures()) {
      _loadSessions();
    }

    if (MagicStarterConfig.hasNewsletterFeatures()) {
      // Quietly: the newsletter page may be mounted beneath on it.
      MagicStarterNewsletterController.instance.getNewsletterStatus(
        quietStart: true,
      );
    }
    if (controller.isTwoFactorEnabled) {
      _twoFactorState = 'enabled';
    }
  }

  @override
  void onClose() {
    profileForm.dispose();
    passwordForm.dispose();
    upgradeForm.dispose();
    _photoLoading.dispose();
    _emailVerificationLoading.dispose();
    _twoFactorLoading.dispose();
    _sessionActionLoading.dispose();
    _profileSaveLoading.dispose();
    _newsletterLoading.dispose();
  }

  // -- Profile actions --------------------------------------------------------

  /// Execute [action] while driving the given [notifier] to `true`/`false`.
  ///
  /// Wraps the action in a try/finally so the notifier resets even on error.
  /// Use this instead of [controller.isLoading] to isolate loading indicators
  /// to a single section of the profile page.
  Future<T> _trackLoading<T>(
    ValueNotifier<bool> notifier,
    Future<T> Function() action,
  ) async {
    notifier.value = true;
    try {
      return await action();
    } finally {
      notifier.value = false;
    }
  }

  /// Triggers a rebuild when [controller.withoutNotifying] suppresses the
  /// [notifyListeners] call inside [handleApiError] / [setErrorsFromResponse].
  ///
  /// Without this, validation errors are set on the controller but the UI
  /// never rebuilds to display them.
  void _rebuildIfValidationErrors([MagicFormData? form]) {
    if (controller.hasErrors) {
      setState(() {});
      // Re-trigger form validators so FormField picks up server errors
      // via controller.getError(field) inside the rules() helper.
      (form ?? profileForm).formKey.currentState?.validate();
    }
  }

  Widget _buildError(String message, {String className = 'text-sm'}) =>
      MagicStarterRefusalText(message, className: className);

  Future<void> _submitProfile() async {
    if (controller.isSubmitting) return;

    setState(() => _profileError = null);
    if (!profileForm.validate()) return;

    final bool saved = await _trackLoading(
      _profileSaveLoading,
      () => controller.withoutNotifying(
        () => controller.doUpdateProfile(
          name: profileForm.get('name'),
          email: profileForm.get('email'),
          phone: profileForm.get('phone'),
          timezone: profileForm.get('timezone'),
          language: profileForm.get('language'),
        ),
      ),
    );
    if (saved || !mounted) return;

    _rebuildIfValidationErrors();
    setState(() {
      _profileError = undrawnRefusal(
        controller,
        controller.rxStatus,
        drawn: <String>{
          'name',
          if (Gate.allows('starter.update-email')) 'email',
          if (MagicStarterConfig.hasExtendedProfileFeatures() &&
              Gate.allows('starter.update-phone'))
            'phone',
        },
        fallback: trans('profile.update_failed'),
      );
    });
  }

  Future<void> _submitPassword() async {
    if (controller.isSubmitting) return;

    setState(() => _passwordError = null);
    if (!passwordForm.validate()) return;

    final success = await passwordForm.process(
      () => controller.withoutNotifying(
        () => controller.doUpdatePassword(
          currentPassword: passwordForm.get('current_password'),
          password: passwordForm.get('password'),
          passwordConfirmation: passwordForm.get('password_confirmation'),
        ),
      ),
    );
    if (!mounted) return;

    _rebuildIfValidationErrors(passwordForm);
    setState(() {
      _passwordError = success
          ? null
          : undrawnRefusal(
              controller,
              controller.rxStatus,
              drawn: const <String>{
                'current_password',
                'password',
                'password_confirmation',
              },
              fallback: trans('profile.password_update_failed'),
            );
    });
    if (success) {
      passwordForm.set('current_password', '');
      passwordForm.set('password', '');
      passwordForm.set('password_confirmation', '');
    }
  }

  // -- 2FA actions -----------------------------------------------------------

  /// Enable 2FA flow with identity confirmation and setup modal.
  Future<void> _enableTwoFactor(BuildContext context) async {
    Map<String, dynamic>? setupData;

    if (!context.mounted) return;

    await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      action: (proof) async {
        setupData = await _trackLoading(
          _twoFactorLoading,
          () => controller.doEnableTwoFactor(proof: proof),
        );

        return setupData != null; // success → dialog closes
      },
    );

    if (setupData == null) return; // user cancelled or all attempts failed

    if (!context.mounted) return;

    final confirmed = await MagicStarterTwoFactorModal.show(
      context,
      setupData: setupData!,
      onConfirm: (code) => controller.doConfirmTwoFactor(code: code),
      // The server also answers on `code` when two-factor is not set up, so
      // its own sentence leads.
      refusal: () => undrawnRefusal(
        controller,
        controller.rxStatus,
        subject: 'code',
        fallback: trans(
          controller.hasError('code')
              ? 'profile.two_factor.invalid_code'
              : 'profile.two_factor_confirm_failed',
        ),
      ),
    );
    if (!confirmed) return;

    if (mounted) setState(() => _twoFactorState = 'enabled');

    // The next confirmation offers what the user resource says, and it still
    // says two-factor is off. Only now: a changed user remounts the app, which
    // would take the recovery codes off the screen.
    await Auth.restore();
  }

  /// Disable 2FA --- requires identity confirmation.
  Future<void> _disableTwoFactor(BuildContext context) async {
    if (!context.mounted) return;

    final success = await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      variant: ConfirmDialogVariant.warning,
      action: (proof) => _trackLoading(
        _twoFactorLoading,
        () => controller.doDisableTwoFactor(proof: proof),
      ),
    );

    if (success) {
      setState(() {
        _twoFactorState = 'disabled';
        _recoveryCodes = [];
      });
    }
  }

  /// Show current recovery codes from server.
  Future<void> _showRecoveryCodes(BuildContext context) async {
    if (!context.mounted) return;
    await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      action: (proof) async {
        final codes = await _trackLoading(
          _twoFactorLoading,
          () => controller.getRecoveryCodes(proof: proof),
        );
        if (codes == null) return false;

        setState(() => _recoveryCodes = codes);
        return true;
      },
    );
  }

  /// Regenerate recovery codes on the server.
  Future<void> _regenerateRecoveryCodes(BuildContext context) async {
    if (!context.mounted) return;
    await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      variant: ConfirmDialogVariant.warning,
      action: (proof) async {
        final codes = await _trackLoading(
          _twoFactorLoading,
          () => controller.doRegenerateRecoveryCodes(proof: proof),
        );
        if (codes == null) return false;

        setState(() => _recoveryCodes = codes);
        return true;
      },
    );
  }

  // -- Sessions actions -------------------------------------------------------

  Future<void> _loadSessions() async {
    setState(() => _sessionsLoading = true);
    // Quietly: this runs from onInit, while the route is still being built,
    // and `getSessions` sets loading before its first await, which would mark
    // every other view of the shared controller dirty mid-build (the settings
    // hub under this page). This view drives its own spinner.
    final result = await controller.withoutNotifying(controller.getSessions);
    if (!mounted) return;
    setState(() {
      _sessions = result ?? [];
      _sessionsLoading = false;
      _sessionsError = result != null
          ? null
          : undrawnRefusal(
              controller,
              controller.rxStatus,
              fallback: trans('profile.sessions_fetch_error'),
            );
    });
  }

  Future<void> _revokeSession(BuildContext context, String tokenId) async {
    if (!context.mounted) return;

    final success = await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      variant: ConfirmDialogVariant.danger,
      action: (proof) => _trackLoading(
        _sessionActionLoading,
        () => controller.doRevokeSession(tokenId: tokenId, proof: proof),
      ),
    );

    if (success) {
      _loadSessions();
    }
  }

  Future<void> _revokeOtherSessions(BuildContext context) async {
    if (!context.mounted) return;

    final success = await confirmAndRun(
      context,
      controller,
      drawnFields: const <String>{},
      variant: ConfirmDialogVariant.danger,
      action: (proof) => _trackLoading(
        _sessionActionLoading,
        () => controller.doRevokeOtherSessions(proof: proof),
      ),
    );

    if (success) {
      _loadSessions();
    }
  }

  // -- Build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final headerSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'header',
      context,
    );
    final footerSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'footer',
      context,
    );
    final beforePhotoSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'beforeSection:photo',
      context,
    );
    final afterInfoSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'afterSection:info',
      context,
    );
    final beforePasswordSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'beforeSection:password',
      context,
    );
    final afterSessionsSlot = MagicStarter.view.buildSlot(
      'profile.settings',
      'afterSection:sessions',
      context,
    );

    return MSPageScaffold(
      title: trans('profile.settings'),
      subtitle: trans('profile.settings_subtitle'),
      children: [
        ?headerSlot,
        if (MagicStarterConfig.hasProfilePhotoFeatures() &&
            Gate.allows('starter.update-profile-photo')) ...[
          ?beforePhotoSlot,
          _buildProfilePhotoSection(),
        ],
        // Email verification banner right after photo when unverified.
        if (MagicStarterConfig.hasEmailVerificationFeatures() &&
            Gate.allows('starter.verify-email') &&
            !controller.isEmailVerified)
          _buildEmailVerificationSection(),
        MagicForm(formData: profileForm, child: _buildProfileSection()),
        ?afterInfoSlot,
        if (Gate.allows('starter.update-password')) ...[
          ?beforePasswordSlot,
          _buildPasswordSection(),
        ],
        // Verified badge shown inline (not at top).
        if (MagicStarterConfig.hasEmailVerificationFeatures() &&
            Gate.allows('starter.verify-email') &&
            controller.isEmailVerified)
          _buildEmailVerificationSection(),
        if (MagicStarterConfig.hasNewsletterFeatures() &&
            Gate.allows('starter.manage-newsletter'))
          _buildNewsletterSection(),
        if (MagicStarterConfig.hasTwoFactorFeatures() &&
            Gate.allows('starter.manage-two-factor'))
          _buildTwoFactorSection(),
        if (Gate.denies('starter.delete-account')) _buildGuestUpgradeSection(),
        if (MagicStarterConfig.hasSessionsFeatures()) ...[
          _buildSessionsSection(),
          ?afterSessionsSlot,
        ],
        _buildDeleteAccountSection(),
        ?footerSlot,
      ],
    );
  }
  // -- Profile Photo Section -------------------------------------------------

  Widget _buildProfilePhotoSection() {
    final user = Auth.user();
    final photoUrl = user?.get<String>('profile_photo_url');

    return MSCard(
      title: trans('profile.profile_photo'),
      child: WDiv(
        className: 'w-full flex flex-col sm:flex-row items-center gap-6',
        children: [
          MSAvatar(
            photoUrl: photoUrl,
            className: 'w-20 h-20 rounded-full bg-surface-container-high',
            fallback: WIcon(
              Icons.person_outline,
              className: 'text-fg-muted text-3xl',
            ),
          ),
          WDiv(
            // `sm:flex-1` bounds the column beside the avatar, so a long
            // refusal under the buttons wraps instead of overflowing.
            className: 'flex flex-col gap-2 min-w-0 sm:flex-1',
            children: [
              MagicBuilder<bool>(
                listenable: _photoLoading,
                builder: (isLoading) => WDiv(
                  className: 'flex flex-col sm:flex-row items-start sm:items-center gap-2 sm:gap-3',
                  children: [
                    MSButton(
                      intent: ButtonIntent.secondary,
                      onPressed: _handlePhotoUpload,
                      isLoading: isLoading,
                      child: WText(trans('common.upload')),
                    ),
                    if (photoUrl != null && photoUrl.isNotEmpty)
                      MSButton(
                        intent: ButtonIntent.secondary,
                        className: buttonDangerOutlineClassName(context),
                        onPressed: _handlePhotoRemove,
                        isLoading: isLoading,
                        child: WText(trans('common.remove')),
                      ),
                  ],
                ),
              ),
              WText(
                trans('profile.photo_requirements'),
                className: 'text-xs text-fg-muted',
              ),
              if (_photoError != null)
                _buildError(_photoError!, className: 'text-xs'),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _handlePhotoUpload() async {
    final file = await Pick.image();
    if (file == null || !mounted) return;

    await _writePhoto(
      () => controller.doUpdateProfilePhoto(file: file),
      fallback: trans('profile.photo_update_failed'),
    );
  }

  Future<void> _handlePhotoRemove() => _writePhoto(
    controller.doDeleteProfilePhoto,
    fallback: trans('profile.photo_delete_failed'),
  );

  /// Sends a photo write and shows why it failed under the buttons.
  Future<void> _writePhoto(
    Future<bool> Function() send, {
    required String fallback,
  }) async {
    if (controller.isSubmitting) return;

    setState(() => _photoError = null);
    final bool done = await _trackLoading(_photoLoading, send);
    if (done || !mounted) return;

    setState(() {
      _photoError = undrawnRefusal(
        controller,
        controller.rxStatus,
        subject: 'photo',
        fallback: fallback,
      );
    });
  }

  // -- Profile Section -------------------------------------------------------

  Widget _buildProfileSection() {
    final formTheme = MagicStarter.formTheme;
    // Resolve locale options for extended profile fields.
    final locales = MagicStarter.manager.localeOptions;

    final finalLocales = locales.isNotEmpty
        ? locales
        : [
            SelectOption<String>(value: 'en', label: 'English'),
            SelectOption<String>(value: 'tr', label: 'Türkçe'),
          ];
    final hasExtended = MagicStarterConfig.hasExtendedProfileFeatures();

    return MSCard(
      title: trans('profile.profile_information'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WFormInput(
            controller: profileForm['name'],
            label: trans('attributes.name'),
            validator: rules([Required(), Min(2)], field: 'name'),
            labelClassName: formTheme.labelClassName,
            className: formTheme.inputClassName,
          ),
          // Gate: guests cannot see/edit their email.
          if (Gate.allows('starter.update-email'))
            WFormInput(
              controller: profileForm['email'],
              label: trans('attributes.email'),
              type: InputType.email,
              validator: rules([Required(), Email()], field: 'email'),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
          // Extended fields: phone, timezone, language — feature-gated.
          if (hasExtended && Gate.allows('starter.update-phone'))
            WFormInput(
              controller: profileForm['phone'],
              label: trans('profile.phone_label'),
              placeholder: '+905301234567',
              validator: rules([], field: 'phone'),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
          if (MagicStarterConfig.hasTimezoneOrExtendedProfileFeatures())
            MagicStarterTimezoneSelect(
              value: profileForm.get('timezone'),
              onChanged: (v) => profileForm.set('timezone', v ?? ''),
              label: trans('profile.timezone_label'),
            ),
          if (hasExtended)
            WFormSelect<String>(
              value: profileForm.get('language'),
              onChange: (v) => profileForm.set('language', v ?? ''),
              label: trans('profile.language_label'),
              placeholder: trans('common.select_option'),
              options: finalLocales,
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
              itemBuilder: MagicStarter.menuTheme.optionBuilder,
              menuClassName:
                  'bg-surface-container-high border border-color-border rounded-xl shadow-xl '
                  '${MagicStarter.menuTheme.panelClassName}',
            ),
          if (_profileError != null) _buildError(_profileError!),
          WDiv(
            className: 'flex justify-end',
            children: [
              MagicBuilder<bool>(
                listenable: _profileSaveLoading,
                builder: (isProcessing) => MSButton(
                  onPressed: _submitProfile,
                  isLoading: isProcessing,
                  child: WText(trans('common.save')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -- Password Section ------------------------------------------------------

  Widget _buildPasswordSection() {
    final formTheme = MagicStarter.formTheme;
    return MagicForm(
      formData: passwordForm,
      child: MSCard(
        title: trans('profile.update_password'),
        child: WDiv(
          className: 'flex flex-col gap-4',
          children: [
            WFormInput(
              controller: passwordForm['current_password'],
              label: trans('attributes.current_password'),
              type: _obscureCurrent ? InputType.password : InputType.text,
              validator: rules([Required()], field: 'current_password'),
              suffix: MagicStarterPasswordToggle(
                obscured: _obscureCurrent,
                onToggle: () =>
                    setState(() => _obscureCurrent = !_obscureCurrent),
              ),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            WFormInput(
              controller: passwordForm['password'],
              label: trans('attributes.new_password'),
              type: _obscureNew ? InputType.password : InputType.text,
              validator: rules([Required(), Min(8)], field: 'password'),
              suffix: MagicStarterPasswordToggle(
                obscured: _obscureNew,
                onToggle: () => setState(() => _obscureNew = !_obscureNew),
              ),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            WFormInput(
              controller: passwordForm['password_confirmation'],
              label: trans('attributes.password_confirmation'),
              type: _obscureConfirmation ? InputType.password : InputType.text,
              validator: rules([Required()], field: 'password_confirmation'),
              suffix: MagicStarterPasswordToggle(
                obscured: _obscureConfirmation,
                onToggle: () => setState(
                  () => _obscureConfirmation = !_obscureConfirmation,
                ),
              ),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            if (_passwordError != null) _buildError(_passwordError!),
            WDiv(
              className: 'flex justify-end',
              children: [
                MagicBuilder<bool>(
                  listenable: passwordForm.processingListenable,
                  builder: (isProcessing) => MSButton(
                    onPressed: _submitPassword,
                    isLoading: isProcessing,
                    child: WText(trans('profile.update_password')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // -- Email Verification Section -------------------------------------------

  /// Builds the email verification status section.
  ///
  /// Gated behind [MagicStarterConfig.hasEmailVerificationFeatures].
  /// Shows a green verified badge when the user's email is confirmed,
  /// or a yellow warning banner with a resend button when unverified.
  Widget _buildEmailVerificationSection() {
    if (controller.isEmailVerified) {
      return MSCard(
        title: trans('magic_starter.email_verification.section_title'),
        child: WDiv(
          className: 'flex items-center gap-3 py-1',
          children: [
            WIcon(
              Icons.verified,
              className: 'text-green-500 dark:text-green-400 text-xl',
            ),
            WText(
              trans('magic_starter.email_verification.verified'),
              className:
                  'text-sm font-medium text-green-700 dark:text-green-300',
            ),
          ],
        ),
      );
    }

    return MSCard(
      title: trans('magic_starter.email_verification.section_title'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WDiv(
            className:
                'flex items-start gap-3 p-3 rounded-lg bg-yellow-50 dark:bg-yellow-900/20'
                ' border border-yellow-200 dark:border-yellow-700',
            children: [
              WIcon(
                Icons.warning_amber_rounded,
                className:
                    'text-yellow-500 dark:text-yellow-400 text-xl mt-0.5',
              ),
              WDiv(
                className: 'flex flex-col gap-1 flex-1',
                children: [
                  WText(
                    trans('magic_starter.email_verification.unverified_title'),
                    className: 'text-sm font-semibold text-yellow-800 dark:text-yellow-200',
                  ),
                  WText(
                    trans(
                      'magic_starter.email_verification.unverified_description',
                    ),
                    className: 'text-sm text-yellow-700 dark:text-yellow-300',
                  ),
                ],
              ),
            ],
          ),
          if (_verificationError != null) _buildError(_verificationError!),
          MagicBuilder<bool>(
            listenable: _emailVerificationLoading,
            builder: (isLoading) => WDiv(
              className: 'flex flex-col items-start',
              children: [
                MSButton(
                  onPressed: _handleSendEmailVerification,
                  isLoading: isLoading,
                  child: WText(
                    trans('magic_starter.email_verification.resend_button'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Sends email verification with isolated loading state.
  Future<void> _handleSendEmailVerification() async {
    if (controller.isSubmitting) return;

    setState(() => _verificationError = null);
    await _trackLoading(
      _emailVerificationLoading,
      () => controller.sendEmailVerification(),
    );
    if (!mounted || controller.isSuccess) return;

    setState(() {
      _verificationError = undrawnRefusal(
        controller,
        controller.rxStatus,
        fallback: trans('magic_starter.email_verification.send_error'),
      );
    });
  }

  // -- Two-Factor Section ----------------------------------------------------

  /// Builds the two-factor authentication management section.
  ///
  /// Gated behind [MagicStarterConfig.hasTwoFactorFeatures].
  /// Renders one of two states: disabled, enabled.
  Widget _buildTwoFactorSection() {
    return MSCard(
      title: trans('profile.two_factor_authentication'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          if (_twoFactorState == 'disabled') _buildTwoFactorDisabled(),
          if (_twoFactorState == 'enabled') _buildTwoFactorEnabled(),
        ],
      ),
    );
  }

  /// Disabled state: description + Enable button.
  Widget _buildTwoFactorDisabled() {
    return WDiv(
      className: 'flex flex-col gap-4',
      children: [
        WText(
          trans('profile.two_factor_disabled_description'),
          className: 'text-sm text-fg-muted',
        ),
        MagicBuilder<bool>(
          listenable: _twoFactorLoading,
          builder: (isLoading) => WDiv(
            className: 'flex flex-col items-start',
            children: [
              Builder(
                builder: (context) => MSButton(
                  onPressed: () => _enableTwoFactor(context),
                  isLoading: isLoading,
                  child: WText(trans('profile.two_factor_enable')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Enabled state: green status badge, recovery codes, management buttons.
  Widget _buildTwoFactorEnabled() {
    return WDiv(
      className: 'flex flex-col gap-4',
      children: [
        WDiv(
          className: 'flex flex-row items-center gap-2',
          children: [
            WDiv(
              className: 'w-3 h-3 rounded-full bg-green-500 dark:bg-green-400',
            ),
            WText(
              trans('profile.two_factor_enabled'),
              className:
                  'text-sm font-medium text-green-700 dark:text-green-400',
            ),
          ],
        ),
        WText(
          trans('profile.two_factor_enabled_description'),
          className: 'text-sm text-fg-muted',
        ),
        if (_recoveryCodes.isNotEmpty)
          codeSurface(
            WDiv(
              className: 'flex flex-col gap-4',
              children: [
                WText(
                  trans('profile.two_factor_recovery_codes_description'),
                  className: 'text-sm font-medium text-fg',
                ),
                WDiv(
                  className: 'wrap gap-2',
                  children: [
                    ..._recoveryCodes.map(
                      (code) => WDiv(
                        className: 'font-mono text-sm bg-surface-container-high text-fg px-2 py-1 rounded',
                        child: WText(code),
                      ),
                    ),
                    WDiv(
                      className: 'w-full mt-2 flex flex-row gap-2 wrap',
                      children: [
                        MSButton(
                          intent: ButtonIntent.secondary,
                          onPressed: () async {
                            final codes = _recoveryCodes.join('\n');
                            await Clipboard.setData(ClipboardData(text: codes));
                          },
                          child: WText(
                            trans('profile.copy_recovery_codes'),
                            className: 'text-center',
                          ),
                        ),
                        MagicBuilder<bool>(
                          listenable: _twoFactorLoading,
                          builder: (isLoading) => Builder(
                            builder: (context) => MSButton(
                              intent: ButtonIntent.secondary,
                              onPressed: () =>
                                  _regenerateRecoveryCodes(context),
                              isLoading: isLoading,
                              child: WText(
                                trans('profile.two_factor_regenerate_codes'),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        MagicBuilder<bool>(
          listenable: _twoFactorLoading,
          builder: (isLoading) => WDiv(
            className: 'wrap gap-3',
            children: [
              Builder(
                builder: (context) => MSButton(
                  intent: ButtonIntent.secondary,
                  onPressed: () => _showRecoveryCodes(context),
                  isLoading: isLoading,
                  child: WText(trans('profile.two_factor_show_recovery_codes')),
                ),
              ),
              Builder(
                builder: (context) => MSButton(
                  intent: ButtonIntent.secondary,
                  className: buttonDangerOutlineClassName(context),
                  onPressed: () => _disableTwoFactor(context),
                  isLoading: isLoading,
                  child: WText(trans('profile.two_factor_disable')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -- Newsletter Section ------------------------------------------------------

  /// Builds the newsletter subscription toggle section.
  ///
  /// Gated behind [MagicStarterConfig.hasNewsletterFeatures] and
  /// the `starter.manage-newsletter` Gate ability.
  Widget _buildNewsletterSection() {
    return MSCard(
      title: trans('magic_starter.newsletter.section_title'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WText(
            trans('magic_starter.newsletter.section_description'),
            className: 'text-sm text-fg-muted',
          ),
          Builder(
            builder: (context) {
              final newsletterController =
                  MagicStarterNewsletterController.instance;
              return newsletterController.renderState(
                (data) {
                  final isSubscribed = data?['subscribed'] as bool? ?? false;
                  return ValueListenableBuilder<bool>(
                    valueListenable: _newsletterLoading,
                    builder: (context, isLoading, _) {
                      return WDiv(
                        className: 'flex flex-col gap-3',
                        children: [
                          WDiv(
                            className:
                                'flex flex-row items-center justify-between',
                            children: [
                              WDiv(
                                className: 'flex flex-col gap-1 flex-1',
                                children: [
                                  WText(
                                    trans(
                                      'magic_starter.newsletter.toggle_label',
                                    ),
                                    className: 'text-sm font-medium text-fg',
                                  ),
                                  WText(
                                    isSubscribed
                                        ? trans(
                                            'magic_starter.newsletter.subscribed_status',
                                          )
                                        : trans(
                                            'magic_starter.newsletter.unsubscribed_status',
                                          ),
                                    className: 'text-xs text-fg-muted',
                                  ),
                                ],
                              ),
                              MSSwitch(
                                value: isSubscribed,
                                disabled: isLoading,
                                onChanged: (newValue) async {
                                  await _trackLoading(
                                    _newsletterLoading,
                                    () => newsletterController
                                        .updateNewsletterSubscription(
                                          subscribe: newValue,
                                        ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  );
                },
                onEmpty: WDiv(
                  className: 'flex items-center justify-start py-2',
                  children: [
                    WIcon(
                      Icons.refresh,
                      className: 'text-fg-muted animate-spin text-2xl',
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // -- Sessions Section ------------------------------------------------------

  /// Builds the browser sessions management section.
  ///
  /// Gated behind [MagicStarterConfig.hasSessionsFeatures].
  /// Shows a loading indicator, empty state, or a list of active sessions.
  Widget _buildSessionsSection() {
    return MSCard(
      title: trans('profile.browser_sessions'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WText(
            trans('profile.browser_sessions_description'),
            className: 'text-sm text-fg-muted',
          ),
          if (_sessionsLoading)
            WDiv(
              className: 'flex flex-row justify-center py-4',
              children: [
                WIcon(
                  Icons.refresh,
                  className: 'text-fg-muted animate-spin text-2xl',
                ),
              ],
            )
          else if (_sessionsError case final String error)
            _buildError(error, className: 'text-sm text-center py-4')
          else if (_sessions.isEmpty)
            WText(
              trans('profile.no_active_sessions'),
              className: 'text-sm text-fg-muted text-center py-4',
            )
          else
            WDiv(
              className: 'flex flex-col gap-3',
              children: _sessions.map(_buildSessionItem).toList(),
            ),
          // Gate: guests cannot logout/revoke sessions.
          if (Gate.allows('starter.logout-sessions'))
            MagicBuilder<bool>(
              listenable: _sessionActionLoading,
              builder: (isLoading) => WDiv(
                className: 'mt-2',
                children: [
                  Builder(
                    builder: (context) => MSButton(
                      intent: ButtonIntent.secondary,
                      className: buttonDangerOutlineClassName(context),
                      fullWidth: true,
                      onPressed: () => _revokeOtherSessions(context),
                      isLoading: isLoading,
                      child: WText(trans('profile.logout_other_sessions')),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Renders a single session row with device icon, info, and action.
  Widget _buildSessionItem(Map<String, dynamic> session) {
    final agent = session['agent'] as Map<String, dynamic>? ?? {};
    final locationMap = session['location'] as Map<String, dynamic>? ?? {};
    final isDesktop = agent['is_desktop'] as bool? ?? true;
    final platform = agent['platform'] as String? ?? '';
    final browser = agent['browser'] as String? ?? '';
    // The native application's name, sent since magic-starter-laravel 0.0.9 for
    // an agent shaped `<App> (Flutter; iOS)`. Absent for a browser, and absent
    // entirely from an older backend, which is why it is read defensively.
    final app = agent['app'] as String? ?? '';
    final ip = session['ip_address'] as String? ?? '';
    final city = locationMap['city'] as String? ?? '';
    final country = locationMap['country'] as String? ?? '';
    final isCurrent = session['is_current_device'] as bool? ?? false;
    final tokenId = session['id']?.toString() ?? '';
    final locationText = [city, country].where((s) => s.isNotEmpty).join(', ');
    final title = sessionDeviceTitle(
      platform: platform,
      browser: browser,
      app: app,
    );

    return WDiv(
      className: 'flex flex-row items-start gap-3 p-3 rounded-lg bg-surface-container border border-color-border',
      children: [
        WIcon(
          isDesktop ? _iconDesktop : _iconMobile,
          className: 'text-fg-muted mt-1 text-xl',
        ),
        WDiv(
          className: 'flex flex-col flex-1 gap-1',
          children: [
            WDiv(
              className: 'flex flex-row items-center gap-2 flex-wrap',
              children: [
                WText(
                  title.isNotEmpty ? title : trans('profile.unknown_device'),
                  className: 'text-sm font-medium text-fg',
                ),
                if (isCurrent)
                  WDiv(
                    className: 'bg-green-100 dark:bg-green-900/30 text-green-700 dark:text-green-400 text-xs font-medium px-2 py-0.5 rounded-full',
                    children: [WText(trans('profile.current_device'))],
                  ),
              ],
            ),
            if (ip.isNotEmpty) WText(ip, className: 'text-xs text-fg-muted'),
            if (locationText.isNotEmpty)
              WText(locationText, className: 'text-xs text-fg-muted'),
          ],
        ),
        if (!isCurrent)
          MagicBuilder<bool>(
            listenable: _sessionActionLoading,
            builder: (isLoading) => MSButton(
              intent: ButtonIntent.secondary,
              size: ButtonSize.sm,
              className: buttonDangerOutlineClassName(context),
              onPressed: () => _revokeSession(context, tokenId),
              isLoading: isLoading,
              child: WText(trans('profile.revoke')),
            ),
          ),
      ],
    );
  }

  /// Builds the delete account section.
  ///
  /// When the user is a guest (denied `starter.delete-account`), renders an
  /// upgrade prompt instead of the destructive delete form.
  Widget _buildDeleteAccountSection() {
    // Gate: guests see an upgrade prompt instead of the delete form.
    if (Gate.denies('starter.delete-account')) {
      return MSCard(
        title: trans('magic_starter.profile.delete_account.title'),
        child: WDiv(
          className: 'flex flex-col gap-4',
          children: [
            WDiv(
              className:
                  'flex items-start gap-3 p-3 rounded-lg bg-blue-50 dark:bg-blue-900/20'
                  ' border border-blue-200 dark:border-blue-700',
              children: [
                WIcon(
                  Icons.info_outline,
                  className: 'text-blue-500 dark:text-blue-400 text-xl mt-0.5',
                ),
                WDiv(
                  className: 'flex flex-col gap-1 flex-1',
                  children: [
                    WText(
                      trans(
                        'magic_starter.profile.delete_account.guest_upgrade_title',
                      ),
                      className: 'text-sm font-semibold text-blue-800 dark:text-blue-200',
                    ),
                    WText(
                      trans(
                        'magic_starter.profile.delete_account.guest_upgrade_description',
                      ),
                      className: 'text-sm text-blue-700 dark:text-blue-300',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    }

    return MSCard(
      title: trans('magic_starter.profile.delete_account.title'),
      child: WDiv(
        className: 'flex flex-col gap-4',
        children: [
          WText(
            trans(
              MagicStarterConfig.allowsImmediateDeletion()
                  ? 'magic_starter.profile.delete_account.description'
                  : 'magic_starter.profile.delete_account.scheduled_description',
            ),
            className: 'text-sm text-fg-muted',
          ),
          WDiv(
            className: 'flex justify-end',
            children: [
              MSButton(
                intent: ButtonIntent.destructive,
                onPressed: _deleteAccount,
                child: WText(
                  trans('magic_starter.profile.delete_account.button'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Opens the app's own deletion page, or the shipped dialogs without one.
  ///
  /// The proof the dialogs ask for depends on the account (a password, a
  /// two-factor code, a provider re-authentication, or nothing for a guest), so
  /// this view does not ask for a password up front.
  Future<void> _deleteAccount() => openAccountDeletion(context, controller);

  // -- Email Verification Section -----------------------------------------------

  // -- Guest Upgrade Section --------------------------------------------------

  /// Builds the guest account upgrade section.
  ///
  /// Visible only when the user is denied `starter.delete-account` (i.e. is a
  /// guest). Allows the guest to set an email and password to convert their
  /// account into a full membership.
  Widget _buildGuestUpgradeSection() {
    // Only show for guests — inverse of the delete-account Gate.
    if (Gate.allows('starter.delete-account')) {
      return const SizedBox.shrink();
    }

    final formTheme = MagicStarter.formTheme;

    return MagicForm(
      formData: upgradeForm,
      child: MSCard(
        title: trans('magic_starter.guest_upgrade.title'),
        child: WDiv(
          className: 'flex flex-col gap-4',
          children: [
            WText(
              trans('magic_starter.guest_upgrade.description'),
              className: 'text-sm text-fg-muted',
            ),
            WFormInput(
              controller: upgradeForm['email'],
              label: trans('attributes.email'),
              type: InputType.email,
              validator: rules([Required(), Email()], field: 'email'),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            WFormInput(
              controller: upgradeForm['password'],
              label: trans('attributes.password'),
              type: _obscureUpgradePassword
                  ? InputType.password
                  : InputType.text,
              validator: rules([Required(), Min(8)], field: 'password'),
              suffix: MagicStarterPasswordToggle(
                obscured: _obscureUpgradePassword,
                onToggle: () => setState(
                  () => _obscureUpgradePassword = !_obscureUpgradePassword,
                ),
              ),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            WFormInput(
              controller: upgradeForm['password_confirmation'],
              label: trans('attributes.password_confirmation'),
              type: _obscureUpgradeConfirmation
                  ? InputType.password
                  : InputType.text,
              validator: rules([Required()], field: 'password_confirmation'),
              suffix: MagicStarterPasswordToggle(
                obscured: _obscureUpgradeConfirmation,
                onToggle: () => setState(
                  () => _obscureUpgradeConfirmation =
                      !_obscureUpgradeConfirmation,
                ),
              ),
              labelClassName: formTheme.labelClassName,
              className: formTheme.inputClassName,
            ),
            if (_upgradeError != null) _buildError(_upgradeError!),
            WDiv(
              className: 'flex justify-end',
              children: [
                MagicBuilder<bool>(
                  listenable: upgradeForm.processingListenable,
                  builder: (isProcessing) => MSButton(
                    onPressed: _submitGuestUpgrade,
                    isLoading: isProcessing,
                    child: WText(trans('magic_starter.guest_upgrade.button')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Submits the guest upgrade form — converts the guest to a full account.
  Future<void> _submitGuestUpgrade() async {
    if (controller.isSubmitting) return;

    setState(() => _upgradeError = null);
    if (!upgradeForm.validate()) return;

    final success = await upgradeForm.process(
      () => controller.withoutNotifying(
        () => controller.doUpdateProfile(
          name: profileForm.get('name'),
          email: upgradeForm.get('email'),
          phone: profileForm.get('phone'),
          timezone: profileForm.get('timezone'),
          language: profileForm.get('language'),
          password: upgradeForm.get('password'),
          passwordConfirmation: upgradeForm.get('password_confirmation'),
        ),
      ),
    );
    if (success) {
      Magic.reload();
      return;
    }
    if (!mounted) return;

    _rebuildIfValidationErrors(upgradeForm);
    setState(() {
      _upgradeError = undrawnRefusal(
        controller,
        controller.rxStatus,
        drawn: const <String>{'email', 'password', 'password_confirmation'},
        fallback: trans('profile.update_failed'),
      );
    });
  }
}
