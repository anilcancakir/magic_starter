/// [email] with its local part cut to the first character and `***`, so
/// `alice@example.com` reads `a***@example.com`.
///
/// The domain stays whole, so the reader can tell which mailbox to open, and
/// the stars are always three, so the mask does not give away how long the
/// name is. The split is at the last `@`, the one a quoted local part cannot
/// move. A value without a local part or an `@` comes back as `***`: nothing
/// of it is echoed.
String magicStarterMaskEmail(String email) {
  final int at = email.lastIndexOf('@');
  if (at < 1) return '***';

  return '${email[0]}***${email.substring(at)}';
}
