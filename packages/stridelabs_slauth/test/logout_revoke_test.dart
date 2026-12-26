import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stridelabs_slauth/stridelabs_slauth.dart';

import 'support/fakes.dart';

/// A service on [endpoint] with a [RecordingStore]; [forced] counts
/// onForceLogout calls.
class _Rig {
  _Rig({FakeEndpoint? endpoint})
    : endpoint = endpoint ?? FakeRevokingEndpoint() {
    svc = AuthService.withEndpoint(endpoint: this.endpoint, store: store)
      ..onForceLogout = () => forced++;
  }

  final FakeEndpoint endpoint;
  final store = RecordingStore();
  late final AuthService svc;
  var forced = 0;

  FakeRevokingEndpoint get revoking => endpoint as FakeRevokingEndpoint;

  void expectSignedOut() {
    expect(svc.isAuthenticated, isFalse);
    expect(svc.hasRefreshToken, isFalse);
    expect(svc.idToken, isNull);
    expect(store.data, isEmpty);
  }
}

void main() {
  group('logout revokes the refresh token', () {
    test('once, before the stored copy goes', () async {
      final rig = _Rig();
      await seedSession(rig.svc, rig.store);
      String? storedAtRevoke;
      List<String>? opsAtRevoke;
      rig.revoking.onRevoke = (_) async {
        storedAtRevoke = rig.store.data[kRefresh];
        opsAtRevoke = [...rig.store.ops];
      };

      await rig.svc.logout();

      expect(rig.revoking.revokes, ['r0']);
      expect(storedAtRevoke, 'r0');
      expect(opsAtRevoke, isEmpty, reason: 'no store write or delete yet');
      rig.expectSignedOut();
      expect(rig.forced, 1);
    });

    test('the current one, after a rotation', () async {
      final rig = _Rig();
      await seedSession(rig.svc, rig.store);
      rig.endpoint.onRefresh = (_) async => tokens(
        'a1',
        refresh: const RefreshTokenPresent('r1'),
        expiresAt: inOneDay(),
      );
      expect(await rig.svc.refreshSession(), RefreshOutcome.refreshed);

      await rig.svc.logout();

      expect(rig.revoking.revokes, ['r1']);
    });

    test('with a refresh in flight: its answer is discarded', () async {
      final rig = _Rig();
      await seedSession(rig.svc, rig.store);
      final gate = Completer<TokenResponse>();
      rig.endpoint.onRefresh = (_) => gate.future;

      final outcome = rig.svc.refreshSession();
      await rig.svc.logout();
      gate.complete(
        tokens(
          'a1',
          refresh: const RefreshTokenPresent('r1'),
          expiresAt: inOneDay(),
        ),
      );

      expect(await outcome, RefreshOutcome.discarded);
      expect(rig.revoking.revokes, ['r0']);
      rig.expectSignedOut();
    });
  });

  group('logout makes no revoke call', () {
    test('without a refresh token', () async {
      final rig = _Rig();
      await rig.svc.storeTokens({'access_token': 'a0', 'expires_in': 900});
      expect(rig.svc.isAuthenticated, isTrue);

      await rig.svc.logout();

      expect(rig.revoking.revokes, isEmpty);
      rig.expectSignedOut();
    });

    test('a second time', () async {
      final rig = _Rig();
      await seedSession(rig.svc, rig.store);
      await Future.wait([rig.svc.logout(), rig.svc.logout()]);
      await rig.svc.logout();
      expect(rig.revoking.revokes, hasLength(1));
    });

    test('for an endpoint that is no TokenRevoker', () async {
      final rig = _Rig(endpoint: FakeEndpoint());
      await seedSession(rig.svc, rig.store);
      await rig.svc.logout();
      rig.expectSignedOut();
      expect(rig.forced, 1);
    });
  });

  group('a revoke that does not work still signs out', () {
    test('it throws', () async {
      final rig = _Rig();
      await seedSession(rig.svc, rig.store);
      rig.revoking.onRevoke = (_) async => throw StateError('no');
      await rig.svc.logout();
      expect(rig.revoking.revokes, ['r0']);
      rig.expectSignedOut();
      expect(rig.forced, 1);
    });

    // Fake time, and only microtasks run: any wait at all, however short, shows.
    test('it hangs: logout does not wait, and a late failure goes '
        'nowhere', () {
      fakeAsync((async) {
        final rig = _Rig();
        unawaited(seedSession(rig.svc, rig.store));
        async.flushMicrotasks();
        final gate = Completer<void>();
        rig.revoking.onRevoke = (_) => gate.future;

        var done = false;
        unawaited(rig.svc.logout().then((_) => done = true));
        async.flushMicrotasks();
        expect(done, isTrue);
        expect(rig.revoking.revokes, ['r0']);
        rig.expectSignedOut();
        expect(rig.forced, 1);

        gate.completeError(StateError('late'));
        async.flushMicrotasks();
      });
    });

    test('it hangs after a dead grant: the refresh answers, and a new sign-in '
        'stands', () {
      fakeAsync((async) {
        final rig = _Rig();
        unawaited(seedSession(rig.svc, rig.store));
        async.flushMicrotasks();
        rig.endpoint.onRefresh = (_) async =>
            throw const AuthUnauthorized(statusCode: 400);
        final gate = Completer<void>();
        rig.revoking.onRevoke = (_) => gate.future;

        RefreshOutcome? outcome;
        unawaited(rig.svc.refreshSession().then((o) => outcome = o));
        async.flushMicrotasks();
        expect(outcome, RefreshOutcome.unauthorized);

        unawaited(
          rig.svc.storeTokens({
            'access_token': 'a1',
            'refresh_token': 'r1',
            'expires_in': 900,
          }),
        );
        async.flushMicrotasks();
        gate.complete();
        async.flushMicrotasks();

        expect(rig.svc.accessToken, 'a1');
        expect(rig.store.data[kRefresh], 'r1');
        expect(rig.revoking.revokes, ['r0']);
        rig.svc.dispose();
      });
    });
  });

  group("slauth's /oauth2/revoke", () {
    Future<(AuthService, RecordingStore)> signedIn(
      ScriptedAdapter adapter, {
      SlauthConfig config = testConfig,
    }) async {
      final store = RecordingStore();
      final svc = AuthService(
        config: config,
        store: store,
        dio: dioWith(adapter),
      );
      await seedSession(svc, store);
      return (svc, store);
    }

    test("the request: a public client's RFC 7009 form", () async {
      final adapter = ScriptedAdapter((_) => ResponseBody.fromString('', 200));
      final (svc, store) = await signedIn(
        adapter,
        config: SlauthConfig(
          baseUrl: testConfig.baseUrl,
          clientId: testConfig.clientId,
          audience: testConfig.audience,
          redirectUri: testConfig.redirectUri,
          postLogoutUri: testConfig.postLogoutUri,
          appName: 'slaudio',
        ),
      );

      await svc.logout();
      await pumpEventQueue();

      final request = adapter.requests.single;
      expect(request.options.method, 'POST');
      expect(
        request.options.uri,
        Uri.parse('${testConfig.baseUrl}/oauth2/revoke'),
      );
      expect(
        request.options.contentType,
        startsWith(Headers.formUrlEncodedContentType),
      );
      expect(
        request.options.headers['User-Agent'],
        'stridelabs_slauth/$stridelabsSlauthVersion (slaudio)',
      );
      expect(Uri.splitQueryString(request.body), {
        'token': 'r0',
        'token_type_hint': 'refresh_token',
        'client_id': 'slaudio-mobile',
      });
      expect(store.data, isEmpty);
    });

    final failures = <String, ResponseBody Function(RequestOptions)>{
      '400': (_) => jsonBody({'error': 'unauthorized_client'}, 400),
      '401': (_) => jsonBody({'error': 'invalid_client'}, 401),
      '404': (_) => rawBody('<p>no</p>', 404, contentType: 'text/html'),
      '500': (_) => rawBody('not json', 500),
      '503': (_) => jsonBody({'error': 'server_error'}, 503),
      'offline': (_) => throw const SocketException('offline'),
    };
    for (final MapEntry(key: name, value: responder) in failures.entries) {
      test('$name: revoke() throws, logout() does not', () async {
        await expectLater(
          HydraTokenEndpoint(
            config: testConfig,
            dio: dioWith(ScriptedAdapter(responder)),
          ).revoke('r0'),
          throwsA(isA<AuthEndpointException>()),
        );

        final adapter = ScriptedAdapter(responder);
        final (svc, store) = await signedIn(adapter);
        await svc.logout();
        await pumpEventQueue();
        expect(adapter.requests, hasLength(1));
        expect(svc.isAuthenticated, isFalse);
        expect(store.data, isEmpty);
      });
    }

    test('a dead grant signs out, and its token is revoked too', () async {
      final adapter = ScriptedAdapter(
        (o) => o.uri.path == '/oauth2/token'
            ? jsonBody({'error': 'invalid_grant'}, 400)
            : ResponseBody.fromString('', 200),
      );
      final (svc, store) = await signedIn(adapter);

      expect(await svc.refreshSession(), RefreshOutcome.unauthorized);
      await pumpEventQueue();

      expect(adapter.requests.map((r) => r.options.uri.path), [
        '/oauth2/token',
        '/oauth2/revoke',
      ]);
      expect(store.data, isEmpty);
    });
  });
}
