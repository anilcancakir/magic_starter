import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../facades/magic_starter.dart';
import '../ui/components/dialog/dialog.dart';

/// The longest refusal a toast carries. A reason staff wrote may run to 500
/// characters, which leaves a phone's screen at a large text size and is gone
/// before it is read.
const int _toastCharacters = 120;

/// The most line breaks a toast carries, for the same reason.
const int _toastLineBreaks = 2;

/// Tells the person why a call was refused, where no page draws [message].
///
/// A short one is a toast, or an error snackbar under [title]
/// when one is given, for 60 ms per character and never shorter than the
/// host's `view.toast.duration` or `view.snackbar.duration`. A longer one is a
/// dialog the person closes; the future completes then. With [isPageOpen]
/// `false`, the page that asked is gone, so a longer one is dropped: its dialog
/// would stand over a page it says nothing about.
Future<void> announceRefusal(
  String message, {
  String? title,
  bool isPageOpen = true,
}) async {
  final BuildContext? context =
      MagicRouter.instance.navigatorKey.currentContext;
  final bool long =
      message.length > _toastCharacters ||
      '\n'.allMatches(message).length > _toastLineBreaks;
  if (long && !isPageOpen) return;
  if (long && context != null) return _showInDialog(context, message, title);

  final int reading = message.length * 60;
  if (title == null) {
    Magic.toast(
      message,
      duration: _atLeast('view.toast.duration', 2000, reading),
    );
    return;
  }

  Magic.snackbar(
    title,
    message,
    type: 'error',
    duration: _atLeast('view.snackbar.duration', 4000, reading),
  );
}

/// The host's [key], [standard] when it sets none, or [reading] when longer.
Duration _atLeast(String key, int standard, int reading) => Duration(
  milliseconds: max(Config.get<int>(key, standard) ?? standard, reading),
);

Future<void> _showInDialog(
  BuildContext context,
  String message,
  String? title,
) => MSDialog.show<void>(
  context,
  title: title,
  description: message,
  body: const SizedBox.shrink(),
  footerBuilder: (dialogContext) => WDiv(
    className: 'flex flex-row justify-end gap-2 wrap',
    child: WButton(
      onTap: () => Navigator.of(dialogContext).pop(),
      className: MagicStarter.manager.modalTheme.primaryButtonClassName,
      child: WText(trans('common.done')),
    ),
  ),
);
