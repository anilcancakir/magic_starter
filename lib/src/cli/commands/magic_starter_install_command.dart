import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dowel/dowel.dart';
import 'package:path/path.dart' as p;

import '../helpers/magic_starter_config_helper.dart';

/// The `magic_notifications` constraint `starter:install` writes into the host
/// application's own `pubspec.yaml` when the notifications feature is enabled.
///
/// Mirrors this package's floor for the same dependency, and
/// `magic_starter_install_command_test.dart` reads both and fails when they
/// disagree. They describe one dependency from two files, so a disagreement
/// leaves pub no intersection to solve, and pub answers that by walking
/// magic_starter backwards to a release that fits rather than by failing.
const String magicNotificationsConstraint = '^1.3.1';

/// The `material_ui` constraint `starter:install` writes into the host
/// application's own `pubspec.yaml`: the floor `magic` 1.0.0 and `wind_kit`
/// build on.
const String materialUiConstraint = '^1.11.0';

/// Installs and configures Magic Starter inside a host Magic application.
///
/// ## Layered architecture (hybrid manifest + fluent override)
///
/// 1. `install.yaml` at `<magic_starter_root>/install.yaml` declares the
///    STATIC layer: the `magic.provider: MagicStarterServiceProvider`
///    injection into the host's `lib/config/app.dart` providers list. That
///    injection is idempotent (ConfigEditor lookahead regex no-ops on re-run)
///    and is the only manifest-expressible step.
/// 2. [resolveManifestPath] locates that file via [Isolate.resolvePackageUri]
///    starting from `package:magic_starter/magic_starter.dart`.
/// 3. [handle] validates the host is a Magic project, resolves the feature
///    selections (non-interactive `--features` branch or interactive prompt
///    loop), parses the manifest for the provider NAME, and delegates staging
///    to [stageInstaller].
/// 4. [stageInstaller] constructs the [PluginInstaller] directly (NOT via
///    [ManifestInstaller.prepare], whose `_applyMagic` would enqueue the
///    provider injection FIRST). It stages [_applyFluentOverride]'s DYNAMIC,
///    feature-gated transactional `writeFile` ops FIRST (config stub, two
///    middleware files, user / team / dashboard / routes scaffolds), then the
///    helper-backed `injectProvider` LAST. The atomic `.tmp` swap covers only
///    the writeFiles; `injectProvider` commits synchronously and does not roll
///    back, so it must trail every high-risk write (no-rollback ordering).
/// 5. After [PluginInstaller.commit] lands the transactional writes, the
///    helper-backed mutations run (main.dart inject, kernel uncomment + alias
///    inject, RSP route registration, AppServiceProvider inject-or-replace,
///    translation merge, pubspec asset). These read-modify-write the same
///    files multiple times so they cannot be expressed as deferred ops; they
///    run LAST per the no-rollback ordering contract (helper ops do not roll
///    back, so they must follow the high-risk transactional writes).
///
/// ## Test seam
///
/// [getProjectRoot], [getStubSearchPaths], [runDartFormat], and
/// [resolveManifestPath] are overridable so a test subclass can pin the
/// project root + stubs dir + manifest path and stub the `dart format`
/// side effect.
class MagicStarterInstallCommand extends DowelInstallCommand {
  /// Public default constructor. The provider's `commands()` list constructs
  /// this with no arguments; test fixtures subclass + override the seams.
  MagicStarterInstallCommand();

  /// Dynamic feature keys that can be toggled by user input.
  ///
  /// Points at [MagicStarterConfigHelper.featureKeys] rather than repeating it.
  /// The two were separate lists of the same thing and had drifted by a key
  /// each, in opposite directions.
  static const List<String> dynamicFeatureKeys =
      MagicStarterConfigHelper.featureKeys;

  @override
  String get signature =>
      'starter:install '
      '$baseFlags'
      '{--features= : Comma-separated feature keys for non-interactive mode}';

  @override
  String get description =>
      'Install and configure Magic Starter in your application';

  @override
  String pluginName(DowelContext ctx) => 'magic_starter';

  /// Absolute project root path.
  String get projectRoot => getProjectRoot();

  /// Resolves the host project root.
  ///
  /// Overridable in tests.
  String getProjectRoot() {
    return FileHelper.findProjectRoot();
  }

  /// Stub lookup paths.
  ///
  /// Overridable in tests.
  List<String> getStubSearchPaths() {
    return [_resolvePluginStubsDir(), '${Directory.current.path}/assets/stubs'];
  }

  /// Runs `dart format .` from [rootPath].
  ///
  /// Overridable in tests.
  Future<ProcessResult> runDartFormat(String rootPath) {
    return Process.run('dart', ['format', '.'], workingDirectory: rootPath);
  }

  /// Resolves the absolute filesystem path of magic_starter's `install.yaml`.
  ///
  /// Production path: resolves `package:magic_starter/magic_starter.dart` via
  /// [Isolate.resolvePackageUri], walks two directories up to the plugin root,
  /// and returns `<plugin_root>/install.yaml` when present. Returns `null`
  /// when the manifest cannot be located so [handle] surfaces a clean error.
  ///
  /// Overridable in tests.
  Future<String?> resolveManifestPath() async {
    final resolved = await Isolate.resolvePackageUri(
      Uri.parse('package:magic_starter/magic_starter.dart'),
    );
    if (resolved == null || resolved.scheme != 'file') return null;

    final libBarrel = resolved.toFilePath();
    final pluginRoot = p.dirname(p.dirname(libBarrel));
    final manifestPath = p.join(pluginRoot, 'install.yaml');
    return File(manifestPath).existsSync() ? manifestPath : null;
  }

  /// Builds the install context rooted at the overridable [getProjectRoot] so
  /// every transactional + helper op writes into the resolved host project
  /// (and tests can redirect it at a temp directory).
  @override
  InstallContext buildContext(DowelContext ctx) =>
      InstallContext.real(ctx, projectRoot: projectRoot);

  @override
  Future<int> handle(DowelContext ctx) async {
    final bool force = isForce(ctx);

    ctx.output.info('Magic Starter Installer');

    // 1. Validate host app is a Magic project.
    final String appPath = '$projectRoot/lib/config/app.dart';
    if (!FileHelper.fileExists(appPath)) {
      throw Exception(
        'Magic Framework not detected. Run `dart run magic:dowel magic:install` '
        'first.',
      );
    }

    // 2. Resolve features using interactive or non-interactive flow.
    final Map<String, bool> features = _resolveFeatureSelections(ctx);

    // A selection the existing config would not carry fails here: skipping the
    // config and printing success left every feature off after
    // `plugin:install` had written the config with all of them disabled.
    final String? unapplied = _unappliedFeatureSelection(
      ctx,
      features: features,
      force: force,
    );
    if (unapplied != null) {
      ctx.output.error(unapplied);
      return 1;
    }

    // 3. Resolve + parse the install.yaml manifest (the static layer).
    final manifestPath = await resolveManifestPath();
    if (manifestPath == null) {
      ctx.output.error(
        'magic_starter install.yaml could not be resolved. The plugin asset '
        'bundle is missing or the package was loaded from an unexpected '
        'location.',
      );
      return 1;
    }

    final InstallManifest manifest;
    try {
      manifest = ManifestParser.parseFile(manifestPath);
    } on FormatException catch (e) {
      ctx.output.error('install.yaml at $manifestPath: $e');
      return 1;
    } on ManifestValidationException catch (e) {
      ctx.output.error('install.yaml at $manifestPath: ${e.message}');
      return 1;
    }

    // 4. Stage the transactional feature-gated writes FIRST, then the
    //    helper-backed provider injection LAST, and commit atomically.
    final installContext = buildContext(ctx);
    final installer = stageInstaller(
      installContext,
      manifest,
      features: features,
      force: force,
    );
    await installer.commit(dryRun: isDryRun(ctx), force: force);

    // 5. Helper-backed mutations run AFTER the transactional commit. They
    //    read-modify-write the same files repeatedly (uncomment, idempotency
    //    guards, inject-or-replace) so they cannot be deferred ops; ordering
    //    them last honors the no-rollback safety contract.
    _injectIntoMain();
    _injectIntoKernel();
    _injectIntoRouteServiceProvider(features: features);
    _replaceAppServiceProvider(ctx, features: features, force: force);
    _createTranslationFile(ctx, force: force);
    _injectTranslationAssetIntoPubspec();

    // 6. Optional notification package setup.
    await _setupNotifications(ctx, features: features);

    // 7. The analytics feature needs a host hook before the app boots. Said
    //    here for both provider paths: the guidance comment only reaches a
    //    provider the installer writes fresh, not one it injects into.
    if (features['analytics'] ?? false) {
      ctx.output.info(MagicStarterConfigHelper.analyticsHookNotice);
    }

    // 8. Format host app.
    await runDartFormat(projectRoot);

    ctx.output.success('Magic Starter installation completed successfully.');
    return 0;
  }

  /// Builds the fully-staged [PluginInstaller] WITHOUT committing.
  ///
  /// Constructs the installer directly (rather than [ManifestInstaller.prepare],
  /// whose `_applyMagic` would enqueue the provider injection FIRST) and stages
  /// ops in the no-rollback-safe order:
  ///
  /// 1. The DYNAMIC, feature-gated transactional `writeFile` ops via
  ///    [_applyFluentOverride] (config, middleware, models, dashboard, routes).
  ///    The atomic `.tmp` swap covers these.
  /// 2. The helper-backed `injectProvider(manifest.magic.provider)` LAST,
  ///    guarded so an absent provider name is a no-op. The injection commits
  ///    synchronously and does not roll back, so it must trail every
  ///    high-risk write.
  ///
  /// Exposed (not private) so the ordering invariant can be asserted on
  /// `installer.pendingOps` without firing the transaction. The manifest stays
  /// authoritative for the provider name.
  PluginInstaller stageInstaller(
    InstallContext installContext,
    InstallManifest manifest, {
    required Map<String, bool> features,
    required bool force,
  }) {
    final PluginInstaller installer = PluginInstaller(
      installContext,
      pluginName: manifest.pluginName,
    );

    // 1. Transactional writes FIRST (ride the atomic .tmp swap).
    _applyFluentOverride(installer, features: features, force: force);

    // 2. Helper-backed provider injection LAST (synchronous, no rollback).
    final String? provider = manifest.magic.provider;
    if (provider != null) {
      installer.injectProvider(provider);
    }

    return installer;
  }

  /// Conditional layer: stages every feature-gated transactional write onto
  /// [installer] so they commit atomically before the post-commit helper
  /// injects run.
  void _applyFluentOverride(
    PluginInstaller installer, {
    required Map<String, bool> features,
    required bool force,
  }) {
    _stageConfigFile(installer, features: features, force: force);
    _stageMiddlewareFiles(installer, force: force);
    _stageUserModel(installer, features: features, force: force);
    if (features['teams'] ?? false) {
      _stageTeamModel(installer, force: force);
    }
    _stageDashboardView(installer, force: force);
    _stageAppRoutes(installer, force: force);
  }

  Map<String, bool> _resolveFeatureSelections(DowelContext ctx) {
    final String? rawFeaturesOption = ctx.input.option('features') as String?;
    final bool hasFeatureFlag = rawFeaturesOption != null;
    final bool nonInteractive = isNonInteractive(ctx) || hasFeatureFlag;

    final Map<String, bool> features = {
      for (final String key in dynamicFeatureKeys) key: false,
    };

    if (nonInteractive) {
      final String rawFeatures = rawFeaturesOption ?? '';
      final Set<String> selected = rawFeatures
          .split(',')
          .map((String feature) => feature.trim())
          .where((String feature) => feature.isNotEmpty)
          .toSet();

      for (final String key in dynamicFeatureKeys) {
        features[key] =
            selected.contains(key) ||
            MagicStarterConfigHelper.defaultOnFeatureKeys.contains(key);
      }

      return features;
    }

    for (final String key in dynamicFeatureKeys) {
      features[key] = Prompt.confirm(
        'Enable $key feature?',
        defaultValue: MagicStarterConfigHelper.defaultOnFeatureKeys.contains(
          key,
        ),
      );
    }

    return features;
  }

  /// The message for an explicit `--features` selection that the existing
  /// `lib/config/magic_starter.dart` does not hold, or null when there is
  /// nothing to refuse.
  ///
  /// Only an explicit `--features` is checked: without it the installer keeps
  /// its old behaviour of leaving an existing config alone. A selection that
  /// matches the file (a re-run) passes, and `--force` rewrites the file, so
  /// both are left alone. A flag the file does not mention counts as off. One
  /// the installer always writes on is not compared: `--features` cannot name
  /// it off, so an app without it would have its re-run refused.
  String? _unappliedFeatureSelection(
    DowelContext ctx, {
    required Map<String, bool> features,
    required bool force,
  }) {
    if (force || ctx.input.option('features') == null) {
      return null;
    }

    final String configPath = '$projectRoot/lib/config/magic_starter.dart';
    if (!FileHelper.fileExists(configPath)) {
      return null;
    }

    final String existing = FileHelper.readFile(configPath);
    final List<String> differing = <String>[
      for (final String key in dynamicFeatureKeys)
        if (!MagicStarterConfigHelper.defaultOnFeatureKeys.contains(key) &&
            _configFlag(existing, key) != (features[key] ?? false))
          key,
    ];
    if (differing.isEmpty) {
      return null;
    }

    return 'lib/config/magic_starter.dart already exists, so --features was '
        'not applied (it differs for: ${differing.join(', ')}). Commit your '
        'changes and pass --force to rewrite the config from this list; '
        '--force also replaces the generated files, AppServiceProvider '
        'included. A feature that needs no scaffolding can be flipped with '
        '`starter:configure` instead, but teams cannot: it also needs the '
        'Team model, the User team accessors and the bootstrap callbacks. '
        '`plugin:install` writes the config with every feature off unless '
        'you pass --no-bootstrap to it.';
  }

  /// The `true` or `false` the config gives [key], or false when it names none.
  ///
  /// Comments are dropped first, so a commented-out flag is not read as the
  /// setting, and both quote styles are accepted for a hand-edited key.
  bool _configFlag(String source, String key) {
    final RegExpMatch? match = RegExp('[\'"]$key[\'"]\\s*:\\s*(true|false)')
        .firstMatch(_withoutComments(source));
    return match?.group(1) == 'true';
  }

  /// [source] without its `//` and `/* */` comments. A `//` inside a string
  /// literal (a URL) is text, so the scan tracks quotes and escapes.
  String _withoutComments(String source) {
    final StringBuffer out = StringBuffer();
    String? quote;
    for (int i = 0; i < source.length; i++) {
      final String char = source[i];
      final String next = i + 1 < source.length ? source[i + 1] : '';
      if (quote != null) {
        out.write(char);
        if (char == r'\' && next.isNotEmpty) {
          out.write(next);
          i++;
        } else if (char == quote) {
          quote = null;
        }
      } else if (char == "'" || char == '"') {
        quote = char;
        out.write(char);
      } else if (char == '/' && next == '/') {
        while (i < source.length && source[i] != '\n') {
          i++;
        }
        out.write('\n');
      } else if (char == '/' && next == '*') {
        i += 2;
        while (i + 1 < source.length &&
            !(source[i] == '*' && source[i + 1] == '/')) {
          i++;
        }
        i++;
      } else {
        out.write(char);
      }
    }
    return out.toString();
  }

  void _stageConfigFile(
    PluginInstaller installer, {
    required Map<String, bool> features,
    required bool force,
  }) {
    final String configPath = '$projectRoot/lib/config/magic_starter.dart';
    if (_shouldSkip(configPath, force: force)) {
      return;
    }

    final String stub = StubLoader.load(
      'install/magic_starter_config',
      searchPaths: getStubSearchPaths(),
    );

    final String rendered = StubLoader.replace(stub, {
      for (final String key in dynamicFeatureKeys)
        'feature_$key':
            !(features[key] ?? false) &&
                MagicStarterConfigHelper.inheritedFeatureKeys.containsKey(key)
            ? 'null'
            : (features[key] ?? false).toString(),
    });

    installer.writeFile(targetPath: configPath, content: rendered);
  }

  /// Inject config import, config factory, and primary color theme
  /// into the host application's main.dart.
  ///
  /// Steps:
  /// 1. Add magic_starter config import.
  /// 2. Add material_ui import (for MaterialColor/Color).
  /// 3. Inject magicStarterConfig factory into configFactories.
  /// 4. Inject WindThemeData with default primary color palette.
  /// 5. Pass windTheme to MagicApplication constructor.
  void _injectIntoMain() {
    final String mainPath = '$projectRoot/lib/main.dart';
    if (!FileHelper.fileExists(mainPath)) {
      return;
    }

    // 1. Add magic_starter config import.
    ConfigEditor.addImportToFile(
      filePath: mainPath,
      importStatement: "import 'config/magic_starter.dart';",
    );

    // 2. Ensure material_ui import (needed for MaterialColor, Color), and the
    //    dependency the import needs.
    _ensureMaterialUiImport(mainPath);
    _ensureMaterialUiDependency();

    // 3. Inject magicStarterConfig factory into configFactories.
    String content = FileHelper.readFile(mainPath);
    if (!content.contains('magicStarterConfig')) {
      ConfigEditor.insertCodeBeforePattern(
        filePath: mainPath,
        pattern: RegExp(r'^\s+\],\s*$', multiLine: true),
        code: '      () => magicStarterConfig,\n',
      );
    }

    // 4. Inject WindThemeData with default primary color palette.
    content = FileHelper.readFile(mainPath);
    if (!content.contains('WindThemeData')) {
      _injectWindTheme(mainPath);
    }
  }

  /// Inject WindThemeData variable and pass it to MagicApplication.
  ///
  /// Inserts the theme variable before `runApp(` and adds the
  /// `windTheme: windTheme` parameter to the MagicApplication
  /// constructor call.
  void _injectWindTheme(String mainPath) {
    // 1. Insert windTheme variable before runApp(.
    const String windThemeCode = '''
  final windTheme = WindThemeData(
    colors: {
      'primary': MaterialColor(0xFF7C3AED, <int, Color>{
        50: Color(0xFFF3F0FF),
        100: Color(0xFFEDE9FE),
        200: Color(0xFFDDD6FE),
        300: Color(0xFFC4B5FD),
        400: Color(0xFFA78BFA),
        500: Color(0xFF8B5CF6),
        600: Color(0xFF7C3AED),
        700: Color(0xFF6D28D9),
        800: Color(0xFF5B21B6),
        900: Color(0xFF4C1D95),
      }),
    },
  );

''';
    ConfigEditor.insertCodeBeforePattern(
      filePath: mainPath,
      pattern: RegExp(r'^\s+runApp\(', multiLine: true),
      code: windThemeCode,
    );

    // 2. Add windTheme parameter to MagicApplication constructor.
    String content = FileHelper.readFile(mainPath);
    if (content.contains('MagicApplication(') &&
        !content.contains('windTheme:')) {
      // Anchor on the `title:` argument without requiring an immediate closing
      // paren so both `MagicApplication(title: 'X')` and the multi-argument
      // `MagicApplication(title: 'X', titleSuffix: 'Y')` form are matched.
      // Group 1 is the title; group 2 is the remaining arguments (empty for the
      // single-argument form) preserved verbatim after the injected windTheme.
      content = content.replaceFirstMapped(
        RegExp(r"MagicApplication\(\s*title:\s*'([^']*)'([^)]*)\)"),
        (Match m) {
          // The trailing args (group 2) already carry their own leading comma
          // for the multi-argument form (", titleSuffix: 'Y'"); only the
          // single-argument form (empty group 2) needs a comma after
          // windTheme. Emitting an unconditional comma would produce ",,".
          final String rest = m[2] ?? '';
          return 'MagicApplication(\n'
              '      title: \'${m[1]}\',\n'
              '      windTheme: windTheme${rest.isEmpty ? ',' : rest}\n'
              '    )';
        },
      );
      FileHelper.writeFile(mainPath, content);
    }
  }

  void _stageMiddlewareFiles(PluginInstaller installer, {required bool force}) {
    _stageMiddlewareFile(
      installer,
      force: force,
      stubName: 'install/ensure_authenticated',
      targetPath: '$projectRoot/lib/app/middleware/ensure_authenticated.dart',
    );

    _stageMiddlewareFile(
      installer,
      force: force,
      stubName: 'install/redirect_if_authenticated',
      targetPath:
          '$projectRoot/lib/app/middleware/redirect_if_authenticated.dart',
    );
  }

  void _stageMiddlewareFile(
    PluginInstaller installer, {
    required bool force,
    required String stubName,
    required String targetPath,
  }) {
    if (_shouldSkip(targetPath, force: force)) {
      return;
    }

    final String content = StubLoader.load(
      stubName,
      searchPaths: getStubSearchPaths(),
    );

    installer.writeFile(targetPath: targetPath, content: content);
  }

  void _injectIntoKernel() {
    final String kernelPath = '$projectRoot/lib/app/kernel.dart';
    if (!FileHelper.fileExists(kernelPath)) {
      return;
    }

    // 1. Uncomment 'import package:magic/magic.dart' if it exists as a
    //    commented line — addImportToFile skips it due to contains() match.
    String content = FileHelper.readFile(kernelPath);
    final RegExp commentedMagicImport = RegExp(
      r"^\s*//\s*import 'package:magic/magic\.dart';\s*$",
      multiLine: true,
    );
    if (commentedMagicImport.hasMatch(content)) {
      content = content.replaceFirst(
        commentedMagicImport,
        "import 'package:magic/magic.dart';",
      );
      FileHelper.writeFile(kernelPath, content);
    }

    // 2. Add imports (addImportToFile is now safe since we uncommented).
    ConfigEditor.addImportToFile(
      filePath: kernelPath,
      importStatement: "import 'package:magic/magic.dart';",
    );
    ConfigEditor.addImportToFile(
      filePath: kernelPath,
      importStatement: "import 'middleware/ensure_authenticated.dart';",
    );
    ConfigEditor.addImportToFile(
      filePath: kernelPath,
      importStatement: "import 'middleware/redirect_if_authenticated.dart';",
    );

    // 3. Check for UNCOMMENTED Kernel.registerAll — commented code must not
    //    trigger the idempotency guard.
    content = FileHelper.readFile(kernelPath);
    final bool hasUncommentedRegister = RegExp(
      r"^\s*Kernel\.registerAll\(",
      multiLine: true,
    ).hasMatch(content);
    if (hasUncommentedRegister) {
      return;
    }

    // 4. Inject Kernel.registerAll block before closing brace.
    final String registerBlock = '''
  Kernel.registerAll({
    'auth': () => EnsureAuthenticated(),
    'guest': () => RedirectIfAuthenticated(),
  });
''';

    final String updated = content.replaceFirst(
      RegExp(r'}\s*$'),
      '$registerBlock\n}',
    );

    FileHelper.writeFile(kernelPath, updated);
  }

  void _injectIntoRouteServiceProvider({required Map<String, bool> features}) {
    final String providerPath =
        '$projectRoot/lib/app/providers/route_service_provider.dart';

    if (!FileHelper.fileExists(providerPath)) {
      return;
    }

    ConfigEditor.addImportToFile(
      filePath: providerPath,
      importStatement: "import 'package:magic_starter/magic_starter.dart';",
    );

    _insertCallIfMissing(
      filePath: providerPath,
      callCode: '    registerMagicStarterAuthRoutes();\n',
      marker: 'registerMagicStarterAuthRoutes();',
    );

    _insertCallIfMissing(
      filePath: providerPath,
      callCode: '    registerMagicStarterProfileRoutes();\n',
      marker: 'registerMagicStarterProfileRoutes();',
    );

    if (features['teams'] ?? false) {
      _insertCallIfMissing(
        filePath: providerPath,
        callCode: '    registerMagicStarterTeamRoutes();\n',
        marker: 'registerMagicStarterTeamRoutes();',
      );
    }

    if (features['notifications'] ?? false) {
      _insertCallIfMissing(
        filePath: providerPath,
        callCode: '    registerMagicStarterNotificationRoutes();\n',
        marker: 'registerMagicStarterNotificationRoutes();',
      );
    }

    if (features['support'] ?? false) {
      _insertCallIfMissing(
        filePath: providerPath,
        callCode: '    registerMagicStarterSupportRoutes();\n',
        marker: 'registerMagicStarterSupportRoutes();',
      );
    }
  }

  void _insertCallIfMissing({
    required String filePath,
    required String marker,
    required String callCode,
  }) {
    final String content = FileHelper.readFile(filePath);
    if (content.contains(marker)) {
      return;
    }

    ConfigEditor.insertCodeBeforePattern(
      filePath: filePath,
      pattern: RegExp(r'^\s*registerAppRoutes\(\);', multiLine: true),
      code: callCode,
    );
  }

  void _replaceAppServiceProvider(
    DowelContext ctx, {
    required Map<String, bool> features,
    required bool force,
  }) {
    final String targetPath =
        '$projectRoot/lib/app/providers/app_service_provider.dart';

    // When file already exists and --force is not set, inject essential
    // starter code into the existing file instead of replacing it entirely.
    // This handles the typical case where `magic install` has already
    // created the file with user customizations.
    if (FileHelper.fileExists(targetPath) && !force) {
      _injectIntoExistingAppServiceProvider(
        ctx,
        targetPath: targetPath,
        features: features,
      );
      return;
    }

    final String stub = StubLoader.load(
      'install/app_service_provider',
      searchPaths: getStubSearchPaths(),
    );

    // The team callbacks are rendered INSIDE the generated `bootstrap()` call
    // rather than as a separate statement, because `bootstrap()` takes all
    // three or none: a partial set throws an ArgumentError, and omitting them
    // while the teams feature is enabled throws a StateError. Emitting them as
    // one indivisible group is what keeps the generated provider valid.
    final String teamParams = (features['teams'] ?? false)
        ? '''
            currentTeam: () => User.current.currentTeam?.toMagicStarterTeam(),
            allTeams: () => User.current.allTeams.map((t) => t.toMagicStarterTeam()).toList(),
            onSwitch: (teamId) => MagicStarter.switchTeam('\$teamId'),
'''
        : '';

    const String teamsImport = '';

    final String socialLoginBlock = (features['social_login'] ?? false)
        ? '''
    // 4. Register your social login bridge, a MagicStarterSocialAuth
    //    implementation (magic_social_auth's installer renders one). Until
    //    one is registered, login and register offer no providers:
    //
    //    MagicStarter.useSocialAuth(AppSocialAuth());
'''
        : '';

    // What a notification type LOOKS like is answered by magic_notifications
    // now, through its own view registry, so the scaffold emits guidance rather
    // than a call: the generated provider does not import that package, and an
    // emitted `Notify.view.slot(...)` would not compile until the adopter added
    // the import by hand.
    final String notificationsBlock = (features['notifications'] ?? false)
        ? '''
    // 5. Say what your notification types look like. Add
    //    `import 'package:magic_notifications/magic_notifications.dart';`
    //    above, then register one leading icon per type you send:
    //
    //    Notify.view.slot(
    //      NotificationViewRegistry.typeIconSlotView,
    //      'order_shipped',
    //      (context) => WIcon(Icons.local_shipping, className: 'text-lg text-green-500'),
    //    );
    //
    //    The slot named 'default' answers for every type you did not name.
'''
        : '';

    // Guidance for the same reason: this package imports no analytics package,
    // so an emitted `Analytics.setOptOut` would not compile until the adopter
    // added the dependency and the import. Boot refuses to run without the
    // hook while the feature is on, so the missing step is never silent.
    final String analyticsBlock = (features['analytics'] ?? false)
        ? '''
    // 6. Connect the account's "Share usage data" choice to your analytics.
    //    This package imports none, and the app refuses to boot while
    //    `analytics` is on and no hook is set. Run `flutter pub add
    //    magic_analytics` and `dart run magic:dowel plugin:install
    //    magic_analytics`, add
    //    `import 'package:magic_analytics/magic_analytics.dart';` above, then
    //    pass this to the MagicStarter.bootstrap() call:
    //
    //    applyAnalyticsOptOut: (optedOut) => Analytics.setOptOut(optedOut),
'''
        : '';

    final String rendered = StubLoader.replace(stub, {
      'teams_import': teamsImport,
      'team_params': teamParams,
      'social_login_block': socialLoginBlock,
      'notifications_block': notificationsBlock,
      'analytics_block': analyticsBlock,
    });

    FileHelper.writeFile(targetPath, rendered);
    ctx.output.warning(
      'Overwritten: lib/app/providers/app_service_provider.dart',
    );
  }

  /// Injects essential Magic Starter code into an existing AppServiceProvider.
  ///
  /// Adds imports and boot-time configuration calls that are required for the
  /// starter plugin to function. Each injection is idempotent — it checks for
  /// the presence of a marker string before adding code.
  void _injectIntoExistingAppServiceProvider(
    DowelContext ctx, {
    required String targetPath,
    required Map<String, bool> features,
  }) {
    // 1. Add required imports.
    _ensureMaterialUiImport(targetPath);
    ConfigEditor.addImportToFile(
      filePath: targetPath,
      importStatement: "import 'package:magic_starter/magic_starter.dart';",
    );
    ConfigEditor.addImportToFile(
      filePath: targetPath,
      importStatement: "import '../models/user.dart';",
    );

    // Team model import is only added when the full stub is used (--force).
    // In inject mode, the user must add team imports when implementing the
    // team resolver manually.

    // 2. Inject essential boot() code before the closing brace of boot().
    //    Each block uses a marker to prevent duplicate injection.
    String content = FileHelper.readFile(targetPath);

    // 2a. setUserFactory (magic's own Auth session-restoration factory).
    //    Check for uncommented call — the magic install stub contains a
    //    commented-out example that must not trigger the idempotency guard.
    final bool hasUncommentedSetUserFactory = RegExp(
      r'^\s*Auth\.manager\.setUserFactory\(',
      multiLine: true,
    ).hasMatch(content);
    if (!hasUncommentedSetUserFactory) {
      content = _injectBeforeBootClosingBrace(content, '''
    // Magic Starter: Register user factory for auth session restoration.
    Auth.manager.setUserFactory((data) => User.fromMap(data));
''');
    }

    // 2b. useNavigation
    if (!content.contains('useNavigation')) {
      content = _injectBeforeBootClosingBrace(content, '''

    // Magic Starter: Navigation items for sidebar and mobile bottom bar.
    MagicStarter.useNavigation(
      mainItems: [
        MagicStarterNavItem(
          icon: Icons.dashboard_outlined,
          labelKey: 'nav.dashboard',
          path: MagicStarterConfig.homeRoute(),
        ),
        MagicStarterNavItem(
          icon: Icons.settings_outlined,
          labelKey: 'nav.settings',
          path: MagicStarterConfig.profileRoute(),
        ),
      ],
      bottomItems: [
        MagicStarterNavItem(
          icon: Icons.dashboard_outlined,
          labelKey: 'nav.dashboard',
          path: MagicStarterConfig.homeRoute(),
        ),
        MagicStarterNavItem(
          icon: Icons.settings_outlined,
          labelKey: 'nav.settings',
          path: MagicStarterConfig.profileRoute(),
        ),
      ],
    );
''');
    }

    // 2c. bootstrap(): the starter's required identity contract in a single
    //    call: user model, logout, locale options and, only when the teams
    //    feature is enabled, the team resolver trio (bootstrap() rejects a
    //    partial team-callback set, so the trio is emitted all together or
    //    not at all). Guarded on the literal call string rather than on each
    //    former use*() call name, so re-running the installer on an
    //    already-bootstrapped provider does not append a second call.
    //
    //    The legacy setters are checked too, not just bootstrap(). This
    //    injection appends at the END of boot(), so on an app installed before
    //    bootstrap() existed a generic call would land AFTER that app's own
    //    useLocaleOptions() and useLogout() and win by write order, silently
    //    replacing a customized locale list or logout behaviour. An app on the
    //    legacy shape is left alone; `starter:doctor` still reports it as
    //    configured, and migrating is a deliberate edit rather than a surprise
    //    from re-running the installer.
    //    Anchored like the setUserFactory check above, for the same reason: a
    //    commented-out example call must not suppress the injection. A plain
    //    `contains` would let a stray `// MagicStarter.useLogout(...)` leave a
    //    provider permanently unconfigured.
    final bool alreadyConfigured = RegExp(
      r'^\s*MagicStarter\.(bootstrap|useUserModel|useLocaleOptions|useLogout)\(',
      multiLine: true,
    ).hasMatch(content);

    if (!alreadyConfigured) {
      final String teamArgs = (features['teams'] ?? false)
          ? '''
      currentTeam: () => User.current.currentTeam?.toMagicStarterTeam(),
      allTeams: () => User.current.allTeams.map((t) => t.toMagicStarterTeam()).toList(),
      onSwitch: (teamId) => MagicStarter.switchTeam('\$teamId'),
'''
          : '';

      content = _injectBeforeBootClosingBrace(content, '''

    // Magic Starter: Register the required identity contract in one call.
    MagicStarter.bootstrap(
      userFactory: (data) => User.fromMap(data),
      onLogout: () async {
        await Auth.logout();
        MagicRoute.to(MagicStarterConfig.loginRoute());
      },
      locales: {
        'en': 'English',
      },
$teamArgs    );
''');
    }

    FileHelper.writeFile(targetPath, content);
    ctx.output.info('Injected: lib/app/providers/app_service_provider.dart');
  }

  /// Injects [code] before the closing brace of the `boot()` method body.
  ///
  /// Finds the last `}` in the file (class closing brace) and the `}` right
  /// before it (boot method closing brace), then inserts [code] before that.
  String _injectBeforeBootClosingBrace(String content, String code) {
    // Find the boot() method and inject before its closing brace.
    // The pattern: last `}` is the class brace, second-to-last `}` is boot().
    final List<int> bracePositions = [];
    for (int i = 0; i < content.length; i++) {
      if (content[i] == '}') {
        bracePositions.add(i);
      }
    }

    // We need at least 2 closing braces (boot + class).
    if (bracePositions.length < 2) {
      return content;
    }

    // Insert before the second-to-last closing brace (boot method).
    final int bootBrace = bracePositions[bracePositions.length - 2];
    return '${content.substring(0, bootBrace)}$code  ${content.substring(bootBrace)}';
  }

  void _createTranslationFile(DowelContext ctx, {required bool force}) {
    final String targetPath = '$projectRoot/assets/lang/en.json';
    final String relativePath = targetPath.replaceFirst('$projectRoot/', '');

    // 1. Load the stub content as a JSON map.
    final String stubContent = StubLoader.load(
      'install/en',
      searchPaths: getStubSearchPaths(),
    );
    final Map<String, dynamic> sourceData =
        jsonDecode(stubContent) as Map<String, dynamic>;

    // 2. Merge into existing file or write fresh.
    final bool exists = FileHelper.fileExists(targetPath);

    if (exists && !force) {
      // Deep-merge — preserves user-customised values, adds new keys.
      JsonEditor.mergeJsonData(targetPath, sourceData);
      ctx.output.info('Merged: $relativePath');
    } else if (exists && force) {
      // Force — overwrite entirely.
      JsonEditor.mergeJsonData(targetPath, sourceData, force: true);
      ctx.output.warning('Overwritten: $relativePath');
    } else {
      // Fresh write — target does not exist.
      JsonEditor.mergeJsonData(targetPath, sourceData);
      ctx.output.success('Created: $relativePath');
    }
  }

  void _stageUserModel(
    PluginInstaller installer, {
    required bool force,
    required Map<String, bool> features,
  }) {
    final String targetPath = '$projectRoot/lib/app/models/user.dart';
    if (_shouldSkip(targetPath, force: force)) {
      return;
    }

    final String stub = StubLoader.load(
      'install/user',
      searchPaths: getStubSearchPaths(),
    );

    final String teamsBlock = (features['teams'] ?? false)
        ? '''
  /// The user's current team.
  Team? get currentTeam {
    final Map<String, dynamic>? data = getAttribute('current_team') as Map<String, dynamic>?;
    return data != null ? Team.fromMap(data) : null;
  }

  /// All teams the user belongs to.
  List<Team> get allTeams {
    final List<dynamic> data = getAttribute('all_teams') as List<dynamic>? ?? [];
    return data.map((t) => Team.fromMap(t as Map<String, dynamic>)).toList();
  }
'''
        : '';

    final String teamsImport = (features['teams'] ?? false)
        ? "import 'team.dart';"
        : '';

    final String rendered = StubLoader.replace(stub, {
      'teams_block': teamsBlock,
      'teams_import': teamsImport,
    });

    Directory('$projectRoot/lib/app/models').createSync(recursive: true);
    installer.writeFile(targetPath: targetPath, content: rendered);
  }

  void _stageTeamModel(PluginInstaller installer, {required bool force}) {
    final String targetPath = '$projectRoot/lib/app/models/team.dart';
    if (_shouldSkip(targetPath, force: force)) {
      return;
    }

    final String stub = StubLoader.load(
      'install/team',
      searchPaths: getStubSearchPaths(),
    );

    installer.writeFile(targetPath: targetPath, content: stub);
  }

  void _stageDashboardView(PluginInstaller installer, {required bool force}) {
    final String targetPath =
        '$projectRoot/lib/resources/views/dashboard_view.dart';
    if (_shouldSkip(targetPath, force: force)) {
      return;
    }

    final String stub = StubLoader.load(
      'install/dashboard_view',
      searchPaths: getStubSearchPaths(),
    );

    Directory('$projectRoot/lib/resources/views').createSync(recursive: true);
    installer.writeFile(targetPath: targetPath, content: stub);
  }

  void _stageAppRoutes(PluginInstaller installer, {required bool force}) {
    final String targetPath = '$projectRoot/lib/routes/app.dart';

    // When routes file already exists and --force is not set, inject the
    // dashboard imports and layout group into the existing routes file.
    // That read-modify-write cannot be a deferred op, so it runs eagerly here
    // (the file already exists, so no transactional write is staged).
    if (FileHelper.fileExists(targetPath) && !force) {
      _injectIntoExistingAppRoutes(targetPath: targetPath);
      return;
    }

    final String stub = StubLoader.load(
      'install/app_routes',
      searchPaths: getStubSearchPaths(),
    );

    Directory('$projectRoot/lib/routes').createSync(recursive: true);
    installer.writeFile(targetPath: targetPath, content: stub);
  }

  /// Injects DashboardView import and layout-wrapped route group into an
  /// existing routes/app.dart file.
  ///
  /// Each injection is idempotent — checks for markers before adding code.
  void _injectIntoExistingAppRoutes({required String targetPath}) {
    // 1. Add imports.
    ConfigEditor.addImportToFile(
      filePath: targetPath,
      importStatement: "import 'package:magic_starter/magic_starter.dart';",
    );
    ConfigEditor.addImportToFile(
      filePath: targetPath,
      importStatement: "import '../resources/views/dashboard_view.dart';",
    );

    // 2. Inject layout group with dashboard route if not present.
    String content = FileHelper.readFile(targetPath);
    if (!content.contains('DashboardView')) {
      // Find the registerAppRoutes() function body and inject at the start.
      final RegExp bodyPattern = RegExp(
        r'(void registerAppRoutes\(\)\s*\{)',
        multiLine: true,
      );
      final Match? match = bodyPattern.firstMatch(content);
      if (match != null) {
        final String injection = '''

  // Auth-protected routes with AppLayout
  MagicRoute.group(
    layout: (child) => MagicStarter.view.makeLayout('layout.app', child: child),
    middleware: ['auth'],
    layoutId: MagicStarterLayoutIds.app,
    routes: () {
      MagicRoute.page('/', () => const DashboardView());
    },
  );
''';
        content = content.replaceFirst(
          match.group(0)!,
          '${match.group(0)!}$injection',
        );

        // 3. Comment out the original WelcomeView '/' route to avoid conflict
        //    with the layout-wrapped DashboardView '/' route above.
        final RegExp welcomeRoute = RegExp(
          r"^(\s*)(MagicRoute\.page\('/'.*WelcomeView.*\);)",
          multiLine: true,
        );
        content = content.replaceAllMapped(welcomeRoute, (m) {
          return '${m.group(1)}// ${m.group(2)} // Replaced by DashboardView';
        });

        // 4. Comment out the WelcomeView import to avoid unused import warning.
        final RegExp welcomeImport = RegExp(
          r"^(import\s+'.*welcome_view\.dart';)",
          multiLine: true,
        );
        content = content.replaceAllMapped(welcomeImport, (m) {
          return '// ${m.group(1)} // Replaced by DashboardView';
        });

        FileHelper.writeFile(targetPath, content);
      }
    }
  }

  /// Returns `true` when [path] already exists and [force] is not set, meaning
  /// the transactional write should be skipped to preserve the existing file.
  bool _shouldSkip(String path, {required bool force}) {
    return FileHelper.fileExists(path) && !force;
  }

  /// Makes [filePath] import `package:material_ui/material_ui.dart` exactly once.
  ///
  /// A host written before magic 1.0.0 imports `package:flutter/material.dart`
  /// instead. Both libraries define `MaterialColor` and `Colors`, so adding the
  /// second import beside the first makes the generated theme code ambiguous,
  /// and the Flutter one is deprecated, so it is the one that goes (the
  /// `dart fix --apply --code=deprecated_member_use` swap, which magic 1.0.0
  /// asks of every app anyway).
  ///
  /// The directive is matched in either quote style and with any prefix or
  /// combinator (`as m`, `show X`), and its line ending is kept: the URI is
  /// replaced in place, so what the host wrote around it survives. A plain
  /// Flutter import beside a plain `material_ui` one is simply dropped. The
  /// generated code uses `MaterialColor` unprefixed, so a plain `material_ui`
  /// import is added when none is left.
  void _ensureMaterialUiImport(String filePath) {
    const String materialUi = "import 'package:material_ui/material_ui.dart';";
    final RegExp flutterMaterial = RegExp(
      r'''^import\s+(['"])package:flutter/material\.dart\1([^;]*);[ \t]*(\r?\n)?''',
      multiLine: true,
    );
    final RegExp plainMaterialUi = RegExp(
      r'''^import\s+(['"])package:material_ui/material_ui\.dart\1\s*;''',
      multiLine: true,
    );

    final String content = FileHelper.readFile(filePath);
    final bool hadPlainMaterialUi = plainMaterialUi.hasMatch(content);
    final String swapped = content.replaceAllMapped(flutterMaterial, (
      Match match,
    ) {
      final String directives = match.group(2)!;
      if (directives.trim().isEmpty && hadPlainMaterialUi) {
        return '';
      }

      return "import 'package:material_ui/material_ui.dart'$directives;"
          '${match.group(3) ?? ''}';
    });
    if (swapped != content) {
      FileHelper.writeFile(filePath, swapped);
    }

    if (!plainMaterialUi.hasMatch(swapped)) {
      // Before the first directive, never after the "last line that starts
      // with import": a directive can span lines (`import '...'` then `as m;`)
      // and an insert between them would split it.
      final Match? firstImport = RegExp(
        r'^import\s',
        multiLine: true,
      ).firstMatch(swapped);
      final int at = firstImport?.start ?? 0;
      FileHelper.writeFile(
        filePath,
        '${swapped.substring(0, at)}$materialUi\n${swapped.substring(at)}',
      );
    }
  }

  /// Whether the host's `pubspec.yaml` declares [name] under `dependencies:`.
  ///
  /// A line scan rather than a substring match: a commented entry, a
  /// `dev_dependencies` or `dependency_overrides` entry, or a package whose
  /// name merely ends in [name] does not count.
  bool _declaresDependency(String pubspec, String name) {
    bool inDependencies = false;
    for (final String line in pubspec.split(RegExp(r'\r?\n'))) {
      if (RegExp(r'^\S').hasMatch(line)) {
        inDependencies = RegExp(r'^dependencies\s*:').hasMatch(line);

        continue;
      }
      if (inDependencies && RegExp('^\\s+$name\\s*:').hasMatch(line)) {
        return true;
      }
    }

    return false;
  }

  /// Adds `material_ui` to the host's `dependencies`: the imports the install
  /// writes need it, and a host that was not created by `magic:install` 1.0.0
  /// may not have it yet.
  void _ensureMaterialUiDependency() {
    final String pubspecPath = '$projectRoot/pubspec.yaml';
    if (!FileHelper.fileExists(pubspecPath)) {
      return;
    }
    if (_declaresDependency(FileHelper.readFile(pubspecPath), 'material_ui')) {
      return;
    }

    ConfigEditor.addDependencyToPubspec(
      pubspecPath: pubspecPath,
      name: 'material_ui',
      version: materialUiConstraint,
    );
  }

  void _injectTranslationAssetIntoPubspec() {
    final String pubspecPath = '$projectRoot/pubspec.yaml';
    if (!FileHelper.fileExists(pubspecPath)) {
      return;
    }

    final String content = FileHelper.readFile(pubspecPath);
    if (content.contains('- assets/lang/en.json')) {
      return;
    }

    // 1. Attempt to inject into existing flutter: section with assets: list.
    if (_tryInjectIntoFlutterAssets(pubspecPath, content)) {
      return;
    }

    // 2. Attempt to create assets: list in existing flutter: section.
    if (_tryCreateAssetsInFlutterSection(pubspecPath, content)) {
      return;
    }

    // 3. No flutter: section at all — append a new one.
    _appendFlutterSection(pubspecPath, content);
  }

  /// Injects the asset into an existing flutter: section that has an
  /// assets: list. Returns true if successful, false otherwise.
  bool _tryInjectIntoFlutterAssets(String pubspecPath, String content) {
    // Find the flutter: section at the start of a line.
    final flutterMatch = RegExp(
      r'^flutter:\s*$',
      multiLine: true,
    ).firstMatch(content);
    if (flutterMatch == null) {
      return false;
    }

    // Find the next unindented key (start of next section).
    final nextSectionMatch = RegExp(
      r'^\S',
      multiLine: true,
    ).firstMatch(content.substring(flutterMatch.end));
    final flutterEnd = nextSectionMatch != null
        ? flutterMatch.end + nextSectionMatch.start
        : content.length;
    final flutterSection = content.substring(flutterMatch.start, flutterEnd);

    // Early return if no REAL (uncommented) assets: key in the flutter section
    // (a plain contains() would match the commented `# assets:` example).
    if (!RegExp(r'^\s*assets:', multiLine: true).hasMatch(flutterSection)) {
      return false;
    }

    // Find the position of 'assets:' within the flutter section.
    final assetsMatch = RegExp(
      r'^  assets:\s*$',
      multiLine: true,
    ).firstMatch(flutterSection);
    if (assetsMatch == null) {
      return false;
    }

    // Find all asset items (lines starting with '    - ').
    final List<Match> assetItems = RegExp(
      r'^    - .+$',
      multiLine: true,
    ).allMatches(flutterSection.substring(assetsMatch.end)).toList();

    if (assetItems.isEmpty) {
      return false;
    }

    // Insertion point: after the last asset item.
    final lastAsset = assetItems.last;
    final injectionPoint = flutterMatch.start + assetsMatch.end + lastAsset.end;

    // Insert the new asset on a new line.
    final String updated =
        '${content.substring(0, injectionPoint)}\n    - assets/lang/en.json${content.substring(injectionPoint)}';

    FileHelper.writeFile(pubspecPath, updated);
    return true;
  }

  /// Creates an assets: list in an existing flutter: section that lacks one.
  /// Returns true if successful, false otherwise.
  bool _tryCreateAssetsInFlutterSection(String pubspecPath, String content) {
    // Find flutter: at the beginning of a line.
    final flutterMatch = RegExp(
      r'^flutter:\s*$',
      multiLine: true,
    ).firstMatch(content);
    if (flutterMatch == null) {
      return false;
    }

    // Find the next unindented key.
    final nextSectionMatch = RegExp(
      r'^\S',
      multiLine: true,
    ).firstMatch(content.substring(flutterMatch.end));
    final flutterEnd = nextSectionMatch != null
        ? flutterMatch.end + nextSectionMatch.start
        : content.length;
    final flutterSection = content.substring(flutterMatch.start, flutterEnd);

    // Skip if a REAL (uncommented) assets: key already exists. A plain
    // `contains('assets:')` would match the commented `# assets:` example that
    // `flutter create` ships, causing this to bail out and append a SECOND
    // `flutter:` section -> duplicate top-level key -> invalid YAML.
    if (RegExp(r'^\s*assets:', multiLine: true).hasMatch(flutterSection)) {
      return false;
    }

    // Find the end of the 'flutter:' line.
    final flutterLineEnd = content.indexOf('\n', flutterMatch.end);
    if (flutterLineEnd == -1) {
      return false;
    }

    // Insert new assets list after 'flutter:' line.
    final String updated =
        '${content.substring(0, flutterLineEnd + 1)}  assets:\n    - assets/lang/en.json\n${content.substring(flutterLineEnd + 1)}';

    FileHelper.writeFile(pubspecPath, updated);
    return true;
  }

  /// Appends a new flutter: section to the end of the pubspec.yaml.
  void _appendFlutterSection(String pubspecPath, String content) {
    final String trailing = content.endsWith('\n') ? '' : '\n';
    final String updated =
        '$content${trailing}flutter:\n  assets:\n    - assets/lang/en.json\n';

    FileHelper.writeFile(pubspecPath, updated);
  }

  Future<void> _setupNotifications(
    DowelContext ctx, {
    required Map<String, bool> features,
  }) async {
    if (!(features['notifications'] ?? false)) {
      return;
    }

    final String pubspecPath = '$projectRoot/pubspec.yaml';
    if (FileHelper.fileExists(pubspecPath)) {
      try {
        ConfigEditor.addDependencyToPubspec(
          pubspecPath: pubspecPath,
          name: 'magic_notifications',
          version: magicNotificationsConstraint,
        );
      } catch (_) {
        // Ignore YAML update failures to keep install resilient.
      }
    }

    // OneSignal setup needs a user-specific App ID, so it cannot be auto-run
    // here. magic_notifications also has no standalone entrypoint; its
    // installer surfaces through the host app's dowel dispatcher. Point the
    // operator at the correct command instead of shelling out.
    ctx.output.info(
      'Notifications enabled. Complete OneSignal setup by running:\n'
      '  dart run magic:dowel notifications:install --app-id=<your-onesignal-app-id>',
    );
  }

  String _resolvePluginStubsDir() {
    final String packageConfigPath =
        '${Directory.current.path}/.dart_tool/package_config.json';

    if (!File(packageConfigPath).existsSync()) {
      return '${Directory.current.path}/assets/stubs';
    }

    final String content = File(packageConfigPath).readAsStringSync();

    try {
      final Map<String, dynamic> decoded =
          jsonDecode(content) as Map<String, dynamic>;

      final List<dynamic> packages =
          decoded['packages'] as List<dynamic>? ?? [];
      for (final dynamic package in packages) {
        if (package is Map<String, dynamic> &&
            package['name'] == 'magic_starter') {
          final String rootUri = package['rootUri'] as String;

          String packageRoot;
          if (rootUri.startsWith('file://')) {
            packageRoot = Uri.parse(rootUri).toFilePath();
          } else if (rootUri.startsWith('../')) {
            packageRoot = File(packageConfigPath).parent.uri
                .resolve(rootUri)
                .toFilePath();
          } else {
            packageRoot = rootUri;
          }

          return '$packageRoot/assets/stubs'.replaceAll('//', '/');
        }
      }
    } catch (_) {
      // Fall through to local fallback path.
    }

    return '${Directory.current.path}/assets/stubs';
  }
}
