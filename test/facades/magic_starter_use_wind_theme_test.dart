import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Whether [className] carries [token] as a whole utility, allowing a variant
/// prefix (`hover:bg-surface` still counts as carrying `bg-surface`).
bool hasToken(String className, String token) {
  return className
      .split(RegExp(r'\s+'))
      .any((t) => t == token || t.endsWith(':$token'));
}

void main() {
  group('MagicStarter.useWindTheme', () {
    setUp(() {
      MagicApp.reset();
      Magic.flush();
      setUpMagicStarterForTests();
    });

    tearDown(() {
      MagicApp.reset();
      Magic.flush();
    });

    /// A theme whose semantic alias map and primary color are all custom, so a
    /// derived className that carries a semantic token provably re-skins to the
    /// passed palette rather than the shipped default.
    final windTheme = WindThemeData(
      colors: {'primary': Colors.deepPurple},
      aliases: const {
        'bg-surface': 'bg-[#101012] dark:bg-[#101012]',
        'bg-surface-container': 'bg-[#202024] dark:bg-[#202024]',
        'bg-surface-container-high': 'bg-[#303036] dark:bg-[#303036]',
        'text-fg': 'text-[#f0f0f4] dark:text-[#f0f0f4]',
        'text-fg-muted': 'text-[#a0a0a8] dark:text-[#a0a0a8]',
        'text-fg-disabled': 'text-[#606068] dark:text-[#606068]',
        'bg-primary': 'bg-[#6d28d9] dark:bg-[#6d28d9]',
        'text-on-primary': 'text-[#ffffff] dark:text-[#ffffff]',
        'border-color-border': 'border-[#404048] dark:border-[#404048]',
        'border-color-border-subtle': 'border-[#303036] dark:border-[#303036]',
        'bg-destructive': 'bg-[#dc2626] dark:bg-[#dc2626]',
        'text-on-destructive': 'text-[#ffffff] dark:text-[#ffffff]',
        'bg-destructive-container': 'bg-[#7f1d1d] dark:bg-[#7f1d1d]',
        'text-destructive': 'text-[#dc2626] dark:text-[#dc2626]',
        'bg-warning': 'bg-[#d97706] dark:bg-[#d97706]',
      },
    );

    test('derives a semantic alias into every one of the 8 sub-themes', () {
      MagicStarter.useWindTheme(windTheme);

      // 1. Navigation: brand text follows the fill's colour, no text-primary
      // alias being there to settle it.
      expect(
        hasToken(MagicStarter.navigationTheme.brandClassName, 'text-[#6d28d9]'),
        isTrue,
        reason: 'navigation brand should carry the fill colour',
      );

      // 2. Modal: container follows the card/panel surface role.
      expect(
        hasToken(
          MagicStarter.modalTheme.containerClassName,
          'bg-surface-container',
        ),
        isTrue,
        reason: 'modal container should carry the surface-container token',
      );

      // 3. Form: primary button follows the primary role.
      expect(
        hasToken(MagicStarter.formTheme.primaryButtonClassName, 'bg-primary'),
        isTrue,
        reason: 'form primary button should carry the primary token',
      );

      // 4. Card: surface variant follows the base surface role.
      expect(
        hasToken(MagicStarter.cardTheme.surfaceClassName, 'bg-surface'),
        isTrue,
        reason: 'card surface should carry the surface token',
      );

      // 5. Page header: title follows the foreground role.
      expect(
        hasToken(MagicStarter.pageHeaderTheme.titleClassName, 'text-fg'),
        isTrue,
        reason: 'page header title should carry the fg token',
      );

      // 6. Layout: sidebar follows the base surface role.
      expect(
        hasToken(MagicStarter.layoutTheme.sidebarClassName, 'bg-surface'),
        isTrue,
        reason: 'layout sidebar should carry the surface token',
      );

      // 7. Auth: form card follows the card/panel surface role.
      expect(
        hasToken(MagicStarter.authTheme.cardClassName, 'bg-surface-container'),
        isTrue,
        reason: 'auth card should carry the surface-container token',
      );

      // 8. Dropdown: the popover panel follows the card/panel surface role.
      expect(
        hasToken(
          MagicStarter.dropdownTheme.panelClassName,
          'bg-surface-container',
        ),
        isTrue,
        reason: 'dropdown panel should carry the surface-container token',
      );
    });

    test('leaves the button theme at its defaults', () {
      // The recipe already writes the semantic aliases (`bg-primary`,
      // `text-on-primary`, `border-color-border`) itself, so there is no colour
      // to derive here, and shape and size are the host's call. Deriving the
      // border from the role would also hand a fallback palette pair to a host
      // whose theme does not define it, which the recipe never did.
      MagicStarter.useWindTheme(windTheme);

      const defaults = MagicStarterButtonTheme();
      final button = MagicStarter.buttonTheme;

      expect(button.shapeClassName, defaults.shapeClassName);
      expect(button.smClassName, defaults.smClassName);
      expect(button.mdClassName, defaults.mdClassName);
      expect(button.lgClassName, defaults.lgClassName);
      expect(
        button.secondaryBorderClassName,
        defaults.secondaryBorderClassName,
      );
      expect(button.ghostClassName, defaults.ghostClassName);
    });

    test('leaves the field theme at its defaults', () {
      // Height, type and fill of the controls are the host's call, and every
      // default colour is a semantic alias already.
      MagicStarter.useWindTheme(windTheme);

      const defaults = MagicStarterFieldTheme();
      final field = MagicStarter.fieldTheme;

      expect(field.inputSizeClassName, defaults.inputSizeClassName);
      expect(field.selectSizeClassName, defaults.selectSizeClassName);
      expect(field.fillClassName, defaults.fillClassName);
      expect(field.segmentedSmClassName, defaults.segmentedSmClassName);
      expect(field.segmentedMdClassName, defaults.segmentedMdClassName);
      expect(
        field.segmentedPaddingClassName,
        defaults.segmentedPaddingClassName,
      );
    });

    test('keeps a field theme set before it, and one set after it', () {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(inputSizeClassName: 'themed-input'),
      );

      MagicStarter.useWindTheme(windTheme);

      expect(MagicStarter.fieldTheme.inputSizeClassName, 'themed-input');

      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(inputSizeClassName: 'themed-again'),
      );

      expect(MagicStarter.fieldTheme.inputSizeClassName, 'themed-again');
    });

    test('keeps a device theme set before it', () {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          codeClassName: 'themed-code',
          showWaitingLine: true,
        ),
      );

      MagicStarter.useWindTheme(windTheme);

      expect(MagicStarter.deviceTheme.codeClassName, 'themed-code');
      expect(MagicStarter.deviceTheme.showWaitingLine, isTrue);
    });

    test('keeps a settings theme set before it', () {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowSizeClassName: 'themed-row',
          rowSelectedClassName: 'themed-selected',
        ),
      );

      MagicStarter.useWindTheme(windTheme);

      expect(MagicStarter.settingsTheme.rowSizeClassName, 'themed-row');
      expect(
        MagicStarter.settingsTheme.rowSelectedClassName,
        'themed-selected',
      );
    });

    test('copyWith on the derived form theme changes one string only', () {
      // The reason the setters take a whole struct and the theme has copyWith:
      // a host that wants its own input string must not have to copy the other
      // seven fields, nor lose the ones the palette derived.
      MagicStarter.useWindTheme(windTheme);
      final derived = MagicStarter.formTheme;
      const stock = MagicStarterFormTheme();

      MagicStarter.useFormTheme(derived.copyWith(inputClassName: 'x'));
      final themed = MagicStarter.formTheme;

      expect(themed.inputClassName, 'x');
      expect(themed.labelClassName, derived.labelClassName);
      expect(themed.errorClassName, derived.errorClassName);
      expect(themed.placeholderClassName, derived.placeholderClassName);
      expect(themed.primaryButtonClassName, derived.primaryButtonClassName);
      expect(themed.secondaryButtonClassName, derived.secondaryButtonClassName);
      expect(themed.linkClassName, derived.linkClassName);
      expect(themed.checkboxLabelClassName, derived.checkboxLabelClassName);

      // Derived from the palette, not the stock strings a copyWith built on
      // the defaults would hand back.
      expect(themed.labelClassName, isNot(stock.labelClassName));
      expect(themed.placeholderClassName, isNot(stock.placeholderClassName));
      expect(
        themed.primaryButtonClassName,
        isNot(stock.primaryButtonClassName),
      );
      expect(hasToken(themed.labelClassName, 'text-fg'), isTrue);
    });

    test('copyWith on the derived modal theme changes one string only', () {
      MagicStarter.useWindTheme(windTheme);
      final derived = MagicStarter.modalTheme;
      const stock = MagicStarterModalTheme();

      MagicStarter.useModalTheme(
        derived.copyWith(inputClassName: 'x', maxWidth: 560),
      );
      final themed = MagicStarter.modalTheme;

      expect(themed.inputClassName, 'x');
      expect(themed.maxWidth, 560);
      expect(themed.containerClassName, derived.containerClassName);
      expect(themed.headerClassName, derived.headerClassName);
      expect(themed.bodyClassName, derived.bodyClassName);
      expect(themed.footerClassName, derived.footerClassName);
      expect(themed.titleClassName, derived.titleClassName);
      expect(themed.descriptionClassName, derived.descriptionClassName);
      expect(themed.primaryButtonClassName, derived.primaryButtonClassName);
      expect(themed.secondaryButtonClassName, derived.secondaryButtonClassName);
      expect(themed.dangerButtonClassName, derived.dangerButtonClassName);
      expect(themed.warningButtonClassName, derived.warningButtonClassName);
      expect(themed.errorClassName, derived.errorClassName);

      expect(themed.containerClassName, isNot(stock.containerClassName));
      expect(themed.titleClassName, isNot(stock.titleClassName));
      expect(
        themed.primaryButtonClassName,
        isNot(stock.primaryButtonClassName),
      );
    });

    test('keeps the sheet, dialog and handle strings a host set before it', () {
      MagicStarter.useModalTheme(
        const MagicStarterModalTheme(
          sheetContainerClassName: 'sheet',
          dialogContainerClassName: 'dialog',
          handleClassName: 'handle',
        ),
      );

      MagicStarter.useWindTheme(windTheme);
      final themed = MagicStarter.modalTheme;

      expect(themed.sheetContainerClassName, 'sheet');
      expect(themed.dialogContainerClassName, 'dialog');
      expect(themed.handleClassName, 'handle');
    });

    test('leaves the sheet and the dialog on the derived container', () {
      MagicStarter.useWindTheme(windTheme);
      final themed = MagicStarter.modalTheme;

      expect(themed.sheetContainerClassName, isNull);
      expect(themed.dialogContainerClassName, isNull);
      expect(
        themed.handleClassName,
        const MagicStarterModalTheme().handleClassName,
      );
    });

    test('derives every dropdown role from the semantic palette', () {
      MagicStarter.useWindTheme(windTheme);

      final dropdown = MagicStarter.dropdownTheme;

      expect(hasToken(dropdown.panelClassName, 'border-color-border'), isTrue);
      expect(
        hasToken(dropdown.dividerClassName, 'border-color-border'),
        isTrue,
      );
      expect(
        hasToken(dropdown.itemClassName, 'bg-surface-container-high'),
        isTrue,
      );
      expect(dropdown.itemClassName, startsWith('hover:'));
      // The hovered row is container-high, so the tile must not be.
      expect(hasToken(dropdown.tileClassName, 'bg-surface'), isTrue);
      expect(
        hasToken(dropdown.tileClassName, 'bg-surface-container-high'),
        isFalse,
      );
      expect(hasToken(dropdown.textClassName, 'text-fg'), isTrue);
      expect(hasToken(dropdown.mutedTextClassName, 'text-fg-muted'), isTrue);
      expect(dropdown.dangerTextClassName, 'danger:text-destructive');
      expect(dropdown.dangerTileClassName, 'danger:bg-destructive-container');
    });

    test('leaves no raw palette utility in the derived dropdown theme', () {
      MagicStarter.useWindTheme(windTheme);

      final dropdown = MagicStarter.dropdownTheme;

      for (final className in [
        dropdown.panelClassName,
        dropdown.dividerClassName,
        dropdown.itemClassName,
        dropdown.tileClassName,
        dropdown.textClassName,
        dropdown.mutedTextClassName,
        dropdown.dangerTextClassName,
        dropdown.dangerTileClassName,
      ]) {
        expect(
          RegExp(r'(gray|red|white)').hasMatch(className),
          isFalse,
          reason: '"$className" still names a palette colour',
        );
      }
    });

    test('keeps the dropdown derivation when the navigation theme is set', () {
      // A host refines the navigation theme after `useWindTheme` and replaces
      // it whole (the setter has no merge), so the dropdown colours must not
      // live there or that refinement would hand them back to the stock grey.
      MagicStarter.useWindTheme(windTheme);
      MagicStarter.useNavigationTheme(
        const MagicStarterNavigationTheme(brandClassName: 'text-lg text-fg'),
      );

      expect(
        hasToken(
          MagicStarter.dropdownTheme.panelClassName,
          'bg-surface-container',
        ),
        isTrue,
      );
    });

    test('prefixes every token of a fallback pair with the variant', () {
      // With no aliases the roles resolve to palette pairs. A variant written
      // in front of the pair would reach only its first token, so the dark
      // half of a hover or danger field would apply at rest.
      MagicStarter.useWindTheme(WindThemeData());

      final dropdown = MagicStarter.dropdownTheme;

      for (final (variant, className) in [
        ('hover', dropdown.itemClassName),
        ('danger', dropdown.dangerTextClassName),
        ('hover', MagicStarter.navigationTheme.hoverItemClassName),
      ]) {
        for (final token in className.split(RegExp(r'\s+'))) {
          expect(
            token,
            startsWith('$variant:'),
            reason: '"$token" is not scoped to $variant',
          );
        }
      }
      expect(dropdown.panelClassName, contains('bg-'));
    });

    // Same defect as above, in the fields that hover to a role inside a longer
    // string: with no aliases the role is a pair, and `hover:` in front of it
    // reached only the first half, so the dark half (the hover fill or tone)
    // applied at rest in dark mode. One test per field, so each fails alone.
    final hoverFields = <(String, String Function(), String)>[
      (
        'modal secondary button',
        () => MagicStarter.modalTheme.secondaryButtonClassName,
        'bg-surface-container-high',
      ),
      (
        'form secondary button',
        () => MagicStarter.formTheme.secondaryButtonClassName,
        'bg-surface-container',
      ),
      (
        'checkbox label',
        () => MagicStarter.formTheme.checkboxLabelClassName,
        'text-fg',
      ),
      (
        'back control',
        () => MagicStarter.pageHeaderTheme.backControlClassName,
        'text-fg',
      ),
      (
        'theme toggle',
        () => MagicStarter.authTheme.themeToggleClassName,
        'bg-surface-container-high',
      ),
      (
        'guest button',
        () => MagicStarter.authTheme.guestButtonClassName,
        'bg-surface-container',
      ),
    ];

    for (final (field, className, role) in hoverFields) {
      test('scopes the $field role to the hover when the theme omits it', () {
        MagicStarter.useWindTheme(WindThemeData());

        final tokens = className().split(RegExp(r'\s+'));

        for (final token in MagicStarterTokens.defaultAliases[role]!.split(
          ' ',
        )) {
          expect(
            tokens,
            contains('hover:$token'),
            reason: 'the $field does not hover to "$token"',
          );
          expect(
            tokens,
            isNot(contains(token)),
            reason: '"$token" would apply to the $field at rest',
          );
        }
      });
    }

    test('keeps the hover strings of a host that defines the roles', () {
      // A defined role is one bare token, so scoping it to the hover is the
      // same string the derivation always wrote.
      MagicStarter.useWindTheme(windTheme);

      expect(
        MagicStarter.modalTheme.secondaryButtonClassName,
        'px-4 py-2 rounded-lg bg-surface-container border border-color-border '
        'hover:bg-surface-container-high text-fg text-sm font-medium',
      );
      expect(
        MagicStarter.formTheme.secondaryButtonClassName,
        'w-full bg-transparent text-fg-muted hover:bg-surface-container '
        'hover:opacity-90',
      );
      expect(
        MagicStarter.formTheme.checkboxLabelClassName,
        'text-fg-muted hover:text-fg ml-1',
      );
      expect(
        MagicStarter.pageHeaderTheme.backControlClassName,
        'flex items-center justify-center size-9 text-2xl text-fg-muted '
        'hover:text-fg',
      );
      expect(
        MagicStarter.authTheme.themeToggleClassName,
        'p-2 rounded-lg duration-150 bg-transparent '
        'hover:bg-surface-container-high flex items-center justify-center',
      );
      expect(
        MagicStarter.authTheme.guestButtonClassName,
        'w-full bg-transparent text-fg-muted hover:bg-surface-container '
        'hover:opacity-90',
      );
    });

    test('derives on-primary and border roles onto action buttons', () {
      MagicStarter.useWindTheme(windTheme);

      expect(
        hasToken(
          MagicStarter.formTheme.primaryButtonClassName,
          'text-on-primary',
        ),
        isTrue,
      );
      expect(
        hasToken(
          MagicStarter.cardTheme.surfaceClassName,
          'border-color-border',
        ),
        isTrue,
      );
      expect(
        hasToken(
          MagicStarter.modalTheme.dangerButtonClassName,
          'bg-destructive',
        ),
        isTrue,
      );
    });

    test('derives the dropdown avatar initial from on-primary', () {
      // The trigger's background starts at the primary colour, so its initial
      // is the colour a theme chose to put on primary, not a fixed white.
      MagicStarter.useWindTheme(windTheme);

      expect(
        hasToken(
          MagicStarter.navigationTheme.dropdownAvatarTextClassName,
          'text-on-primary',
        ),
        isTrue,
      );
    });

    test('keeps a white dropdown initial when the theme omits on-primary', () {
      MagicStarter.useWindTheme(WindThemeData());

      final className =
          MagicStarter.navigationTheme.dropdownAvatarTextClassName;
      expect(hasToken(className, 'text-on-primary'), isFalse);
      expect(hasToken(className, 'text-white'), isTrue);
    });

    test('falls back to a visible default when the theme omits a role', () {
      // A bare theme defines no semantic aliases; `bg-surface` is unavailable,
      // so the derivation must NOT emit a token that silently no-ops. It falls
      // back to the shipped default palette pair instead.
      MagicStarter.useWindTheme(WindThemeData());

      final surface = MagicStarter.cardTheme.surfaceClassName;
      expect(
        hasToken(surface, 'bg-surface'),
        isFalse,
        reason: 'undefined surface role must not emit a dead alias token',
      );
      expect(
        surface.contains('bg-'),
        isTrue,
        reason: 'card surface must still carry a concrete background',
      );
    });

    test('is additive: individual setters still override afterward', () {
      MagicStarter.useWindTheme(windTheme);

      const override = MagicStarterCardTheme(surfaceClassName: 'bg-zinc-950');
      MagicStarter.useCardTheme(override);

      // The individual setter wins for card.
      expect(MagicStarter.cardTheme.surfaceClassName, 'bg-zinc-950');
      // Other sub-themes still reflect the useWindTheme derivation.
      expect(
        hasToken(MagicStarter.formTheme.primaryButtonClassName, 'bg-primary'),
        isTrue,
      );
    });

    test('does not break the existing useTheme unified hook', () {
      const theme = MagicStarterTheme(
        form: MagicStarterFormTheme(primaryButtonClassName: 'bg-teal-600'),
      );
      MagicStarter.useTheme(theme);

      expect(MagicStarter.formTheme.primaryButtonClassName, 'bg-teal-600');
    });

    // #149: a host that configured a sub-theme in a provider's `boot()` and
    // called `useWindTheme` in `main()` afterwards lost every one of those
    // fields without a word, and a content box that no longer fit its screens
    // rendered them blank.
    group('call order', () {
      const hostFocus = 'focus:ring-2 focus:ring-primary';
      const hostContent = 'flex-1 min-h-0 pb-4';

      void configureHostBefore() {
        MagicStarter.useLayoutTheme(
          const MagicStarterLayoutTheme(
            navigationBreakpoint: 'sm',
            contentClassName: hostContent,
            contentScrollPrimary: true,
          ),
        );
        MagicStarter.useNavigationTheme(
          const MagicStarterNavigationTheme(focusItemClassName: hostFocus),
        );
      }

      void configureHostAfter() {
        MagicStarter.useLayoutTheme(
          MagicStarter.layoutTheme.copyWith(
            navigationBreakpoint: 'sm',
            contentClassName: hostContent,
            contentScrollPrimary: true,
          ),
        );
        MagicStarter.useNavigationTheme(
          MagicStarter.navigationTheme.copyWith(focusItemClassName: hostFocus),
        );
      }

      /// The layout and navigation fields the test reads, in one comparable
      /// list, so the two call orders can be held against each other.
      List<Object?> snapshot() {
        final layout = MagicStarter.layoutTheme;
        final navigation = MagicStarter.navigationTheme;

        return [
          layout.navigationBreakpoint,
          layout.contentClassName,
          layout.contentScrollPrimary,
          layout.sidebarClassName,
          layout.headerClassName,
          layout.brandBarClassName,
          layout.contentBackgroundLightColor,
          layout.contentBackgroundDarkColor,
          layout.drawerBackgroundLightColor,
          layout.drawerBackgroundDarkColor,
          navigation.focusItemClassName,
          navigation.brandClassName,
          navigation.hoverItemClassName,
        ];
      }

      test('keeps the host fields set before it', () {
        configureHostBefore();
        MagicStarter.useWindTheme(windTheme);

        expect(MagicStarter.layoutTheme.navigationBreakpoint, 'sm');
        expect(MagicStarter.layoutTheme.contentClassName, hostContent);
        expect(MagicStarter.layoutTheme.contentScrollPrimary, isTrue);
        expect(MagicStarter.navigationTheme.focusItemClassName, hostFocus);
      });

      test('still derives the fields the host left alone', () {
        configureHostBefore();
        MagicStarter.useWindTheme(windTheme);

        expect(
          hasToken(MagicStarter.layoutTheme.sidebarClassName, 'bg-surface'),
          isTrue,
        );
        expect(
          hasToken(MagicStarter.layoutTheme.headerClassName, 'bg-surface'),
          isTrue,
        );
        expect(
          hasToken(
            MagicStarter.navigationTheme.brandClassName,
            'text-[#6d28d9]',
          ),
          isTrue,
        );
      });

      test('gives the same theme whichever side of the setters it is', () {
        configureHostBefore();
        MagicStarter.useWindTheme(windTheme);
        final before = snapshot();

        MagicStarter.manager.reset();
        MagicStarter.useWindTheme(windTheme);
        configureHostAfter();

        expect(snapshot(), before);
      });

      test('re-derives what an earlier call derived', () {
        configureHostBefore();
        MagicStarter.useWindTheme(windTheme);
        MagicStarter.useWindTheme(WindThemeData());

        expect(
          hasToken(MagicStarter.layoutTheme.sidebarClassName, 'bg-surface'),
          isFalse,
          reason: 'the second palette did not replace the first',
        );
        expect(MagicStarter.layoutTheme.navigationBreakpoint, 'sm');
        expect(MagicStarter.navigationTheme.focusItemClassName, hostFocus);
      });

      // A host value that a later palette happens to derive too must stay the
      // host's: the palette that derived it may be replaced by one that does
      // not, and the host never changed its value.
      test('keeps a host value a palette between two calls also derived', () {
        final matching = MagicStarterTheme.fromWind(windTheme)
            .layout
            .sidebarClassName;
        MagicStarter.useLayoutTheme(
          MagicStarterLayoutTheme(sidebarClassName: matching),
        );

        MagicStarter.useWindTheme(WindThemeData());
        MagicStarter.useWindTheme(windTheme);
        MagicStarter.useWindTheme(WindThemeData());

        expect(MagicStarter.layoutTheme.sidebarClassName, matching);
      });

      // A background is a colour and a shade read together by `wColor`, so a
      // host that set one half owns the pair: taking the other half from the
      // palette paints a shade the host never chose.
      // Each half of `('ink', 950)` matches something the merge discounts:
      // the colour the palette derived and the stock shade. The pair as a
      // whole matches neither, so it is the host's.
      test('keeps a host pair whose halves each match a discounted value', () {
        const ink = MaterialColor(0xFF223344, <int, Color>{
          50: Color(0xFFF1F2F4),
          800: Color(0xFF1A2230),
          950: Color(0xFF0E0F11),
        });
        final palette = WindThemeData(
          colors: const {'ink': ink},
          aliases: const {'bg-surface': 'bg-ink-50 dark:bg-ink-800'},
        );
        MagicStarter.useWindTheme(palette);
        MagicStarter.useLayoutTheme(
          MagicStarter.layoutTheme.copyWith(contentBackgroundDarkShade: 950),
        );

        MagicStarter.useWindTheme(palette);
        final layout = MagicStarter.layoutTheme;

        expect(
          (
            layout.contentBackgroundDarkColor,
            layout.contentBackgroundDarkShade,
          ),
          ('ink', 950),
        );
      });

      test('keeps a background colour and its shade as one pair', () {
        const ink = MaterialColor(0xFF223344, <int, Color>{
          50: Color(0xFFF1F2F4),
          200: Color(0xFFCCD0D8),
          800: Color(0xFF1A2230),
        });
        MagicStarter.useLayoutTheme(
          const MagicStarterLayoutTheme(
            contentBackgroundDarkColor: 'red',
            drawerBackgroundLightShade: 100,
          ),
        );

        MagicStarter.useWindTheme(
          WindThemeData(
            colors: const {'ink': ink},
            aliases: const {'bg-surface': 'bg-ink-200 dark:bg-ink-800'},
          ),
        );
        final layout = MagicStarter.layoutTheme;
        const stock = MagicStarterLayoutTheme();

        expect(
          (
            layout.contentBackgroundDarkColor,
            layout.contentBackgroundDarkShade,
          ),
          ('red', stock.contentBackgroundDarkShade),
        );
        expect(
          (
            layout.drawerBackgroundLightColor,
            layout.drawerBackgroundLightShade,
          ),
          (stock.drawerBackgroundLightColor, 100),
        );
        expect(
          (
            layout.contentBackgroundLightColor,
            layout.contentBackgroundLightShade,
          ),
          ('ink', 200),
        );
      });

      // What the docs tell a host: after `useWindTheme` a setter takes its
      // whole struct, so a fresh one hands back the stock colours it omits
      // and `copyWith` on the active theme keeps them.
      test('loses the derived fields to a fresh struct set after it', () {
        MagicStarter.useWindTheme(windTheme);
        MagicStarter.useLayoutTheme(
          const MagicStarterLayoutTheme(navigationBreakpoint: 'sm'),
        );

        expect(
          MagicStarter.layoutTheme.sidebarClassName,
          const MagicStarterLayoutTheme().sidebarClassName,
        );

        MagicStarter.manager.reset();
        MagicStarter.useWindTheme(windTheme);
        MagicStarter.useLayoutTheme(
          MagicStarter.layoutTheme.copyWith(navigationBreakpoint: 'sm'),
        );

        expect(
          hasToken(MagicStarter.layoutTheme.sidebarClassName, 'bg-surface'),
          isTrue,
        );
      });

      test('treats a field left on its default as the host not setting it', () {
        MagicStarter.useLayoutTheme(const MagicStarterLayoutTheme());
        MagicStarter.useWindTheme(windTheme);

        expect(
          hasToken(MagicStarter.layoutTheme.sidebarClassName, 'bg-surface'),
          isTrue,
        );
      });

      test('keeps a host button and field theme set before it', () {
        const button = MagicStarterButtonTheme(
          shapeClassName: 'rounded-full',
          ghostClassName: 'bg-glass text-fg border border-color-glass-border',
          intentSizeClassNames: {
            ButtonIntent.ghost: {ButtonSize.md: 'px-4 py-3 min-h-11'},
          },
          focusRingClassName: 'focus:ring-2 focus:ring-primary',
          disabledClassNames: {ButtonIntent.primary: 'text-fg-disabled'},
        );
        const field = MagicStarterFieldTheme(inputSizeClassName: 'py-[11px]');
        MagicStarter.useButtonTheme(button);
        MagicStarter.useFieldTheme(field);
        MagicStarter.useWindTheme(windTheme);

        expect(MagicStarter.buttonTheme.shapeClassName, 'rounded-full');
        expect(
          MagicStarter.buttonTheme.focusRingClassName,
          'focus:ring-2 focus:ring-primary',
        );
        expect(
          MagicStarter.buttonTheme.ghostClassName,
          'bg-glass text-fg border border-color-glass-border',
        );
        expect(MagicStarter.buttonTheme.intentSizeClassNames, {
          ButtonIntent.ghost: {ButtonSize.md: 'px-4 py-3 min-h-11'},
        });
        expect(MagicStarter.buttonTheme.disabledClassNames, {
          ButtonIntent.primary: 'text-fg-disabled',
        });

        // A second call reads the map as the host's again, not as derived.
        MagicStarter.useWindTheme(windTheme);

        expect(MagicStarter.buttonTheme.intentSizeClassNames, {
          ButtonIntent.ghost: {ButtonSize.md: 'px-4 py-3 min-h-11'},
        });
        expect(MagicStarter.fieldTheme.inputSizeClassName, 'py-[11px]');
      });

      test('keeps a host focus ring set before it', () {
        MagicStarter.useFormTheme(
          const MagicStarterFormTheme(
            focusRingClassName: 'focus:ring-2 focus:ring-bg-primary',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        expect(
          MagicStarter.formTheme.focusRingClassName,
          'focus:ring-2 focus:ring-bg-primary',
        );
      });

      test('keeps a host field focus class set before it', () {
        MagicStarter.useFormTheme(
          const MagicStarterFormTheme(
            inputFocusClassName: 'focus:ring-2 focus:ring-bg-primary',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        expect(
          MagicStarter.formTheme.inputFocusClassName,
          'focus:ring-2 focus:ring-bg-primary',
        );
      });

      test('derives the sent page text from the foreground roles', () {
        MagicStarter.useWindTheme(windTheme);
        final MagicStarterAuthTheme auth = MagicStarter.authTheme;

        expect(hasToken(auth.sentEmailClassName, 'text-fg'), isTrue);
        expect(hasToken(auth.sentNoteClassName, 'text-fg-muted'), isTrue);
        expect(hasToken(auth.sentHintClassName, 'text-fg-muted'), isTrue);
      });

      test('keeps the host sent page classNames set before it', () {
        MagicStarter.useAuthTheme(
          MagicStarter.authTheme.copyWith(
            sentEmailClassName: 'text-lg font-bold text-fg',
            resendButtonClassName: 'w-full rounded-full',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        expect(
          MagicStarter.authTheme.sentEmailClassName,
          'text-lg font-bold text-fg',
        );
        expect(
          MagicStarter.authTheme.resendButtonClassName,
          'w-full rounded-full',
        );
      });

      test('keeps the sent page layout hooks a host set before it', () {
        MagicStarter.useAuthTheme(
          const MagicStarterAuthTheme(
            sentMarkClassName: 'w-32 h-32 rounded-full bg-primary-container',
            sentMarkIconClassName: 'text-[52px] text-primary',
            sentMarkIcon: Icons.mail_outline,
            sentTitleClassName: 'text-2xl tv:text-[40px] font-bold text-fg',
            sentBodyClassName: 'flex flex-col items-center gap-4',
            sentActionsClassName: 'flex flex-col gap-3 tv:flex-row',
            sentPrimaryButtonClassName: 'bg-primary tv:px-8',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        final MagicStarterAuthTheme auth = MagicStarter.authTheme;
        expect(
          auth.sentMarkClassName,
          'w-32 h-32 rounded-full bg-primary-container',
        );
        expect(auth.sentMarkIconClassName, 'text-[52px] text-primary');
        expect(auth.sentMarkIcon, Icons.mail_outline);
        expect(
          auth.sentTitleClassName,
          'text-2xl tv:text-[40px] font-bold text-fg',
        );
        expect(auth.sentBodyClassName, 'flex flex-col items-center gap-4');
        expect(auth.sentActionsClassName, 'flex flex-col gap-3 tv:flex-row');
        expect(auth.sentPrimaryButtonClassName, 'bg-primary tv:px-8');
      });

      test('leaves the sent page layout hooks a host did not set at stock', () {
        MagicStarter.useWindTheme(windTheme);

        const stock = MagicStarterAuthTheme();
        final MagicStarterAuthTheme auth = MagicStarter.authTheme;
        expect(auth.sentMarkClassName, stock.sentMarkClassName);
        expect(auth.sentMarkIconClassName, stock.sentMarkIconClassName);
        expect(auth.sentMarkIcon, stock.sentMarkIcon);
        expect(auth.sentTitleClassName, isNull);
        expect(auth.sentBodyClassName, stock.sentBodyClassName);
        expect(auth.sentActionsClassName, stock.sentActionsClassName);
        expect(auth.sentPrimaryButtonClassName, isNull);
      });

      test('keeps the auth screen hooks a host set before it', () {
        MagicStarter.useAuthTheme(
          const MagicStarterAuthTheme(
            themeToggleRowClassName: 'hidden md:flex tv:hidden',
            registerFieldsClassName: 'flex flex-col gap-4 tv:grid',
            legalClassName: 'wrap tv:justify-start',
            legalTextClassName: 'type-label-sm text-fg-muted',
            legalLinkClassName: 'type-label-sm font-semibold text-fg underline',
            linkRowClassName: 'flex flex-col items-center',
            linkRowContentClassName: 'wrap gap-x-1',
            submitButtonClassName: 'tv:min-w-[360px] bg-primary',
            submitContainerClassName: 'flex flex-col tv:items-start',
            loginSubmitButtonClassName: 'tv:text-xl bg-primary',
            loginSubmitContainerClassName: 'flex flex-col items-stretch',
            successMarkClassName: 'w-[72px] h-[72px] bg-primary-container',
            successMarkIconClassName: 'text-success',
            successMessageClassName: 'type-body-md text-fg-muted',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        final MagicStarterAuthTheme auth = MagicStarter.authTheme;
        expect(auth.themeToggleRowClassName, 'hidden md:flex tv:hidden');
        expect(auth.registerFieldsClassName, 'flex flex-col gap-4 tv:grid');
        expect(auth.legalClassName, 'wrap tv:justify-start');
        expect(auth.legalTextClassName, 'type-label-sm text-fg-muted');
        expect(
          auth.legalLinkClassName,
          'type-label-sm font-semibold text-fg underline',
        );
        expect(auth.linkRowClassName, 'flex flex-col items-center');
        expect(auth.linkRowContentClassName, 'wrap gap-x-1');
        expect(auth.submitButtonClassName, 'tv:min-w-[360px] bg-primary');
        expect(auth.submitContainerClassName, 'flex flex-col tv:items-start');
        expect(auth.loginSubmitButtonClassName, 'tv:text-xl bg-primary');
        expect(
          auth.loginSubmitContainerClassName,
          'flex flex-col items-stretch',
        );
        expect(
          auth.successMarkClassName,
          'w-[72px] h-[72px] bg-primary-container',
        );
        expect(auth.successMarkIconClassName, 'text-success');
        expect(auth.successMessageClassName, 'type-body-md text-fg-muted');
      });

      test('keeps the social placement a host set before it', () {
        MagicStarter.useAuthTheme(
          const MagicStarterAuthTheme(
            socialAboveFieldsClassName: 'flex flex-col md:hidden',
            socialBelowSubmitClassName: 'hidden md:flex flex-col',
            socialAboveFieldsDividerLabelKey: 'auth.or_with_email',
            socialBelowSubmitDividerLabelKey: 'auth.or_with',
          ),
        );
        MagicStarter.useWindTheme(windTheme);

        final MagicStarterAuthTheme auth = MagicStarter.authTheme;
        expect(auth.socialAboveFieldsClassName, 'flex flex-col md:hidden');
        expect(auth.socialBelowSubmitClassName, 'hidden md:flex flex-col');
        expect(auth.socialAboveFieldsDividerLabelKey, 'auth.or_with_email');
        expect(auth.socialBelowSubmitDividerLabelKey, 'auth.or_with');
      });

      test('leaves the auth screen hooks a host did not set at stock', () {
        MagicStarter.useWindTheme(windTheme);

        const stock = MagicStarterAuthTheme();
        final MagicStarterAuthTheme auth = MagicStarter.authTheme;
        expect(auth.submitButtonClassName, isNull);
        expect(auth.loginSubmitButtonClassName, isNull);
        expect(auth.loginSubmitContainerClassName, isNull);
        expect(auth.successMarkClassName, stock.successMarkClassName);
        expect(auth.legalLinkClassName, stock.legalLinkClassName);
        expect(auth.registerFieldsClassName, stock.registerFieldsClassName);
      });

      test('keeps a host builder set before it', () {
        Widget brand(BuildContext context) => const SizedBox();
        MagicStarter.useNavigationTheme(
          MagicStarterNavigationTheme(brandBuilder: brand),
        );
        MagicStarter.useWindTheme(windTheme);

        expect(MagicStarter.navigationTheme.brandBuilder, same(brand));
      });

      test('leaves useTheme a whole replacement', () {
        configureHostBefore();
        MagicStarter.useTheme(const MagicStarterTheme());

        expect(MagicStarter.layoutTheme.navigationBreakpoint, 'lg');
      });
    });
  });
}
