import 'package:flutter_test/flutter_test.dart';
import 'package:stridelabs_slauth/stridelabs_slauth.dart';

/// The query 0.5.0 built for an audience, key order included.
const _audienceQuery = {
  'response_type': 'code',
  'client_id': 'tapper',
  'redirect_uri': 'tapper://auth/callback',
  'scope': 'openid offline_access email profile',
  'state': 'st',
  'code_challenge': 'chal',
  'code_challenge_method': 'S256',
  'audience': 'tapper',
};

const _resource = 'https://tapper.stridelabs.ai/api';

const _resourceConfig = SlauthConfig.withResource(
  baseUrl: 'https://auth.test',
  clientId: 'tapper',
  resource: _resource,
  redirectUri: 'tapper://auth/callback',
  postLogoutUri: 'tapper://auth/logout',
);

void main() {
  group('an existing (0.5.0) caller compiles and behaves unchanged', () {
    // Written exactly as tapper's and slaudio's login screens call it today:
    // `audience:` and no `resource:`.
    test('buildAuthorizeUrl with audience builds 0.5.0\'s URL', () {
      final url = buildAuthorizeUrl(
        slauthBaseUrl: 'https://auth.test',
        clientId: 'tapper',
        redirectUri: 'tapper://auth/callback',
        codeChallenge: 'chal',
        state: 'st',
        audience: 'tapper',
      );
      expect(url.scheme, 'https');
      expect(url.host, 'auth.test');
      expect(url.path, '/oauth2/auth');
      expect(url.queryParameters.keys.toList(), _audienceQuery.keys.toList());
      expect(url.queryParameters, _audienceQuery);
      expect(url.queryParameters, isNot(contains('resource')));
    });

    test('SlauthConfig(audience:) reads and builds as before', () {
      const config = SlauthConfig(
        baseUrl: 'https://auth.test',
        clientId: 'tapper',
        audience: 'tapper',
        redirectUri: 'tapper://auth/callback',
        postLogoutUri: 'tapper://auth/logout',
      );
      // Read as a non-null String, as slaudio does (`config.audience`).
      final String audience = config.audience;
      expect(audience, 'tapper');
      expect(config.resource, isNull);
      expect(config.issuer, isNull);
      expect(config.requireIssuer, isFalse);
      expect(config.appName, isNull);
      final url = config.authorizeUrl(codeChallenge: 'chal', state: 'st');
      expect(url.queryParameters.keys.toList(), _audienceQuery.keys.toList());
      expect(url.queryParameters, _audienceQuery);
    });
  });

  group('resource in place of audience', () {
    test('buildAuthorizeUrl with resource carries resource and no '
        'audience', () {
      final url = buildAuthorizeUrl(
        slauthBaseUrl: 'https://auth.test',
        clientId: 'tapper',
        redirectUri: 'tapper://auth/callback',
        codeChallenge: 'chal',
        state: 'st',
        resource: _resource,
      );
      expect(url.queryParameters, {
        ...Map.of(_audienceQuery)..remove('audience'),
        'resource': _resource,
      });
      expect(url.queryParameters, isNot(contains('audience')));
      // Percent-encoded on the wire, as RFC 8707 asks of a query value.
      expect(
        url.query,
        contains('resource=https%3A%2F%2Ftapper.stridelabs.ai'),
      );
    });

    test('SlauthConfig.withResource: authorizeUrl carries resource, no '
        'audience; audience reads as empty', () {
      expect(_resourceConfig.resource, _resource);
      expect(_resourceConfig.audience, '');
      final url = _resourceConfig.authorizeUrl(
        codeChallenge: 'chal',
        state: 'st',
      );
      expect(url.queryParameters['resource'], _resource);
      expect(url.queryParameters, isNot(contains('audience')));
      expect(
        url,
        buildAuthorizeUrl(
          slauthBaseUrl: 'https://auth.test',
          clientId: 'tapper',
          redirectUri: 'tapper://auth/callback',
          codeChallenge: 'chal',
          state: 'st',
          resource: _resource,
        ),
      );
    });

    test('both or neither of audience and resource is an ArgumentError', () {
      Uri build({String? audience, String? resource}) => buildAuthorizeUrl(
        slauthBaseUrl: 'https://auth.test',
        clientId: 'tapper',
        redirectUri: 'tapper://auth/callback',
        codeChallenge: 'chal',
        state: 'st',
        audience: audience,
        resource: resource,
      );
      expect(build, throwsArgumentError);
      expect(
        () => build(audience: 'tapper', resource: _resource),
        throwsArgumentError,
      );
    });

    test('a withResource config\'s empty audience, passed on by an app that '
        'kept `audience: config.audience`, is an ArgumentError, not '
        '`audience=`', () {
      expect(
        () => buildAuthorizeUrl(
          slauthBaseUrl: 'https://auth.test',
          clientId: 'tapper',
          redirectUri: 'tapper://auth/callback',
          codeChallenge: 'chal',
          state: 'st',
          audience: _resourceConfig.audience,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('resource: config.resource'),
          ),
        ),
      );
    });

    for (final bad in ['tapper', '/api', 'https://tapper.test/api#frag']) {
      test('a resource that is not an absolute URI without a fragment '
          '("$bad") is an ArgumentError', () {
        expect(
          () => buildAuthorizeUrl(
            slauthBaseUrl: 'https://auth.test',
            clientId: 'tapper',
            redirectUri: 'tapper://auth/callback',
            codeChallenge: 'chal',
            state: 'st',
            resource: bad,
          ),
          throwsArgumentError,
        );
      });
    }
  });
}
