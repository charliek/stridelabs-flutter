import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stridelabs_slauth/stridelabs_slauth.dart';

import 'support/fakes.dart';

const _exchange = TokenExchangeRequest(
  code: 'the-code',
  codeVerifier: 'the-verifier',
  redirectUri: 'slaudio://auth/callback',
);

/// [testConfig] (an audience) with the resource shape and an app name.
const _resourceConfig = SlauthConfig.withResource(
  baseUrl: 'https://auth.test',
  clientId: 'slaudio-mobile',
  resource: 'https://audio.stridelabs.ai/api',
  redirectUri: 'slaudio://auth/callback',
  postLogoutUri: 'slaudio://auth/logout',
  issuer: 'https://auth.test',
  appName: 'slaudio',
);

/// Both grants against a fresh [HydraTokenEndpoint] for [config]; the two
/// captured requests, exchange first.
Future<List<CapturedRequest>> _bothGrants(SlauthConfig config) async {
  final adapter = ScriptedAdapter(
    (_) => jsonBody({'access_token': 'a', 'refresh_token': 'r'}),
  );
  final endpoint = HydraTokenEndpoint(config: config, dio: dioWith(adapter));
  await endpoint.exchange(_exchange);
  await endpoint.refresh('the-refresh-token');
  return adapter.requests;
}

String? _userAgent(CapturedRequest r) => r.options.headers.entries
    .where((e) => e.key.toLowerCase() == 'user-agent')
    .map((e) => e.value as String?)
    .firstOrNull;

void main() {
  group('slauthUserAgent', () {
    test('names the package, its version and the app', () {
      expect(
        slauthUserAgent('tapper', isWeb: false),
        'stridelabs_slauth/$stridelabsSlauthVersion (tapper)',
      );
    });

    test('null without an app name, or a blank one', () {
      expect(slauthUserAgent(null, isWeb: false), isNull);
      expect(slauthUserAgent('  ', isWeb: false), isNull);
    });

    test('null on the web, where the browser owns the header', () {
      expect(slauthUserAgent('tapper', isWeb: true), isNull);
    });

    test('defaults to not-web under flutter test (the VM)', () {
      expect(slauthUserAgent('tapper'), isNotNull);
    });

    for (final bad in ['a\r\nX-Evil: 1', 'a(b', 'a)b', r'a\b', 'é']) {
      test('an app name that cannot sit in a comment (${bad.codeUnits}) is '
          'an ArgumentError, on the web too', () {
        expect(() => slauthUserAgent(bad, isWeb: false), throwsArgumentError);
        expect(() => slauthUserAgent(bad, isWeb: true), throwsArgumentError);
      });
    }

    test('stridelabsSlauthVersion is pubspec.yaml\'s version', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version:\s*(\S+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1);
      expect(stridelabsSlauthVersion, version);
    });
  });

  group('HydraTokenEndpoint', () {
    test('with an app name, both grants send the User-Agent', () async {
      final requests = await _bothGrants(_resourceConfig);
      expect(requests, hasLength(2));
      for (final r in requests) {
        expect(
          _userAgent(r),
          'stridelabs_slauth/$stridelabsSlauthVersion (slaudio)',
        );
      }
    });

    test('without an app name, no User-Agent of its own', () async {
      for (final r in await _bothGrants(testConfig)) {
        expect(_userAgent(r), isNull);
      }
    });

    test('an app name that cannot be sent fails at construction', () {
      expect(
        () => HydraTokenEndpoint(
          config: const SlauthConfig(
            baseUrl: 'https://auth.test',
            clientId: 'slaudio-mobile',
            audience: 'slaudio',
            redirectUri: 'slaudio://auth/callback',
            postLogoutUri: 'slaudio://auth/logout',
            appName: 'bad\nname',
          ),
          dio: Dio(),
        ),
        throwsArgumentError,
      );
    });

    test('token form keys and bodies are unchanged by resource, issuer and '
        'app name: neither audience nor resource is sent', () async {
      final before = await _bothGrants(testConfig);
      final after = await _bothGrants(_resourceConfig);
      for (var i = 0; i < 2; i++) {
        final a = before[i].options.data as Map;
        final b = after[i].options.data as Map;
        expect(b.keys.toList(), a.keys.toList());
        expect(b, a);
        expect(after[i].body, before[i].body);
        expect(after[i].body, isNot(contains('resource')));
        expect(after[i].body, isNot(contains('audience')));
        expect(after[i].options.contentType, before[i].options.contentType);
      }
      expect((after[0].options.data as Map).keys.toList(), [
        'grant_type',
        'code',
        'redirect_uri',
        'client_id',
        'code_verifier',
      ]);
      expect((after[1].options.data as Map).keys.toList(), [
        'grant_type',
        'refresh_token',
        'client_id',
      ]);
    });
  });
}
