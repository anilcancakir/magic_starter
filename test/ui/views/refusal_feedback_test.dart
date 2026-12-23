import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/views/profile/magic_starter_profile_sub_page_view.dart';
import 'package:magic_starter/src/ui/views/settings/preferences/magic_starter_language_view.dart';
import 'package:magic_starter/src/ui/views/settings/preferences/magic_starter_timezone_view.dart';
import 'package:magic_starter/src/ui/views/settings/security/magic_starter_sessions_view.dart';
import 'package:magic_starter/src/ui/views/settings/security/magic_starter_two_factor_view.dart';
import 'package:material_ui/material_ui.dart' hide Switch;

/// One write or read of a screen: what a person does, the request it sends
/// and the sentence of its own the screen falls back to.
typedef _Screen = ({
  String name,
  Widget view,
  String request,
  String fallback,
  Future<void> Function(WidgetTester tester) act,
});

/// Every screen that reports through the controllers' error state has to draw
/// it: a refusal kept on the controller is one nobody reads.
void main() {
  final Map<String, MagicResponse> answers = <String, MagicResponse>{};

  /// [sentence] on the screen once, where a screen reader speaks it as it
  /// appears.
  void expectSpoken(String sentence) {
    expect(find.text(sentence), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(sentence),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      ),
      findsOneWidget,
    );
  }

  void signIn({bool guest = false}) {
    Auth.fake(
      user: MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 1,
        'name': 'Ada Lovelace',
        'email': 'ada@example.com',
        'has_password': !guest,
        'is_guest': guest,
        'timezone': 'Europe/Istanbul',
        'locale': 'en',
        'profile_photo_url': guest ? null : 'https://example.com/ada.png',
      }),
    );
    for (final String ability in <String>[
      'update-profile-photo',
      'update-email',
      'update-phone',
      'update-password',
      'verify-email',
      'manage-two-factor',
      'manage-newsletter',
      'logout-sessions',
      'delete-account',
    ]) {
      Gate.define('starter.$ability', (_, [_]) => !guest);
    }
  }

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Gate.flush();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    for (final String feature in <String>[
      'teams',
      'sessions',
      'profile_photos',
      'email_verification',
      'two_factor',
      'timezones',
    ]) {
      Config.set('magic_starter.features.$feature', true);
    }
    signIn();
    answers
      ..clear()
      ..addAll(<String, MagicResponse>{
        'GET /sessions': Http.response(<String, dynamic>{'data': <dynamic>[]}),
        'GET /teams/1/members': Http.response(<String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{
              'id': 2,
              'name': 'Grace Hopper',
              'email': 'grace@example.com',
              'role': 'member',
            },
          ],
        }),
        'GET /teams/1/invitations': Http.response(<String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{
              'id': 3,
              'email': 'alan@example.com',
              'role': 'member',
            },
          ],
        }),
      });
    Http.fake(
      (request) =>
          answers['${request.method} ${request.url}'] ??
          Http.response(<String, dynamic>{}, 404),
    );
    Magic.put(MagicStarterProfileController());
    Magic.put(MagicStarterTeamController()).currentTeamId.value = 1;
  });

  tearDown(() {
    Auth.unfake();
    Http.unfake();
    Gate.flush();
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
  });

  Future<void> mount(
    WidgetTester tester,
    Widget view, {
    Size size = const Size(1200, 5000),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: MagicRouter.instance.navigatorKey,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
        home: Scaffold(body: view),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(WFormInput, label);

  Future<void> press(WidgetTester tester, String label) =>
      tap(tester, find.widgetWithText(MSButton, label).first);

  Future<void> upgradeGuest(WidgetTester tester) async {
    await tester.enterText(field('attributes.email').last, 'ada@example.com');
    await tester.enterText(field('attributes.password'), 'new-secret-123');
    await tester.enterText(
      field('attributes.password_confirmation').last,
      'new-secret-123',
    );
    await press(tester, 'magic_starter.guest_upgrade.button');
  }

  final List<_Screen> screens = <_Screen>[
    (
      name: 'creating a team',
      view: const MagicStarterTeamCreateView(),
      request: 'POST /teams',
      fallback: 'teams.create_failed',
      act: (tester) async {
        await tester.enterText(field('teams.team_name'), 'Acme');
        await press(tester, 'teams.create_team');
      },
    ),
    (
      name: 'renaming a team',
      view: const MagicStarterTeamSettingsView(),
      request: 'PUT /teams/1',
      fallback: 'teams.update_failed',
      act: (tester) async {
        await tester.enterText(field('teams.team_name'), 'Acme');
        await press(tester, 'common.save');
      },
    ),
    (
      name: 'inviting a member',
      view: const MagicStarterTeamSettingsView(),
      request: 'POST /teams/1/invitations',
      fallback: 'teams.invite_failed',
      act: (tester) async {
        await tester.enterText(field('attributes.email'), 'new@example.com');
        await tap(tester, find.text('teams.send_invite'));
      },
    ),
    (
      name: 'removing a member',
      view: const MagicStarterTeamSettingsView(),
      request: 'DELETE /teams/1/members/2',
      fallback: 'teams.member_remove_failed',
      act: (tester) async {
        await tap(tester, find.byIcon(Icons.close).first);
        await tap(tester, find.text('teams.remove'));
      },
    ),
    (
      name: 'cancelling an invitation',
      view: const MagicStarterTeamSettingsView(),
      request: 'DELETE /teams/1/invitations/3',
      fallback: 'teams.cancel_invite_failed',
      act: (tester) async {
        await tap(tester, find.byIcon(Icons.close).last);
        await tap(tester, find.text('common.confirm'));
      },
    ),
    (
      name: 'loading the members',
      view: const MagicStarterTeamSettingsView(),
      request: 'GET /teams/1/members',
      fallback: 'errors.unexpected',
      act: (_) async {},
    ),
    (
      name: 'loading the invitations',
      view: const MagicStarterTeamSettingsView(),
      request: 'GET /teams/1/invitations',
      fallback: 'errors.unexpected',
      act: (_) async {},
    ),
    for (final (String page, Widget view) in <(String, Widget)>[
      ('profile page', const MagicStarterProfileSubPageView()),
      ('profile settings', const MagicStarterProfileSettingsView()),
    ]) ...<_Screen>[
      (
        name: 'saving the profile on the $page',
        view: view,
        request: 'PUT /user/profile',
        fallback: 'profile.update_failed',
        act: (tester) => press(tester, 'common.save'),
      ),
      (
        name: 'the verification mail on the $page',
        view: view,
        request: 'POST /email/verification-notification',
        fallback: 'magic_starter.email_verification.send_error',
        act: (tester) =>
            press(tester, 'magic_starter.email_verification.resend_button'),
      ),
      (
        name: 'removing the photo on the $page',
        view: view,
        request: 'DELETE /user/profile-photo',
        fallback: 'profile.photo_delete_failed',
        act: (tester) => press(tester, 'common.remove'),
      ),
    ],
    for (final (String page, Widget view) in <(String, Widget)>[
      ('sessions page', const MagicStarterSessionsView()),
      ('profile settings', const MagicStarterProfileSettingsView()),
    ])
      (
        name: 'loading the sessions on the $page',
        view: view,
        request: 'GET /sessions',
        fallback: 'profile.sessions_fetch_error',
        act: (_) async {},
      ),
    (
      name: 'saving the timezone',
      view: const MagicStarterTimezoneView(),
      request: 'PUT /user/profile',
      fallback: 'profile.update_failed',
      act: (tester) => press(tester, 'common.save'),
    ),
    (
      name: 'saving the language',
      view: const MagicStarterLanguageView(),
      request: 'PUT /user/profile',
      fallback: 'profile.update_failed',
      act: (tester) => press(tester, 'common.save'),
    ),
  ];

  /// A 503 with a reason, and two 422s the screen cannot place on a field.
  final List<(String, MagicResponse, String?)> refusals =
      <(String, MagicResponse, String?)>[
        (
          'a feature staff switched off',
          Http.response(<String, dynamic>{
            'code': 'feature_switched_off',
            'message': 'Back at noon.',
          }, 503),
          'Back at noon.',
        ),
        (
          'an error on a field the screen does not draw',
          Http.response(<String, dynamic>{
            'errors': <String, dynamic>{
              'undrawn': <String>['Nobody sees this.'],
            },
          }, 422),
          null,
        ),
        (
          'a blank field error',
          Http.response(<String, dynamic>{
            'errors': <String, dynamic>{
              'name': <String>[' '],
              'email': <String>[''],
            },
          }, 422),
          null,
        ),
      ];

  for (final _Screen screen in screens) {
    for (final (String reason, MagicResponse answer, String? sentence)
        in refusals) {
      // A list has no field at all, so its 422 shows the sentence as it is.
      if (answer.isValidationError &&
          screen.request.startsWith('GET /teams/')) {
        continue;
      }

      testWidgets('${screen.name} says so when refused by $reason', (
        tester,
      ) async {
        answers[screen.request] = answer;
        await mount(tester, screen.view);

        await screen.act(tester);

        expectSpoken(sentence ?? screen.fallback);
      });
    }
  }

  for (final (String page, Widget view) in <(String, Widget)>[
    ('profile page', const MagicStarterProfileSubPageView()),
    ('profile settings', const MagicStarterProfileSettingsView()),
  ]) {
    testWidgets('a guest upgrade on the $page says why it was refused', (
      tester,
    ) async {
      signIn(guest: true);
      answers['PUT /user/profile'] = refusals.first.$2;
      await mount(tester, view);

      await upgradeGuest(tester);
      expect(find.text('Back at noon.'), findsOneWidget);

      answers['PUT /user/profile'] = Http.response(<String, dynamic>{
        'message': 'Taken.',
        'errors': <String, dynamic>{
          'email': <String>['Taken.'],
        },
      }, 422);
      await press(tester, 'magic_starter.guest_upgrade.button');

      expect(find.text('Back at noon.'), findsNothing);
      expect(find.text('Taken.'), findsOneWidget);
    });
  }

  for (final (String name, int index, String key) in <(String, int, String)>[
    ('creating a team', 0, 'name'),
    ('renaming a team', 1, 'name'),
    ('inviting a member', 2, 'email'),
    ('saving the profile on the profile page', 7, 'name'),
    ('saving the profile on the profile settings', 10, 'name'),
  ]) {
    testWidgets('$name shows a drawn field error once, on its field', (
      tester,
    ) async {
      final _Screen screen = screens[index];
      expect(screen.name, name);
      answers[screen.request] = Http.response(<String, dynamic>{
        'message': 'Taken.',
        'errors': <String, dynamic>{
          key: <String>['Taken.'],
        },
      }, 422);
      await mount(tester, screen.view);

      await screen.act(tester);

      expect(find.text('Taken.'), findsOneWidget);
    });
  }

  group('confirming two-factor', () {
    for (final (String page, Widget view) in <(String, Widget)>[
      ('two-factor page', const MagicStarterTwoFactorView()),
      ('profile settings', const MagicStarterProfileSettingsView()),
    ]) {
      testWidgets('calls a code wrong only when the server does, on the '
          '$page', (tester) async {
        answers['POST /two-factor-authentication'] = Http.response(
          <String, dynamic>{
            'data': <String, dynamic>{
              'secret': 'JBSWY3DPEHPK3PXP',
              'recovery_codes': <String>['code-1'],
            },
          },
        );
        await mount(tester, view);
        await press(tester, 'profile.two_factor_enable');
        await tester.enterText(find.byType(EditableText).last, 'secret-123');
        await tap(tester, find.text('common.confirm'));

        for (final (MagicResponse answer, String sentence)
            in <(MagicResponse, String)>[
              (refusals.first.$2, 'Back at noon.'),
              (
                Http.response(<String, dynamic>{}, 429),
                'Too many attempts. Please wait a moment and try again.',
              ),
              (
                Http.failure(MagicNetworkFailure.connection),
                'profile.two_factor_confirm_failed',
              ),
              (
                Http.response(<String, dynamic>{
                  'message': 'Invalid code.',
                  'errors': <String, dynamic>{
                    'code': <String>['Invalid code.'],
                  },
                }, 422),
                'Invalid code.',
              ),
              (
                Http.response(<String, dynamic>{
                  'errors': <String, dynamic>{
                    'code': <String>['Two-factor has not been enabled.'],
                  },
                }, 422),
                'Two-factor has not been enabled.',
              ),
              (
                Http.response(<String, dynamic>{
                  'errors': <String, dynamic>{
                    'code': <String>[''],
                  },
                }, 422),
                'profile.two_factor.invalid_code',
              ),
            ]) {
          answers['POST /two-factor-authentication/confirm'] = answer;
          await tester.enterText(find.byType(EditableText).last, '123456');
          await tap(tester, find.text('common.confirm'));

          expectSpoken(sentence);
          if (sentence != 'profile.two_factor.invalid_code') {
            expect(find.text('profile.two_factor.invalid_code'), findsNothing);
          }
        }
      });
    }
  });

  testWidgets('an identity check announces a field error no page draws', (
    tester,
  ) async {
    answers['POST /two-factor-authentication'] = Http.response(
      <String, dynamic>{
        'message': 'Not from here.',
        'errors': <String, dynamic>{
          'device': <String>['Not from here.'],
        },
      },
      422,
    );
    await mount(tester, const MagicStarterTwoFactorView());

    await press(tester, 'profile.two_factor_enable');
    await tester.enterText(find.byType(EditableText).last, 'secret-123');
    await tester.tap(find.text('common.confirm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Not from here.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  for (final (String list, String row) in <(String, String)>[
    ('members', 'Grace Hopper'),
    ('invitations', 'alan@example.com'),
  ]) {
    testWidgets('$list that could not be refreshed stay, with the reason', (
      tester,
    ) async {
      await mount(tester, const MagicStarterTeamSettingsView());
      answers['GET /teams/1/$list'] = refusals.first.$2;

      await MagicStarterTeamController.instance.loadMembersAndInvitations();
      await tester.pumpAndSettle();

      expect(find.text(row), findsOneWidget);
      expect(find.text('Back at noon.'), findsOneWidget);
    });
  }

  /// Opens the selector on the first of two teams and taps the second.
  Future<void> switchTeam(
    WidgetTester tester, {
    Future<void> Function(Object? id)? onSwitch,
    Future<void> Function()? mountSelector,
  }) async {
    final List<MagicStarterTeam> teams = <MagicStarterTeam>[
      for (final (int id, String name) in <(int, String)>[
        (1, 'Acme'),
        (2, 'Beta'),
      ])
        MagicStarterTeam.fromMap(<String, dynamic>{
          'id': id,
          'name': name,
          'personal_team': false,
        }),
    ];
    MagicStarter.useTeamResolver(
      currentTeam: () => teams.first,
      allTeams: () => teams,
      onSwitch: onSwitch ?? (id) => MagicStarter.switchTeam('$id'),
    );
    await (mountSelector?.call() ?? mount(tester, const MSTeamSelector()));

    await tap(tester, find.text('A'));
    await tester.tap(find.text('Beta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('a refused team switch says why', (tester) async {
    answers['PUT /user/current-team'] = refusals.first.$2;

    await switchTeam(tester);

    expect(find.text('Back at noon.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('a host switch that fails borrows no older reason', (
    tester,
  ) async {
    MagicStarterTeamController.instance.setError('The name is taken.');

    await switchTeam(tester, onSwitch: (_) async => false);

    expect(find.text('The name is taken.'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('a switch that was never sent borrows no other reason', (
    tester,
  ) async {
    final controller = MagicStarterTeamController.instance;
    final Completer<MagicResponse> rename = Completer<MagicResponse>();
    Http.fake((_) => rename.future);
    final Future<bool> renaming = controller.doUpdate(name: 'Acme');
    controller.setError('The members could not be read.');

    await switchTeam(tester);

    expect(find.text('The members could not be read.'), findsNothing);
    rename.complete(Http.response(<String, dynamic>{}, 500));
    await renaming;
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  for (final bool long in <bool>[true, false]) {
    testWidgets('a refused switch is ${long ? 'no dialog' : 'still a toast'} '
        'on the next page', (tester) async {
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      final String reason = long ? 'word ' * 100 : 'Switched off.';
      Http.fake((_) => answer.future);
      await switchTeam(
        tester,
        mountSelector: () async {
          MagicRoute.group(
            layout: (child) => Scaffold(
              body: Column(
                children: [
                  const MSTeamSelector(),
                  Expanded(child: child),
                ],
              ),
            ),
            routes: () {
              MagicRoute.page('/first', () => const Text('first page'));
              MagicRoute.page('/next', () => const Text('next page'));
            },
          );
          MagicRouter.instance.setInitialLocation('/first');
          await tester.pumpWidget(
            MaterialApp.router(
              routerConfig: MagicRouter.instance.routerConfig,
              builder: (context, child) =>
                  WindTheme(data: WindThemeData(), child: child!),
            ),
          );
          await tester.pumpAndSettle();
        },
      );

      MagicRoute.to('/next');
      await tester.pumpAndSettle();
      answer.complete(
        Http.response(<String, dynamic>{
          'code': 'feature_switched_off',
          'message': reason,
        }, 503),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('next page'), findsOneWidget);
      expect(find.text(reason), long ? findsNothing : findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  testWidgets('a refusal of the session before is not announced to the next', (
    tester,
  ) async {
    final Completer<MagicResponse> answer = Completer<MagicResponse>();
    Http.fake((_) => answer.future);
    await switchTeam(tester);

    Auth.fake(user: MagicStarterAuthUser.fromMap(<String, dynamic>{'id': 9}));
    answer.complete(refusals.first.$2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Back at noon.'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
