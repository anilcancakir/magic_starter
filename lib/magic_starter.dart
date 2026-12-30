// Magic Starter plugin exports

export 'src/ui/theme/magic_starter_tokens.dart';
export 'src/ui/theme/magic_starter_breakpoints.dart';
export 'src/cli/starter_dowel_provider.dart';
export 'src/facades/magic_starter.dart';
export 'src/magic_starter_manager.dart';
export 'src/contracts/magic_starter_social_auth.dart';
export 'src/testing/magic_starter_test_utils.dart';
export 'src/providers/magic_starter_service_provider.dart';
export 'src/ui/magic_starter_view_registry.dart';
export 'src/ui/magic_starter_page_chrome.dart';
export 'src/configuration/magic_starter_config.dart';
export 'src/configuration/magic_starter_theme.dart';
export 'src/models/magic_starter_team.dart';
export 'src/models/magic_starter_nav_item.dart';
export 'src/http/controllers/magic_starter_auth_controller.dart';
export 'src/http/controllers/magic_starter_pending_sign_up_controller.dart';
export 'src/http/controllers/magic_starter_social_link_controller.dart';
export 'src/http/controllers/concerns/navigates_routes.dart';
export 'src/models/magic_starter_auth_user.dart';
export 'src/models/magic_starter_plan.dart';
export 'src/models/magic_starter_campaign.dart';
export 'src/models/magic_starter_support_conversation.dart';
export 'src/models/magic_starter_release.dart';
export 'src/models/magic_starter_required_update.dart';
export 'src/models/magic_starter_suspension.dart';
export 'src/models/magic_starter_update_offer.dart';
export 'src/models/magic_starter_announcement.dart';
export 'src/models/magic_starter_switched_off.dart';
export 'src/http/controllers/magic_starter_profile_controller.dart';
export 'src/http/controllers/magic_starter_team_controller.dart';
export 'src/http/controllers/magic_starter_otp_controller.dart';
export 'src/http/controllers/magic_starter_guest_auth_controller.dart';
export 'src/http/controllers/magic_starter_handoff_controller.dart';
export 'src/http/controllers/magic_starter_device_code_controller.dart';
export 'src/http/controllers/magic_starter_device_approve_controller.dart';
export 'src/http/controllers/magic_starter_billing_controller.dart';

/// `BillingCycle` is re-exported because `MagicStarterBillingController.cycle`
/// is public and answers one, and nothing else in this barrel re-exports
/// `magic_payments`. Without this line an adopter can read that getter and
/// cannot NAME its type: they would have to add `magic_payments` to their own
/// pubspec for a type this package's own API hands them, and that package is not
/// on pub.dev yet. Deliberately the one member rather than the whole barrel: the
/// entitlement contract belongs to `magic_payments` and an adopter using it
/// depends on it directly.
export 'package:magic_payments/magic_payments.dart' show BillingCycle;

export 'src/http/controllers/magic_starter_newsletter_controller.dart';
export 'src/http/controllers/magic_starter_analytics_preference_controller.dart';
export 'src/http/controllers/magic_starter_feedback_controller.dart';
export 'src/http/controllers/magic_starter_support_controller.dart';
export 'src/http/controllers/magic_starter_releases_controller.dart';
export 'src/routes/auth_routes.dart';
export 'src/routes/layout_ids.dart';
export 'src/routes/profile_routes.dart';
export 'src/routes/team_routes.dart';
export 'src/routes/notification_routes.dart';
export 'src/routes/support_routes.dart';
export 'src/ui/views/auth/magic_starter_login_view.dart';
export 'src/ui/views/auth/magic_starter_register_view.dart';
export 'src/ui/views/auth/magic_starter_forgot_password_view.dart';
export 'src/ui/views/auth/magic_starter_reset_password_view.dart';
export 'src/ui/views/auth/magic_starter_verify_email_view.dart';
export 'src/ui/views/auth/magic_starter_pending_sign_up_view.dart';
export 'src/ui/views/auth/magic_starter_verify_sign_up_view.dart';
export 'src/ui/views/auth/magic_starter_social_link_view.dart';
export 'src/ui/views/auth/magic_starter_confirm_social_link_view.dart';
export 'src/ui/views/auth/magic_starter_verify_email_notice_view.dart';
export 'src/ui/views/auth/magic_starter_two_factor_challenge_view.dart';
export 'src/ui/views/auth/magic_starter_otp_verify_view.dart';
export 'src/ui/views/auth/magic_starter_handoff_view.dart';
export 'src/ui/views/auth/magic_starter_device_code_view.dart';
export 'src/ui/views/auth/magic_starter_device_approve_view.dart';
export 'src/ui/views/profile/magic_starter_profile_settings_view.dart';

/// The account-deletion flow is shared by the sessions and profile screens and
/// lives beside the first; a published profile view reaches it through here.
export 'src/ui/views/settings/security/magic_starter_sessions_view.dart'
    show confirmAndDeleteAccount, openAccountDeletion;
export 'src/ui/views/support/chat/magic_starter_support_chat_launcher.dart';
export 'src/ui/views/support/chat/magic_starter_support_chat_panel.dart';
export 'src/ui/views/support/magic_starter_feedback_view.dart';
export 'src/ui/views/support/magic_starter_support_article_body.dart';
export 'src/ui/views/support/magic_starter_support_article_view.dart';
export 'src/ui/views/support/magic_starter_support_create_form.dart';
export 'src/ui/views/support/magic_starter_support_create_view.dart';
export 'src/ui/views/support/magic_starter_support_help_view.dart';
export 'src/ui/views/support/magic_starter_support_index_view.dart';
export 'src/ui/views/support/magic_starter_support_thread_body.dart';
export 'src/ui/views/support/magic_starter_support_thread_view.dart';
export 'src/ui/views/settings/magic_starter_changelog_view.dart';
export 'src/ui/views/updates/magic_starter_required_update_view.dart';
export 'src/ui/views/suspension/magic_starter_suspended_view.dart';
export 'src/ui/views/remote_config/magic_starter_announcements_view.dart';
export 'src/ui/views/remote_config/magic_starter_switched_off_view.dart';
export 'src/ui/widgets/magic_starter_announcement_strip.dart';
export 'src/ui/views/teams/magic_starter_billing_view.dart';
export 'src/ui/views/teams/magic_starter_team_create_view.dart';
export 'src/ui/views/teams/magic_starter_team_settings_view.dart';
export 'src/ui/layouts/magic_starter_app_layout.dart';
export 'src/ui/layouts/magic_starter_guest_layout.dart';
export 'src/ui/widgets/magic_starter_auth_form_card.dart';
export 'src/ui/widgets/magic_starter_social_buttons.dart';
export 'src/ui/components/avatar/index.dart';
export 'src/ui/components/team_selector/index.dart';
export 'src/ui/components/card/index.dart';
export 'src/ui/components/user_profile_dropdown/index.dart';
export 'src/ui/components/social_divider/index.dart';
export 'src/ui/widgets/magic_starter_password_confirm_dialog.dart';
export 'src/ui/widgets/magic_starter_password_toggle.dart';
export 'src/ui/widgets/magic_starter_refusal_text.dart';
export 'src/ui/widgets/magic_starter_step_up_dialog.dart';
export 'src/ui/widgets/magic_starter_confirm_dialog.dart';
export 'src/ui/widgets/magic_starter_two_factor_modal.dart';
export 'src/ui/widgets/magic_starter_timezone_select.dart';
export 'src/ui/components/page_header/index.dart';
export 'src/ui/components/page_header/tap_area.dart'
    show MSTapScope, magicStarterTouchTarget;
export 'src/ui/widgets/magic_starter_dialog_shell.dart';
export 'src/ui/widgets/magic_starter_hide_bottom_nav.dart';
export 'src/ui/widgets/magic_starter_hide_chrome.dart';
export 'src/ui/widgets/magic_starter_nav_badge.dart';
export 'src/ui/widgets/magic_starter_feedback_card.dart';
export 'src/ui/widgets/magic_starter_app_version.dart';
export 'src/ui/widgets/magic_starter_settings_account_group.dart';
export 'src/ui/widgets/magic_starter_settings_security_group.dart';
export 'src/ui/widgets/magic_starter_settings_preferences_group.dart';
export 'src/ui/widgets/magic_starter_app_update_banner.dart';
export 'src/ui/widgets/magic_starter_campaign_banner.dart';
export 'src/ui/views/teams/magic_starter_team_invitation_accept_view.dart';

// Design-system components (Wave 4 atomic-component library).
// Migrated components (card, page_header, social_divider,
// user_profile_dropdown, team_selector) are already reachable through their
// existing alias exports above and are intentionally excluded here. The
// confirm dialog's alias only re-exports its variant enum, so its index is
// listed here for `MSConfirmDialog` itself.
export 'src/ui/components/confirm_dialog/index.dart';
export 'src/ui/components/button/index.dart';
export 'src/ui/components/input/index.dart';
export 'src/ui/components/textarea/index.dart';
export 'src/ui/components/checkbox/index.dart';
export 'src/ui/components/switch/index.dart';
export 'src/ui/components/radio/index.dart';
export 'src/ui/components/badge/index.dart';
export 'src/ui/components/typography/index.dart';
export 'src/ui/components/skeleton/index.dart';
export 'src/ui/components/spinner/index.dart';
export 'src/ui/components/select/index.dart';
export 'src/ui/components/combobox/index.dart';
export 'src/ui/components/segmented_control/index.dart';
export 'src/ui/components/tabs/index.dart';
export 'src/ui/components/accordion/index.dart';
export 'src/ui/components/dialog/index.dart';
export 'src/ui/components/bottom_sheet/index.dart';
export 'src/ui/components/toast/index.dart';
export 'src/ui/components/tooltip/index.dart';
export 'src/ui/components/dropdown_menu/index.dart';
export 'src/ui/components/form_field/index.dart';
export 'src/ui/components/navbar/index.dart';
export 'src/ui/components/data_table/index.dart';
export 'src/ui/components/empty_state/index.dart';
export 'src/ui/components/error_state/index.dart';
export 'src/ui/components/settings_section/index.dart';
export 'src/ui/components/settings_row/index.dart';
export 'src/ui/components/settings_nav_row/index.dart';
export 'src/ui/components/page_container/index.dart';
export 'src/ui/components/page_scaffold/index.dart';
export 'src/ui/components/master_detail/index.dart';
export 'src/ui/components/upgrade_dialog/index.dart';
export 'src/ui/components/upgrade_nudge/index.dart';
export 'src/ui/components/update_banner/index.dart';
export 'src/ui/components/usage_meter/index.dart';
export 'src/ui/components/form_actions/index.dart';
export 'src/ui/components/header_action/index.dart';
export 'src/ui/components/key_value_editor/index.dart';
export 'src/ui/components/string_value_list/index.dart';
export 'src/ui/components/switch_row/index.dart';
// Published views read these two.
export 'src/support/announce_refusal.dart' show announceRefusal;
export 'src/support/refusal_message.dart' show undrawnRefusal;
export 'src/support/confirms_identity.dart';
export 'src/support/control_name.dart';
export 'src/support/masked_email.dart';
export 'src/support/wait_clock.dart';
export 'src/support/session_device_title.dart';
export 'src/support/plan_upgrade.dart';
export 'src/support/upgrade_prompt.dart';
export 'src/support/magic_starter_onboarding.dart';
export 'src/support/store_review.dart';
export 'src/support/remote_config.dart';
export 'src/support/app_build.dart';

/// `MagicStarterAppBuild.info()`, `label()`, `isStoreInstall()` and
/// `storeUrl()` take or answer a `PackageInfo`, so an adopter can name it
/// without adding package_info_plus to their own pubspec.
export 'package:package_info_plus/package_info_plus.dart' show PackageInfo;

export 'src/support/support_client_context.dart';
export 'src/support/support_page_context.dart';
export 'src/support/support_page_ref.dart';
export 'src/support/support_chat_state.dart';
export 'src/support/support_sync.dart';
export 'src/http/magic_starter_guest_claim.dart';
export 'src/middleware/ensure_authenticated.dart';
export 'src/middleware/ensure_email_verified.dart';
export 'src/middleware/redirect_if_email_verified.dart';
export 'src/middleware/redirect_if_authenticated.dart';
