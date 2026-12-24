import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Real sockets to a loopback server, so the headers are read off the wire and
/// a 503 travels through the driver's own interceptor chain.
void main() {
  // Booting the starter needs the binding, and the binding answers every
  // HttpClient with a canned 400.
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late HttpServer api;
  late List<HttpHeaders> received;
  late int status;
  late Map<String, dynamic> body;
  late DioNetworkDriver facade;

  void installed(String build) => PackageInfo.setMockInitialValues(
    appName: 'Example',
    packageName: 'com.example.app',
    version: '1.4.0',
    buildNumber: build,
    buildSignature: '',
  );

  Future<void> boot() async {
    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
    // The build is read without holding up the boot.
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    EventDispatcher.instance.clear();
    MagicStarterAppBuild.resetForTesting();
    Log.fake();
    Auth.fake();
    Vault.fake();
    Cache.fake();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    installed('212');
    Config.set('magic_starter.features.client_context_headers', true);

    received = <HttpHeaders>[];
    status = 200;
    body = <String, dynamic>{};
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      received.add(request.headers);
      await utf8.decoder.bind(request).join();
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
    facade = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
    );
    Magic.singleton('network', () => facade);
  });

  tearDown(() async {
    await api.close(force: true);
    MagicStarterRemoteConfig.resetForTesting();
    MagicStarterAppBuild.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
    MagicPlatform.debugTvOSOverride = null;
    Cache.unfake();
    Vault.unfake();
    Auth.unfake();
    Log.unfake();
    EventDispatcher.instance.clear();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  String? platform(HttpHeaders headers) => headers.value('x-client-platform');
  String? build(HttpHeaders headers) => headers.value('x-client-build');

  group('the client headers', () {
    test('every request carries the platform and the build', () async {
      await boot();

      await Http.get('/anything');
      await Http.post('/anything', data: <String, dynamic>{'a': 1});

      expect(received, hasLength(2));
      for (final HttpHeaders headers in received) {
        // The server ignores a header that was sent more than once.
        expect(headers['x-client-platform'], <String>['ios']);
        expect(headers['x-client-build'], <String>['212']);
      }
    });

    test('Android and the web name themselves', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await boot();
      await Http.get('/anything');

      MagicStarterAppBuild.debugIsWebOverride = true;
      await Http.get('/anything');

      expect(received.map(platform), <String>['android', 'web']);
    });

    test('a platform the server does not know is left out', () async {
      await boot();

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await Http.get('/anything');
      // It reports as iOS and is no iOS client.
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      MagicPlatform.debugTvOSOverride = true;
      await Http.get('/anything');

      expect(received.map(platform), <String?>[null, null]);
      expect(received.map(build), <String>['212', '212']);
    });

    for (final String invalid in <String>[
      '',
      '0',
      '-1',
      '007',
      '1.4.0',
      '12a',
      '2147483648',
      '99999999999999999999',
    ]) {
      test('a build of "$invalid" is left out', () async {
        installed(invalid);
        await boot();

        await Http.get('/anything');

        expect(build(received.single), isNull);
        expect(platform(received.single), 'ios');
      });
    }

    test('the largest build the server takes is sent', () async {
      installed('2147483647');
      await boot();

      await Http.get('/anything');

      expect(build(received.single), '2147483647');
    });

    test('a build that is not known yet is left out', () async {
      final provider = MagicStarterServiceProvider(MagicApp.instance);
      provider.register();
      await provider.boot();
      MagicStarterAppBuild.resetForTesting();

      await Http.get('/anything');

      expect(build(received.single), isNull);
    });

    test('a second boot sends each header once', () async {
      await boot();
      await boot();

      await Http.get('/anything');

      expect(received.single['x-client-build'], <String>['212']);
    });

    test('with the feature off, neither is sent', () async {
      Config.set('magic_starter.features.client_context_headers', false);
      await boot();

      await Http.get('/anything');

      expect(platform(received.single), isNull);
      expect(build(received.single), isNull);
    });

    test(
      'an app whose config does not name the feature sends neither',
      () async {
        Config.set('magic_starter.features', <String, dynamic>{});
        await boot();

        await Http.get('/anything');

        expect(platform(received.single), isNull);
        expect(build(received.single), isNull);
      },
    );

    test('a host that binds no network driver still boots', () async {
      MagicApp.reset();
      Log.fake();
      Auth.fake();
      Vault.fake();

      await boot();
    });
  });

  group('a 503 of any route', () {
    /// Boots with the switches on and everything answered as on.
    Future<MagicStarterRemoteConfig> bootReader() async {
      Config.set('magic_starter.features.remote_config', true);
      body = <String, dynamic>{'switches': <Object>[]};
      final MagicStarterRemoteConfig config = MagicStarterRemoteConfig.instance;
      await boot();
      while (received.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));

      return config;
    }

    test('that names a switch marks it off, tells the listeners and reaches '
        'the caller unchanged', () async {
      final MagicStarterRemoteConfig config = await bootReader();
      int told = 0;
      config.addListener(() => told++);
      status = 503;
      body = <String, dynamic>{
        'code': 'feature_switched_off',
        'switch': 'photo_upload',
        'message': 'Back in an hour.',
      };

      final MagicResponse response = await Http.post('/photos');

      expect(response.statusCode, 503);
      expect(response.data, body);
      expect(config.isOff('photo_upload'), isTrue);
      expect(config.off('photo_upload')?.message, 'Back in an hour.');
      expect(told, 1);

      await Http.post('/photos');
      expect(told, 1, reason: 'the same refusal changes nothing');
    });

    test('of another code marks nothing', () async {
      final MagicStarterRemoteConfig config = await bootReader();
      int told = 0;
      config.addListener(() => told++);
      status = 503;
      body = <String, dynamic>{'code': 'maintenance', 'switch': 'photo_upload'};

      final MagicResponse response = await Http.get('/photos');

      expect(response.data, body);
      expect(config.isOff('photo_upload'), isFalse);
      expect(told, 0);
    });

    test('that names no switch marks nothing', () async {
      final MagicStarterRemoteConfig config = await bootReader();
      int told = 0;
      config.addListener(() => told++);
      status = 503;
      body = <String, dynamic>{'code': 'feature_switched_off'};

      expect((await Http.get('/photos')).statusCode, 503);
      expect(told, 0);
    });

    test('of another status marks nothing', () async {
      final MagicStarterRemoteConfig config = await bootReader();
      status = 422;
      body = <String, dynamic>{
        'code': 'feature_switched_off',
        'switch': 'photo_upload',
      };

      await Http.get('/photos');

      expect(config.isOff('photo_upload'), isFalse);
    });

    test('the switches are read with the headers they are judged by', () async {
      await bootReader();

      expect(platform(received.first), 'ios');
      expect(build(received.first), '212');
    });
  });
}
