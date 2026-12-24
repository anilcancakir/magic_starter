import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../support/app_build.dart';

/// A one-line caption naming the build the app is running, such as
/// `Version 1.2.0 (34)`.
///
/// Reads the package info through [MagicStarterAppBuild.info] and formats it
/// with [MagicStarterAppBuild.label], so the caption matches what the support
/// conversation reports. The starter shows it on the settings hub and the
/// changelog page; a host app that wants it elsewhere places the widget itself.
///
/// The read starts once, when the caption mounts; a rebuild reuses it.
///
/// ## Failure mode
///
/// Renders nothing while the read is pending and when the platform cannot
/// answer, so a caption never shows a placeholder or an error.
class MagicStarterAppVersion extends StatefulWidget {
  /// The Wind className of the caption, replacing the default (a small, muted,
  /// centred line).
  final String? className;

  /// Whether the caption also names [MagicStarterAppBuild.platformLabel],
  /// through `magic_starter.releases.version_caption_platform`. Without a label,
  /// or without that key in the app's language files, the caption stays as it
  /// is when this is off.
  final bool withPlatform;

  /// Creates a [MagicStarterAppVersion].
  const MagicStarterAppVersion({
    super.key,
    this.className,
    this.withPlatform = false,
  });

  @override
  State<MagicStarterAppVersion> createState() => _MagicStarterAppVersionState();
}

class _MagicStarterAppVersionState extends State<MagicStarterAppVersion> {
  /// The default caption style; `text-fg-muted` carries its dark pair.
  static const String _defaultClassName = 'text-xs text-fg-muted text-center';

  /// The caption that also names the platform, drawn only when the app's
  /// language files have it.
  static const String _platformCaptionKey =
      'magic_starter.releases.version_caption_platform';

  late final Future<PackageInfo?> _info;

  @override
  void initState() {
    super.initState();

    _info = MagicStarterAppBuild.info();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo?>(
      future: _info,
      builder: (context, snapshot) {
        final PackageInfo? info = snapshot.data;
        if (info == null) {
          return const SizedBox.shrink();
        }

        return WText(
          _caption(info),
          className: widget.className ?? _defaultClassName,
        );
      },
    );
  }

  String _caption(PackageInfo info) {
    final String version = MagicStarterAppBuild.label(info);
    final String? platform = widget.withPlatform
        ? MagicStarterAppBuild.platformLabel()
        : null;

    // An app with its own language files may not carry the newer key yet.
    if (platform == null || !Lang.has(_platformCaptionKey)) {
      return trans('magic_starter.releases.version_caption', {
        'version': version,
      });
    }

    return trans(_platformCaptionKey, {
      'version': version,
      'platform': platform,
    });
  }
}
