/// Checking the authorization response: the redirect callback a sign-in
/// returns through.
///
/// This file deliberately imports nothing (no `package:flutter/*`), so it stays
/// usable from a plain `dart run` tool alongside `HeadlessLogin`.
library;

/// What [parseAuthorizationCallback] decided about one callback.
sealed class AuthorizationCallback {
  const AuthorizationCallback();
}

/// The callback passed every check and carries one authorization code, to be
/// exchanged at the token endpoint. [toString] is redacted.
final class AuthorizationCallbackCode extends AuthorizationCallback {
  const AuthorizationCallbackCode(this.code);

  final String code;

  @override
  String toString() => 'AuthorizationCallbackCode(<redacted>)';
}

/// The authorization server answered with an OAuth2 error response
/// (RFC 6749 §4.1.2.1), and the callback passed the destination, `state` and
/// `iss` checks, so the answer is from the server this attempt went to.
///
/// [error] is the response's `error` value as received: it came through the
/// browser, so show or log [loggableError] rather than [error] itself. The
/// response's `error_description` is never kept (server-controlled text).
final class AuthorizationCallbackError extends AuthorizationCallback {
  const AuthorizationCallbackError(this.error);

  final String error;

  /// [error] when it is a registered OAuth2 / OIDC authorization error code
  /// (`access_denied`, `login_required`, ...), else `<unrecognized>`.
  String get loggableError =>
      registeredAuthorizationErrors.contains(error) ? error : '<unrecognized>';

  @override
  String toString() => 'AuthorizationCallbackError($loggableError)';
}

/// The callback was refused: it is not an answer to this attempt that can be
/// trusted. Nothing in it may be used, an `error` included.
final class AuthorizationCallbackInvalid extends AuthorizationCallback {
  const AuthorizationCallbackInvalid(this.problem);

  final AuthorizationCallbackProblem problem;

  @override
  String toString() => 'AuthorizationCallbackInvalid(${problem.name})';
}

/// Why [parseAuthorizationCallback] refused a callback, in the order the checks
/// run.
enum AuthorizationCallbackProblem {
  /// The callback's scheme, user info, host, port or path is not the redirect
  /// URI's.
  wrongRedirect,

  /// `state`, `code` or `error` (and `iss`, when an issuer is configured)
  /// appears more than once, or the query does not decode.
  malformed,

  /// `state` is missing or is not this attempt's.
  stateMismatch,

  /// `iss` is present and is not the configured issuer (RFC 9207 §2.4): the
  /// answer may be from another authorization server (a mix-up attack).
  issuerMismatch,

  /// `iss` is absent and the issuer is required.
  issuerMissing,

  /// Neither an error response nor exactly one non-empty `code`: no `code`, an
  /// empty one, or a `code` beside an `error`.
  noCode,
}

/// OAuth2 (RFC 6749 §4.1.2.1) and OIDC Core (§3.1.2.6) authorization error
/// codes: the only `error` values safe to repeat in a log or message.
const Set<String> registeredAuthorizationErrors = {
  'invalid_request',
  'unauthorized_client',
  'access_denied',
  'unsupported_response_type',
  'invalid_scope',
  'server_error',
  'temporarily_unavailable',
  'interaction_required',
  'login_required',
  'account_selection_required',
  'consent_required',
  'invalid_request_uri',
  'invalid_request_object',
  'request_not_supported',
  'request_uri_not_supported',
  'registration_not_supported',
};

/// Check the authorization [callback] of one sign-in attempt, before any code
/// is exchanged. The checks run in this order, and the first that fails
/// decides:
///
/// 1. **Destination:** the scheme, user info, host, port and path equal
///    [redirectUri]'s (the browser hands back the first URL with the
///    redirect's scheme). A [redirectUri] with a query of its own is not
///    supported: its parameters are not compared.
/// 2. **Parameters:** `state`, `code` and `error` each appear at most once,
///    and so does `iss` when an [issuer] is configured; the query decodes.
///    Only the query is read: a fragment can supply nothing.
/// 3. **State:** `state` is present and equals [state] exactly.
/// 4. **Issuer** (RFC 9207), on success and error responses alike. With an
///    [issuer]: an `iss` that is present must equal it exactly (a simple
///    string comparison, no normalization); an absent `iss` is accepted unless
///    [requireIssuer] is set. With no [issuer] (a provider that does not send
///    `iss`), `iss` is not looked at and nothing here changes.
/// 5. **Error response:** an `error` (even empty) and no `code` is
///    [AuthorizationCallbackError].
/// 6. **Success:** otherwise exactly one non-empty `code` and no `error`, as
///    [AuthorizationCallbackCode].
///
/// Throws an [ArgumentError] when [requireIssuer] is set without an [issuer].
AuthorizationCallback parseAuthorizationCallback(
  Uri callback, {
  required String redirectUri,
  required String state,
  String? issuer,
  bool requireIssuer = false,
}) {
  if (requireIssuer && issuer == null) {
    throw ArgumentError('requireIssuer needs an issuer');
  }

  // 1. The destination, the port included.
  final expected = Uri.parse(redirectUri);
  if (callback.scheme != expected.scheme ||
      callback.userInfo != expected.userInfo ||
      callback.host != expected.host ||
      callback.port != expected.port ||
      callback.path != expected.path) {
    return const AuthorizationCallbackInvalid(
      AuthorizationCallbackProblem.wrongRedirect,
    );
  }

  // 2. Each parameter this reads at most once.
  final params = _queryOccurrences(callback.query);
  if (params == null) {
    return const AuthorizationCallbackInvalid(
      AuthorizationCallbackProblem.malformed,
    );
  }
  // `iss` only when it is checked: with no issuer, nothing about it changes.
  for (final name in ['state', 'code', 'error', if (issuer != null) 'iss']) {
    if ((params[name]?.length ?? 0) > 1) {
      return const AuthorizationCallbackInvalid(
        AuthorizationCallbackProblem.malformed,
      );
    }
  }
  String? single(String name) => params[name]?.single;

  // 3. The state, strictly equal.
  final returnedState = single('state');
  if (returnedState == null || returnedState != state) {
    return const AuthorizationCallbackInvalid(
      AuthorizationCallbackProblem.stateMismatch,
    );
  }

  // 4. The issuer, before the answer is believed, error or not.
  if (issuer != null) {
    final iss = single('iss');
    if (iss == null) {
      if (requireIssuer) {
        return const AuthorizationCallbackInvalid(
          AuthorizationCallbackProblem.issuerMissing,
        );
      }
    } else if (iss != issuer) {
      return const AuthorizationCallbackInvalid(
        AuthorizationCallbackProblem.issuerMismatch,
      );
    }
  }

  // 5. An error without a code.
  final error = single('error');
  final code = single('code');
  if (error != null && code == null) return AuthorizationCallbackError(error);

  // 6. Exactly one non-empty code, and no error.
  if (error != null || code == null || code.isEmpty) {
    return const AuthorizationCallbackInvalid(
      AuthorizationCallbackProblem.noCode,
    );
  }
  return AuthorizationCallbackCode(code);
}

/// Every occurrence of every query parameter, decoded as a form (`+` is a
/// space); a valueless `name` is `''`. Null when a name or value does not
/// decode. Parsed here rather than through [Uri.queryParametersAll], which
/// drops a lone empty value (`?error=` gives `[]`) but keeps one beside
/// another: every occurrence must count, empty or not.
Map<String, List<String>>? _queryOccurrences(String query) {
  final result = <String, List<String>>{};
  if (query.isEmpty) return result;
  for (final part in query.split('&')) {
    if (part.isEmpty) continue;
    final eq = part.indexOf('=');
    final rawName = eq < 0 ? part : part.substring(0, eq);
    final rawValue = eq < 0 ? '' : part.substring(eq + 1);
    try {
      result
          .putIfAbsent(Uri.decodeQueryComponent(rawName), () => [])
          .add(Uri.decodeQueryComponent(rawValue));
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
  return result;
}
