import 'package:flutter_test/flutter_test.dart';
import 'package:stridelabs_slauth/stridelabs_slauth.dart';

const _redirect = 'tapper://auth/callback';
const _state = 'the-state';
const _issuer = 'https://auth.stridelabs.ai';

/// A callback on [_redirect] with [query] (already encoded).
Uri _cb(String query) => Uri.parse('$_redirect?$query');

AuthorizationCallback _parse(
  Uri callback, {
  String? issuer,
  bool requireIssuer = false,
  String redirectUri = _redirect,
}) => parseAuthorizationCallback(
  callback,
  redirectUri: redirectUri,
  state: _state,
  issuer: issuer,
  requireIssuer: requireIssuer,
);

Matcher _code(String code) =>
    isA<AuthorizationCallbackCode>().having((c) => c.code, 'code', code);

Matcher _error(String error) =>
    isA<AuthorizationCallbackError>().having((e) => e.error, 'error', error);

Matcher _invalid(AuthorizationCallbackProblem problem) =>
    isA<AuthorizationCallbackInvalid>().having(
      (i) => i.problem,
      'problem',
      problem,
    );

final _encodedIssuer = Uri.encodeQueryComponent(_issuer);

/// The two kinds of authorization response, each without `iss`.
final _answers = {
  'success': ('code=the-code&state=$_state', _code('the-code')),
  'error': ('error=access_denied&state=$_state', _error('access_denied')),
};

void main() {
  group('iss (RFC 9207), on success and error answers alike', () {
    for (final MapEntry(key: kind, value: (query, accepted))
        in _answers.entries) {
      group('a $kind answer', () {
        test('iss absent, issuer configured, not required: accepted', () {
          expect(_parse(_cb(query), issuer: _issuer), accepted);
        });

        test('iss equal to the issuer: accepted', () {
          expect(
            _parse(_cb('$query&iss=$_encodedIssuer'), issuer: _issuer),
            accepted,
          );
          expect(
            _parse(
              _cb('$query&iss=$_encodedIssuer'),
              issuer: _issuer,
              requireIssuer: true,
            ),
            accepted,
          );
        });

        for (final other in [
          'https://evil.example',
          '$_issuer/', // a simple string comparison: no normalization
          'https://AUTH.stridelabs.ai',
          '',
        ]) {
          test('iss different from the issuer ("$other"): issuerMismatch, '
              'whatever the flag', () {
            final cb = _cb('$query&iss=${Uri.encodeQueryComponent(other)}');
            for (final requireIssuer in [false, true]) {
              expect(
                _parse(cb, issuer: _issuer, requireIssuer: requireIssuer),
                _invalid(AuthorizationCallbackProblem.issuerMismatch),
              );
            }
          });
        }

        test('iss required and absent: issuerMissing', () {
          expect(
            _parse(_cb(query), issuer: _issuer, requireIssuer: true),
            _invalid(AuthorizationCallbackProblem.issuerMissing),
          );
        });

        test('no issuer configured (a non-slauth provider): iss is not '
            'looked at', () {
          expect(_parse(_cb(query)), accepted);
          expect(_parse(_cb('$query&iss=$_encodedIssuer')), accepted);
          expect(
            _parse(_cb('$query&iss=https%3A%2F%2Fevil.example')),
            accepted,
          );
        });

        test('iss twice: malformed, even when both equal the issuer', () {
          expect(
            _parse(
              _cb('$query&iss=$_encodedIssuer&iss=$_encodedIssuer'),
              issuer: _issuer,
            ),
            _invalid(AuthorizationCallbackProblem.malformed),
          );
        });

        test('a wrong state is refused before the issuer is looked at', () {
          final wrong = query.replaceFirst(_state, 'other-state');
          for (final iss in [_encodedIssuer, 'https%3A%2F%2Fevil.example']) {
            expect(
              _parse(_cb('$wrong&iss=$iss'), issuer: _issuer),
              _invalid(AuthorizationCallbackProblem.stateMismatch),
            );
          }
          expect(
            _parse(_cb(wrong), issuer: _issuer, requireIssuer: true),
            _invalid(AuthorizationCallbackProblem.stateMismatch),
          );
        });

        test('no issuer configured: a repeated iss changes nothing either', () {
          expect(_parse(_cb('$query&iss=a&iss=b')), accepted);
        });

        test('an encoded name that decodes to iss is iss', () {
          expect(
            _parse(
              _cb('$query&%69ss=https%3A%2F%2Fevil.example'),
              issuer: _issuer,
            ),
            _invalid(AuthorizationCallbackProblem.issuerMismatch),
          );
          expect(
            _parse(_cb('$query&iss=$_encodedIssuer&%69ss='), issuer: _issuer),
            _invalid(AuthorizationCallbackProblem.malformed),
          );
        });

        test('a fragment cannot supply iss', () {
          expect(
            _parse(
              Uri.parse('$_redirect?$query#iss=$_encodedIssuer'),
              issuer: _issuer,
              requireIssuer: true,
            ),
            _invalid(AuthorizationCallbackProblem.issuerMissing),
          );
        });
      });
    }

    test('requireIssuer without an issuer is an ArgumentError', () {
      expect(
        () => _parse(_cb(_answers['success']!.$1), requireIssuer: true),
        throwsArgumentError,
      );
    });
  });

  group('destination', () {
    for (final (name, url) in [
      ('another scheme', 'other://auth/callback?code=c&state=$_state'),
      ('another host', 'tapper://evil/callback?code=c&state=$_state'),
      ('another path', 'tapper://auth/callback2?code=c&state=$_state'),
      ('a port', 'tapper://auth:1/callback?code=c&state=$_state'),
      ('user info', 'tapper://user@auth/callback?code=c&state=$_state'),
    ]) {
      test('$name: wrongRedirect', () {
        expect(
          _parse(Uri.parse(url)),
          _invalid(AuthorizationCallbackProblem.wrongRedirect),
        );
      });
    }

    test('an https redirect (an App Link) is matched on its own', () {
      const appLink = 'https://tapper.stridelabs.ai/app/callback';
      expect(
        _parse(
          Uri.parse('$appLink?code=c&state=$_state'),
          redirectUri: appLink,
        ),
        _code('c'),
      );
      expect(
        _parse(Uri.parse('$appLink?code=c&state=$_state')),
        _invalid(AuthorizationCallbackProblem.wrongRedirect),
      );
    });
  });

  group('state, error and code', () {
    test('state missing or different: stateMismatch', () {
      for (final q in [
        'code=c',
        'code=c&state=x',
        'code=c&state=',
        'error=access_denied',
      ]) {
        expect(
          _parse(_cb(q)),
          _invalid(AuthorizationCallbackProblem.stateMismatch),
        );
      }
    });

    for (final (name, query) in [
      ('state', 'code=c&state=$_state&state=$_state'),
      ('code', 'code=c&code=c&state=$_state'),
      ('code (one empty)', 'code=c&code=&state=$_state'),
      ('error', 'error=e&error=e&state=$_state'),
    ]) {
      test('$name twice: malformed, even with equal values', () {
        expect(
          _parse(_cb(query)),
          _invalid(AuthorizationCallbackProblem.malformed),
        );
      });
    }

    test('a query that does not decode: malformed', () {
      expect(
        _parse(_cb('code=%E0%A4&state=$_state')),
        _invalid(AuthorizationCallbackProblem.malformed),
      );
    });

    test('an empty error is still an error answer', () {
      expect(_parse(_cb('error=&state=$_state')), _error(''));
    });

    test('a code beside an error, an empty code, or none: noCode', () {
      for (final q in [
        'code=c&error=access_denied&state=$_state',
        'code=&state=$_state',
        'state=$_state',
      ]) {
        expect(_parse(_cb(q)), _invalid(AuthorizationCallbackProblem.noCode));
      }
    });

    test('a form-encoded code is decoded', () {
      expect(_parse(_cb('code=a%2Bb+c&state=$_state')), _code('a+b c'));
    });
  });

  group('what may be printed', () {
    test('the code result redacts the code', () {
      expect(
        '${const AuthorizationCallbackCode('SECRET')}',
        isNot(contains('SECRET')),
      );
    });

    test('loggableError repeats only a registered error code', () {
      expect(
        const AuthorizationCallbackError('access_denied').loggableError,
        'access_denied',
      );
      expect(
        const AuthorizationCallbackError('<script>').loggableError,
        '<unrecognized>',
      );
      expect(
        '${const AuthorizationCallbackError('<script>')}',
        isNot(contains('script')),
      );
    });
  });

  group('SlauthConfig.parseCallback', () {
    const config = SlauthConfig.withResource(
      baseUrl: _issuer,
      clientId: 'tapper',
      resource: 'https://tapper.stridelabs.ai/api',
      redirectUri: _redirect,
      postLogoutUri: 'tapper://auth/logout',
      issuer: _issuer,
      requireIssuer: true,
    );

    test('uses the config\'s issuer, flag and redirect', () {
      expect(
        config.parseCallback(
          _cb('code=c&state=$_state&iss=$_encodedIssuer'),
          state: _state,
        ),
        _code('c'),
      );
      expect(
        config.parseCallback(_cb('code=c&state=$_state'), state: _state),
        _invalid(AuthorizationCallbackProblem.issuerMissing),
      );
      expect(
        config.parseCallback(
          _cb('code=c&state=$_state&iss=https%3A%2F%2Fevil.example'),
          state: _state,
        ),
        _invalid(AuthorizationCallbackProblem.issuerMismatch),
      );
    });

    test('takes the redirect this attempt used', () {
      const appLink = 'https://tapper.stridelabs.ai/app/callback';
      final cb = Uri.parse('$appLink?code=c&state=$_state&iss=$_encodedIssuer');
      expect(
        config.parseCallback(cb, state: _state),
        _invalid(AuthorizationCallbackProblem.wrongRedirect),
      );
      expect(
        config.parseCallback(cb, state: _state, redirectUri: appLink),
        _code('c'),
      );
    });

    test('an audience config without an issuer leaves iss alone', () {
      const plain = SlauthConfig(
        baseUrl: _issuer,
        clientId: 'tapper',
        audience: 'tapper',
        redirectUri: _redirect,
        postLogoutUri: 'tapper://auth/logout',
      );
      expect(
        plain.parseCallback(
          _cb('code=c&state=$_state&iss=https%3A%2F%2Fevil.example'),
          state: _state,
        ),
        _code('c'),
      );
    });
  });
}
