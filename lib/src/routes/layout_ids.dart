/// The `layoutId` values this package's route groups register under.
///
/// Magic merges route groups into ONE go_router `ShellRoute` only when they
/// carry the same `layoutId`; a group with another id, or none, becomes a
/// second shell and every crossing between the two re-animates the whole
/// layout. A host's own authenticated group must therefore use [app] so that
/// its pages share the shell with the starter's profile, team and notification
/// pages.
abstract final class MagicStarterLayoutIds {
  /// The authenticated shell: `layout.app` around every signed-in page.
  static const String app = 'app';

  /// The card shell: `layout.guest` around the sign-in screens, the pages a
  /// signed-out link opens (email verification, handoff, device approval) and
  /// the team invitation.
  ///
  /// One id also fixes where those pages sit in go_router's first-match order:
  /// the merged shell takes the place of the first group registered under it,
  /// the sign-in screens, which come before the app shell. A page registered
  /// later in its own shell would come after it, where a host's signed-in
  /// catch-all (`/:path(.*)` behind `auth`) claims it first and sends a
  /// signed-out visitor to sign in.
  static const String guest = 'guest';
}
