import 'slauth_config.dart';

/// Build the slauth OAuth2 authorize URL for a PKCE S256 flow.
///
/// Targets slauth's `/oauth2/auth` endpoint directly. `offline_access` in the
/// scope is required for slauth to issue a refresh token.
///
/// Name the API the access token is for with **exactly one** of:
/// - [resource]: an RFC 8707 resource indicator, the app's API resource URI
///   from slauth's `apps.yaml` (e.g. `https://tapper.stridelabs.ai/api`). The
///   URL then carries `resource` and no `audience`. Needs slauth
///   `v2026.12.15.2` or later in every environment the app signs in to: an
///   older slauth answers a first-party `resource` with a 400.
/// - [audience]: the bare-word audience (e.g. `tapper`), the shape slauth
///   still accepts and logs as old.
///
/// Either way the token's `aud` is the app's word. Neither is ever defaulted to
/// the client id. Throws an [ArgumentError] when both or neither are given, when
/// [audience] is empty (what a [SlauthConfig.withResource] config's `audience`
/// reads as), or when [resource] is not an absolute URI without a fragment
/// (RFC 8707 §2).
Uri buildAuthorizeUrl({
  required String slauthBaseUrl,
  required String clientId,
  required String redirectUri,
  required String codeChallenge,
  required String state,
  String? audience,
  String? resource,
  String scope = SlauthConfig.defaultScope,
}) {
  if ((audience == null) == (resource == null)) {
    throw ArgumentError(
      'Pass exactly one of audience and resource to buildAuthorizeUrl.',
    );
  }
  if (audience != null && audience.isEmpty) {
    // A SlauthConfig.withResource config reads `audience` as '': an app that
    // kept `audience: config.audience` would send `audience=` and no resource.
    throw ArgumentError.value(
      audience,
      'audience',
      'is empty; a SlauthConfig.withResource config has no audience, so pass '
          'resource: config.resource',
    );
  }
  if (resource != null && Uri.tryParse(resource)?.isAbsolute != true) {
    throw ArgumentError.value(
      resource,
      'resource',
      'must be an absolute URI without a fragment',
    );
  }
  return Uri.parse('$slauthBaseUrl/oauth2/auth').replace(
    queryParameters: {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'scope': scope,
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'audience': ?audience,
      'resource': ?resource,
    },
  );
}

/// Build slauth's RP-initiated logout (OIDC end-session) URL.
///
/// Hits Hydra's `/oauth2/sessions/logout` through slauth's proxy, which ends the
/// shared Kratos session and the Hydra login session, then redirects to
/// [postLogoutRedirectUri] (a custom scheme registered for this client).
/// [idTokenHint] lets Hydra validate the redirect and skip a prompt.
Uri buildEndSessionUrl({
  required String slauthBaseUrl,
  required String idTokenHint,
  required String postLogoutRedirectUri,
}) {
  return Uri.parse('$slauthBaseUrl/oauth2/sessions/logout').replace(
    queryParameters: {
      'id_token_hint': idTokenHint,
      'post_logout_redirect_uri': postLogoutRedirectUri,
    },
  );
}
