import 'auth_config.dart';
import 'authorization_callback.dart';
import 'authorize_url.dart' as urls;

/// Immutable configuration for a single slauth OAuth2 public client — the
/// slauth [AuthConfig].
///
/// The API the access token is for is named in one of two ways, never
/// defaulted to [clientId]:
///
/// - [SlauthConfig.withResource]: an RFC 8707 [resource], the app's API
///   resource URI from slauth's `apps.yaml` (slauth `v2026.12.15.2` or later
///   in every environment the app signs in to).
/// - [SlauthConfig.new]: the bare-word [audience], the shape slauth still
///   accepts and logs as old.
///
/// The token's `aud` is the app's word either way. An app is commonly
/// registered under one client id (e.g. `myapp-mobile`) while its backend
/// validates a different `aud` (e.g. `myapp`), so defaulting to the client id
/// would mint tokens the API rejects.
///
/// [issuer] turns on the RFC 9207 `iss` check in [parseCallback]; [appName]
/// names the app in the token endpoint's `User-Agent`. Both are optional and
/// change nothing when unset.
class SlauthConfig extends AuthConfig {
  /// A config that names its API with the bare-word [audience].
  const SlauthConfig({
    required this.baseUrl,
    required this.clientId,
    required this.audience,
    required this.redirectUri,
    required this.postLogoutUri,
    this.scope = defaultScope,
    this.issuer,
    this.requireIssuer = false,
    this.appName,
  }) : resource = null,
       assert(!requireIssuer || issuer != null, 'requireIssuer needs issuer');

  /// A config that names its API with the RFC 8707 [resource] in place of an
  /// audience: its authorize URL carries `resource` and no `audience`, and
  /// [audience] is `''`.
  const SlauthConfig.withResource({
    required this.baseUrl,
    required this.clientId,
    required String this.resource,
    required this.redirectUri,
    required this.postLogoutUri,
    this.scope = defaultScope,
    this.issuer,
    this.requireIssuer = false,
    this.appName,
  }) : audience = '',
       assert(!requireIssuer || issuer != null, 'requireIssuer needs issuer');

  /// slauth base URL (e.g. `https://auth.local.stridelabs.ai`). No trailing slash.
  final String baseUrl;

  /// OAuth2 client id this app is registered as in slauth/Hydra.
  @override
  final String clientId;

  /// The bare-word API audience the authorize request names (the token's
  /// `aud`). Separate from [clientId]; see the class doc. `''` for a config
  /// made with [SlauthConfig.withResource], whose request names [resource]
  /// instead (`buildAuthorizeUrl` refuses an empty audience, so pass
  /// `resource: config.resource` there).
  final String audience;

  /// The RFC 8707 resource indicator the authorize request names in place of
  /// [audience] (e.g. `https://tapper.stridelabs.ai/api`), or null for a config
  /// made with [SlauthConfig.new]. Never sent to the token endpoint.
  final String? resource;

  /// slauth's issuer identifier (its discovery document's `issuer`, e.g.
  /// `https://auth.stridelabs.ai`), or null to skip the `iss` check. See
  /// [parseCallback].
  final String? issuer;

  /// Whether [parseCallback] refuses a callback with no `iss`. Needs [issuer].
  /// slauth sends `iss` on every authorization response, success or error.
  final bool requireIssuer;

  /// The app's name for the token endpoint's `User-Agent`
  /// (`stridelabs_slauth/<version> (<appName>)`), so slauth's log shows which
  /// app made a request. Null sends no `User-Agent` of this library's own.
  /// Not sent on the web, where the browser owns that header.
  final String? appName;

  /// OAuth redirect URI registered for this client: a custom scheme, or a
  /// claimed https callback (an Android App Link; see the README's "Android
  /// App Link callback"). The token exchange sends the same value.
  @override
  final String redirectUri;

  /// Post-logout redirect URI for RP-initiated logout. Keep it on a custom
  /// scheme even when [redirectUri] is https: [WebAuthOptions.forRedirect]
  /// derives the https host and path from the sign-in redirect only.
  final String postLogoutUri;

  /// OAuth2 scope. `offline_access` is required for slauth to issue a refresh
  /// token; `openid` for the id token used as `id_token_hint` on logout.
  final String scope;

  static const String defaultScope = 'openid offline_access email profile';

  /// slauth's `/oauth2/auth` URL — exactly `buildAuthorizeUrl` with this
  /// config's base URL, client id, redirect URI, scope, and its [resource] or
  /// else its [audience].
  @override
  Uri authorizeUrl({required String codeChallenge, required String state}) =>
      urls.buildAuthorizeUrl(
        slauthBaseUrl: baseUrl,
        clientId: clientId,
        redirectUri: redirectUri,
        codeChallenge: codeChallenge,
        state: state,
        audience: resource == null ? audience : null,
        resource: resource,
        scope: scope,
      );

  /// Check one sign-in attempt's [callback]: exactly
  /// [parseAuthorizationCallback] with this config's [issuer] and
  /// [requireIssuer], against [redirectUri] (default: this config's; pass the
  /// one the attempt used when it chose another, such as an App Link).
  AuthorizationCallback parseCallback(
    Uri callback, {
    required String state,
    String? redirectUri,
  }) => parseAuthorizationCallback(
    callback,
    redirectUri: redirectUri ?? this.redirectUri,
    state: state,
    issuer: issuer,
    requireIssuer: requireIssuer,
  );

  /// slauth's end-session step — exactly `buildEndSessionUrl` with this
  /// config's base URL and [postLogoutUri], returning to [postLogoutUri]'s
  /// scheme. Null when [idTokenHint] is null or empty (Hydra needs the hint to
  /// validate the redirect without a prompt; the apps skip the step then).
  @override
  EndSessionRequest? endSessionRequest({String? idTokenHint}) {
    if (idTokenHint == null || idTokenHint.isEmpty) return null;
    return EndSessionRequest(
      url: urls.buildEndSessionUrl(
        slauthBaseUrl: baseUrl,
        idTokenHint: idTokenHint,
        postLogoutRedirectUri: postLogoutUri,
      ),
      callbackUrlScheme: Uri.parse(postLogoutUri).scheme,
    );
  }
}
