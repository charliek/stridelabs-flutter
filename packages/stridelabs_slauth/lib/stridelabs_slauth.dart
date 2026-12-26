/// OAuth2 authorization-code + PKCE client for StrideLabs native apps:
/// slauth (Ory Hydra + Kratos) by default, any provider via a pluggable
/// token endpoint and config.
///
/// Public API:
/// - [AuthConfig] — what the browser half needs (client id, redirect URI,
///   callback scheme, authorize URL, optional [EndSessionRequest]).
/// - [SlauthConfig] — the slauth [AuthConfig]; the API is named explicitly,
///   never the client id: an RFC 8707 `resource`
///   ([SlauthConfig.withResource]) or a bare-word `audience`. Optional
///   `issuer` / `requireIssuer` (the RFC 9207 `iss` check) and `appName` (the
///   token endpoint's `User-Agent`).
/// - [parseAuthorizationCallback] / [SlauthConfig.parseCallback] — check a
///   sign-in callback's destination, `state`, `iss` and `error` before the code
///   is used: an [AuthorizationCallback] ([AuthorizationCallbackCode],
///   [AuthorizationCallbackError], [AuthorizationCallbackInvalid] with its
///   [AuthorizationCallbackProblem]).
/// - [Pkce] — S256 verifier/challenge + `state` generation.
/// - [buildAuthorizeUrl] / [buildEndSessionUrl] — slauth URL builders
///   (`resource` or `audience`, explicit).
/// - [slauthUserAgent] / [stridelabsSlauthVersion] — the token endpoint's
///   `User-Agent`.
/// - [WebAuth] / [FlutterWebAuth2Impl] / [WebAuthOptions] — system-browser
///   flow abstraction and its plugin options.
/// - [chooseSignInRedirect] / [androidAuthTabBrowser] /
///   [androidAppLinkAllowed] ([AuthTabBrowser], [AuthTabCheck]) — the
///   per-sign-in choice between an Android App Link redirect (only where the
///   browser opens as an Auth Tab) and the custom scheme.
/// - [LoopbackWebAuth] — opt-in desktop [WebAuth]: the default browser and a
///   loopback redirect (RFC 8252) on a server it owns; an [InteractiveWebAuth]
///   (`cancel()`, `reopen()`) with typed [LoopbackAuthFailure]s, injectable
///   [BrowserLauncher] / [BrowserCheck] / [DeadlineTimerFactory],
///   [linuxDefaultBrowserCheck] and the [defaultLandingPageHtml].
/// - [TokenEndpoint] ([TokenExchangeRequest], [TokenResponse],
///   [RefreshTokenField]) and [HydraTokenEndpoint] — the token half (exchange,
///   refresh), pluggable; Hydra's `/oauth2/token` is the default.
/// - [TokenRevoker] — optional beside it: revoke the refresh token on logout.
/// - [AuthEndpointException] — typed endpoint failures: [AuthUnauthorized]
///   (dead grant → logout) and [AuthUnavailable] (transient → keep session).
/// - [TokenStore] and impls ([SecureStorageTokenStore], [FileTokenStore],
///   [InMemoryTokenStore]) + [defaultTokenStore] (optional `mobileNamespace`) /
///   [defaultTokenStoreDir]; [NamespacedTokenStore] keeps one environment's keys
///   apart in a shared store.
/// - [AuthService] — token lifecycle (exchange, refresh + rotation, persist,
///   logout) with the typed [RefreshOutcome] and the opt-in
///   [RefreshRetryPolicy].
/// - [HeadlessLogin] — DEBUG-ONLY headless password login (drives local E2E).
///
/// Note: [HeadlessLogin] and its deps ([Pkce], [buildAuthorizeUrl],
/// [SlauthConfig], [AuthConfig], [parseAuthorizationCallback],
/// [slauthUserAgent]) intentionally avoid `package:flutter/*` so
/// they can run from a plain `dart run` tool; importing this barrel pulls the
/// Flutter-dependent pieces, so tools that must `dart run` should import
/// `src/headless_login.dart` (etc.) directly.
library;

export 'src/auth_config.dart';
export 'src/auth_errors.dart';
export 'src/auth_tab.dart' hide authTabChannel;
export 'src/authorization_callback.dart';
export 'src/auth_service.dart';
export 'src/authorize_url.dart';
export 'src/default_browser.dart' show linuxDefaultBrowserCheck;
export 'src/headless_login.dart';
export 'src/landing_page.dart';
export 'src/loopback_web_auth.dart';
export 'src/pkce.dart';
export 'src/slauth_config.dart';
export 'src/token_endpoint.dart';
export 'src/token_store.dart';
export 'src/user_agent.dart';
export 'src/web_auth.dart';
