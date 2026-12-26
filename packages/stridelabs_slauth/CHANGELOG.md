# Changelog

## 0.7.0 - 2026-12-25

### Added
- `TokenRevoker`, an optional interface beside `TokenEndpoint` with one
  method, `revoke(refreshToken)`. `HydraTokenEndpoint` implements it with
  slauth's `POST /oauth2/revoke` (RFC 7009: `token`, `token_type_hint`,
  `client_id`). A custom `TokenEndpoint` without it compiles and signs out as
  before.
- `AuthService.revokeTimeout` (3 seconds) and `HydraTokenEndpoint.revokePath`.

### Changed
- `AuthService.logout()` revokes the refresh token at the server when the
  endpoint is a `TokenRevoker`, so with slauth a copy of the token taken
  earlier stops working at sign-out; before, it kept working until it expired
  (up to 30 days). Best effort and tried once: the tokens are cleared from
  memory and the store without waiting for the server, and a failure is only
  logged. `logout()` may now take up to `revokeTimeout` longer to complete;
  `onForceLogout` fires before that wait. This includes the `logout()` after a
  refresh the server refused. No app code changes.

## 0.6.0 - 2026-12-19

### Added
- `SlauthConfig.withResource(resource:, ...)` and `SlauthConfig.resource`:
  name the app's API with an RFC 8707 resource indicator, the API resource
  URI from slauth's `apps.yaml` (`https://<the app's public host>/api`, e.g.
  `https://tapper.stridelabs.ai/api`), in place of the bare-word `audience`.
  The authorize URL then carries `resource` and no `audience`, and `audience`
  is `''`. The token's `aud` is still the app's word. `SlauthConfig.new` and
  its `audience` are unchanged and still work (slauth logs them as the old
  shape; it is retired later).
- `SlauthConfig.issuer` and `requireIssuer`: slauth's issuer identifier (its
  discovery `issuer`, its base URL with no trailing slash, e.g.
  `https://auth.stridelabs.ai`) turns on the RFC 9207 `iss` check; with
  `requireIssuer`, a callback with no `iss` is refused. `requireIssuer`
  without an `issuer` fails an assert.
- `parseAuthorizationCallback(callback, redirectUri:, state:, issuer:,
  requireIssuer:)` and `SlauthConfig.parseCallback(callback, state:,
  redirectUri:)`: check one sign-in's callback before any code is exchanged,
  in this order: destination (scheme, user info, host, port, path), `state`,
  `code` and `error` (and `iss`, when an issuer is configured) each at most
  once, `state`, `iss`, an error response, then exactly one non-empty `code`. The result is a sealed
  `AuthorizationCallback`:
  - `AuthorizationCallbackCode(code)`;
  - `AuthorizationCallbackError(error)`, whose `loggableError` is the `error`
    only when it is in `registeredAuthorizationErrors`, else
    `<unrecognized>`; `error_description` is never kept;
  - `AuthorizationCallbackInvalid(problem)`, with an
    `AuthorizationCallbackProblem`: `wrongRedirect`, `malformed`,
    `stateMismatch`, `issuerMismatch`, `issuerMissing` or `noCode`.
  With no `issuer` (a provider that sends no `iss`) `iss` is not looked at.
- `SlauthConfig.appName`, `slauthUserAgent(appName)` and
  `stridelabsSlauthVersion`: with an `appName`, `HydraTokenEndpoint` and
  `HeadlessLogin` send `User-Agent: stridelabs_slauth/<version> (<appName>)`
  on their `/oauth2/token` requests, so slauth's log shows which app made a
  request. It is not sent on the web, and an `appName` that cannot sit in an
  HTTP comment (not printable ASCII, or with `(`, `)` or `\`) throws an
  `ArgumentError`.

### Changed
- `buildAuthorizeUrl`: `audience` is now optional and a new `resource` is
  accepted. Pass exactly one; both or neither, or a `resource` that is not an
  absolute URI without a fragment, throws an `ArgumentError`. So does an
  empty `audience`, which is what a `withResource` config's `audience` reads
  as: an app that keeps `audience: config.audience` after switching config
  fails loudly instead of sending `audience=` and no `resource`. Callers that
  pass a non-empty `audience` are unchanged.
- `HeadlessLogin` builds its authorize URL with `config.authorizeUrl`, so it
  names the config's `resource` when it has one. It checks the callback with
  `config.parseCallback`: it now refuses a callback with a repeated `state`,
  `code` or `error`, and checks `iss` (at most once, and equal) when the
  config has an issuer. The order changed too: 0.5.0 reported an `error`
  before checking `state`; 0.6.0 checks `state` (and a configured `iss`)
  first, so an error answer with the wrong state reads `state mismatch`.
  An `error` that is not a registered code now reads
  `authorize error: <unrecognized>`. It sends the config's `User-Agent` on its
  token calls.
- The token form is unchanged: `resource` is never sent to `/oauth2/token`.

### Upgrading from 0.5.0
Optional: 0.5.0 code compiles unchanged and its sign-in behaves as before (only the debug-only `HeadlessLogin` is stricter, and an empty `audience` now throws; see Changed). Five lines to adopt:
1. Config: `SlauthConfig.withResource(resource: 'https://<app>/api', issuer: '<slauth base URL>', requireIssuer: true, appName: '<app>', ...)`.
2. Own `buildAuthorizeUrl` call: pass `resource:` in place of `audience:` (or call `config.authorizeUrl(...)`).
3. Callback: `config.parseCallback(uri, state: state, redirectUri: <this attempt's redirect>)`; exchange only an `AuthorizationCallbackCode`.
4. `appName` sends `User-Agent: stridelabs_slauth/0.6.0 (<app>)` to `/oauth2/token` (not on the web), naming the app in slauth's log.
5. Send `resource` only once slauth `v2026.12.15.2` runs everywhere the app signs in (older: 400), and report that floor to slauth.

## 0.5.0 - 2026-11-12

### Added
- `chooseSignInRedirect(customSchemeRedirect:, appLinkRedirect:, base:,
  check:, platform:)`: the `redirect_uri` for one sign-in. It returns the
  https App Link only on Android, when the link is set and the browser opens
  as an Auth Tab; otherwise the custom scheme, which keeps slauth's consent
  screen (slauth AD-184). The default check also requires Android 12 (API
  31) or later, where an unverified App Link no longer goes to a chooser. On
  Android, an App Link that is not an `https:` redirect
  `WebAuthOptions.forRedirect` accepts throws an `ArgumentError`; a check that
  throws counts as no.
- `androidAuthTabBrowser(WebAuthOptions)`, returning an `AuthTabBrowser`
  (package, version, `supportsAuthTab`, `sdkInt`, `error`, and
  `allowsAppLink`: Auth Tab on Android 12 (API 31) or later), and
  `androidAppLinkAllowed`, the default `AuthTabCheck`. They ask Android which
  browser flutter_web_auth_2 5.1 would open (`customTabsPackageOrder`, then
  the default browser, then the installed ones; its ephemeral version
  thresholds included) and whether it declares Auth Tab support
  (`CustomTabsClient.isAuthTabSupported`). Never throws: off Android, without
  the plugin or on an error, the answer is no.
- An Android plugin part (`ai.stridelabs.slauth.StridelabsSlauthPlugin`, the
  `stridelabs_slauth/auth_tab` channel; androidx.browser 1.9.0, minSdk 24).
  Its manifest declares the two package-visibility queries the check needs.
  No other platform has native code.

### Changed
- flutter_web_auth_2 is held at `>=5.1.0 <5.2.0`: the Android part copies
  5.1.0's browser choice, so a plugin upgrade must re-check that copy.
- README: "Android App Link callback" chooses the redirect per sign-in, and
  says which browsers declare Auth Tab.

## 0.4.0 - 2026-11-10

### Added
- `WebAuthOptions.forRedirect(String redirectUri, {base})` builds the
  browser options for a sign-in from the exact `redirect_uri` string. For an
  https redirect (an Android App Link) it sets `httpsHost` and `httpsPath`
  from it and keeps the base's other fields. For any other scheme it returns
  `base` itself, so the custom-scheme call is unchanged. An https redirect
  must be `https://` exactly, a lowercase DNS host of two or more labels (not
  `localhost` or an IP in any spelling a browser accepts, such as `0x7f.1`;
  no port or userinfo) and a path of plain segments
  (no `.`/`..`, trailing `/`, query or fragment), which slauth's registry and
  an exact `android:path` both match byte for byte; otherwise it throws an
  `ArgumentError` naming the rule. It also refuses a base that already sets
  either value.
- README: "Android App Link callback", the opt-in https setup (registration,
  options, the exact-path `CallbackActivity` filter, what not to declare, and
  why to use it on Android 12 or later, where an unverified link no longer
  falls back to a chooser, and that the callback completed only through an
  Auth Tab in our emulator checks).

### Changed
- On Android, iOS and macOS, `FlutterWebAuth2Impl.authenticate` throws an
  `ArgumentError` when `callbackUrlScheme` is `https` but `httpsHost` or
  `httpsPath` is missing, before calling the plugin. On Android that call
  never worked (the plugin launched `https` as a custom scheme and the
  callback never came back). Linux, Windows and web, where the desktop
  webview can match an https callback by host alone, are unchanged, and so
  are custom-scheme calls everywhere.
- `HeadlessLogin` (debug-only) recognizes the callback by an exact scheme,
  host, port and path match instead of a string prefix, so it stops at an
  https callback without requesting it and follows a sibling path such as
  `/callback-other` as an ordinary hop.

## 0.3.0 - 2026-11-09

### Changed
- `HeadlessLogin` (debug-only) signs in with one `POST /api/v1/account/login`
  (JSON `{email, password}`) instead of the `/.ory/self-service/login/browser`
  flow and its submit. A refusal throws `login failed: badResponse (HTTP N)`;
  failures stay redacted as before.
- The consent page is recognized at `/consent?flow=` (was `consent_challenge`),
  and the accept posts `{flow}`.
- Both POSTs send `Origin: <baseUrl's origin>` and a JSON content type, which
  slauth requires. `baseUrl`'s origin must equal slauth's `AUTH_UI_URL` origin
  (true for local slauth via prox or the native stack, and both deployed
  environments).

### Fixed
- The consent accept sent no `Origin`, so slauth refused it with 403 since
  v2026.11.04.

**Upgrade note:** requires slauth at or after N7. There is no fallback to the
`/.ory` shim, so against an older slauth `HeadlessLogin` fails at the login POST.
Apps that don't use `HeadlessLogin` are unaffected.

## 0.2.1 - 2026-11-01

### Fixed
- `HeadlessLogin` (debug-only) completes against `AUTH_MODE=native` slauth: a hop
  landing on the consent page (`/consent` with a `consent_challenge`) is approved
  through `POST /api/v1/oauth/consent/accept` and the flow carries on along the
  returned `redirect_to`, instead of failing with `expected a redirect, got HTTP
  200`. Failures name the `consent accept` step and never the challenge. A chain
  with no consent page (Ory's) takes the same requests as before.

## 0.2.0 - 2026-10-27

A provider-neutral auth core (lumen plan 001, SF1). slauth/Hydra stays the
default: apps that construct `AuthService(config: SlauthConfig, …)` keep
today's behaviour apart from the items under "Changed" and "Security".

### Added
- `TokenEndpoint` (`exchange(TokenExchangeRequest{code, codeVerifier, redirectUri})`,
  `refresh(refreshToken)`), `TokenResponse`, `RefreshTokenField` (absent / present /
  blank); `HydraTokenEndpoint` = slauth `/oauth2/token` with unchanged form posts.
- `AuthService.withEndpoint(endpoint:, store:, refreshRetry:)`.
- Typed errors `AuthUnauthorized` (dead grant → logout) and `AuthUnavailable`
  (transient → session kept), base `AuthEndpointException`.
- `AuthService.refreshSession()` → `RefreshOutcome` (refreshed / unauthorized /
  unavailable / noSession / discarded); concurrent callers refreshing the same
  session share one call with `refreshAccessToken()`.
- Opt-in `RefreshRetryPolicy` (15 s doubling to 5 min) for unavailable refreshes;
  `hasPendingRefreshRetry`.
- Provider-neutral `AuthConfig` + `EndSessionRequest`; `SlauthConfig` implements it.
- `WebAuthOptions` (+ `const WebAuthOptions.defaults`), passed through
  `FlutterWebAuth2Impl(options:)`.

- `NamespacedTokenStore(inner, namespace:)`: a `TokenStore` that keeps every key under
  `<namespace>.` in `inner`, the write-in-progress marker included. Moved here from the
  byte copy lumen and tapper each kept.
- `defaultTokenStore(mobileNamespace:)`: on Android/iOS, wraps the secure store in a
  `NamespacedTokenStore`, so dev and prod builds sharing an application id (and an iOS
  keychain that outlives an uninstall) no longer share one session. `null` (the default)
  keeps exactly today's un-namespaced `slauth_*` keys, so nothing moves for a consumer
  that does not opt in. Opting in starts that environment signed out once (nothing is
  migrated); an empty string throws `ArgumentError`. Desktop ignores it: its directory comes from `appName`, so this
  separates environments on desktop only when each has its own `appName`. An app whose
  environments share one desktop `appName` keeps its own wrapper that namespaces desktop
  too (as tapper does).
- **Upgrade note:** apps that still declare their own `NamespacedTokenStore` (lumen and
  tapper kept a byte copy) must delete it when they bump. A bump alone still compiles `lib/` (the local
  class shadows the package's), but any library importing both is ambiguous, tests
  typically included.
- `LoopbackWebAuth`, an opt-in desktop `WebAuth` (moved from lumen's Linux client): the
  user's default browser (`url_launcher`) and a loopback redirect (RFC 8252,
  `http://127.0.0.1:<port>/<path>`) on an `HttpServer` it owns. It accepts exactly one
  `GET` for the redirect's path with exactly one matching `state`, builds the result
  from the configured redirect (never request headers), answers anything else 404 and
  keeps listening, runs one attempt at a time, releases the port on every outcome, and
  registers no lifecycle observer. `FlutterWebAuth2Impl` is unchanged and nothing
  selects the new class for an app.
  - `InteractiveWebAuth` (`cancel()`, `reopen()`); typed failures `LoopbackAuthFailure`:
    `LoopbackPortBusy`, `LoopbackNoBrowser`, `LoopbackTimeout`.
  - Seams `BrowserLauncher` (default `launchInDefaultBrowser`), `BrowserCheck`,
    `DeadlineTimerFactory`; `linuxDefaultBrowserCheck` (`gio mime`/`xdg-mime`, bounded)
    is the default check with the default launcher on Linux.
  - `defaultLandingPageHtml`, a neutral landing page; `landingPageHtml:` takes the
    app's own.
  - New dependency: `url_launcher: ^6.3.2` (already a direct dependency of every other
    consumer).
  - **Upgrade note:** lumen declares these names itself; it deletes its copy when it
    bumps.

### Changed
- `FlutterWebAuth2Impl`'s doc no longer says "a webview on Linux/Windows" without
  qualification: it describes the plugin's two desktop modes (its own webview window by
  default; with `useWebview: false`, the default browser and a loopback server that
  cancels on refocus) and points to `LoopbackWebAuth`. Behaviour unchanged.
- **Refresh-token rule.** On refresh, a missing `refresh_token` now KEEPS the stored
  token (it used to delete it), and `null`/`""` is an upstream error (unavailable,
  nothing adopted). On exchange/`storeTokens`, a missing one gives a session with no
  refresh token (any old one is deleted), and `null`/`""` fails (`storeTokens` throws
  `FormatException`). Unobservable for Hydra, which always rotates.
- A new session never inherits the previous session's id token or expiry.
- **Session identity:** a refresh is tied to the session whose tokens it read. If a
  new sign-in or logout replaces that session while the call is in flight, including
  while the new session is still being written to the store, its result is
  discarded: it can neither overwrite the new session nor log it out. A dead grant
  arriving after the session ended no longer calls `logout()` again.
- `exchangeAuthorizationCode()` returns `false` (not `true`) when a logout or newer
  sign-in discarded its result in flight.
- **Write-in-progress marker.** Every new-session store write (exchange,
  `storeTokens`) and every logout deletion pass is bracketed by a persisted marker
  key, `slauth_write_in_progress`, in the same store: written before any token key,
  removed last once the store holds one whole session (or nothing), and never
  rewritten when already present. `restoreFromStorage()` restores nothing while the
  marker is present, in the same process or after a restart, so such a pass that
  stopped part-way (a failed write, a failed clean-up, a crash) is never restored as
  a stale or mixed-account session; the user signs in again. If even the marker
  cannot be written, the sign-in is memory-only and the store keeps its previous
  complete session (restored after a restart). Refresh writes don't use the marker
  (and never remove one): they rewrite the same account, rotated refresh token
  first, so an interrupted refresh leaves that account restorable with the new
  refresh token. Stores without the marker (written by earlier versions) are trusted
  as before, so upgrading signs nobody out.
  - **Limits:** this assumes a store write/delete is durable when it returns: true
    for the iOS/macOS keychain and (short of power loss: no fsync) the desktop file
    store, but Android's `flutter_secure_storage` persists asynchronously
    (`SharedPreferences.apply()`), so a hard crash shortly after a reported sign-in
    or logout can come back with the previous state. A logout is complete only once
    its storage pass has run (a crash before it, including before its marker lands,
    can restore the signed-out session). Downgrading to an earlier version, which
    ignores the marker, can restore a mixed or signed-out session, and a torn store
    written by an earlier version stays trusted after an upgrade.
- `restoreFromStorage()` only ever fills an empty in-memory session: with a session
  already in memory it reads nothing and returns whether that session is a usable
  access+refresh pair. It also restores nothing once the store has failed in this
  process, when a logout or new sign-in lands before the store is read, or
  (in-process) after a logout that could neither mark the store nor delete its keys.
- A token-store write that fails part-way now also clears the token keys (best
  effort); tokens stay in memory only for the rest of the process, as before.
- `dispose()` is terminal: afterwards refreshes make no request (discarded / false)
  and nothing re-arms the proactive or retry timer; a refresh in flight at dispose
  still persists its result but schedules nothing.
- `HydraTokenEndpoint` classifies the HTTP status itself (per-request
  `validateStatus`, error bodies never decoded): 400/401 are `AuthUnauthorized` even
  with a permissive injected Dio or a non-JSON error body.
- `WebAuthOptions.timeout` is rounded UP to whole seconds (500 ms → 1 s);
  zero/negative throws `ArgumentError`, so the `WebAuthOptions` constructor is not
  `const` (use `WebAuthOptions.defaults` for a const instance).

### Security
- Redacted logs: no exceptions, stack traces or token-endpoint bodies (the code
  exchange used to print `body=…`). Each failure line carries only the operation,
  the error class, the HTTP status and the Dio error type.
- `HeadlessLoginException` messages no longer contain the authorize URL (state,
  PKCE challenge), response bodies, callback values (only registered OAuth2 error
  codes) or wrapped Dio/JSON exception text; network and decode errors are reduced
  to step + HTTP status + Dio category / error class.

## 0.1.0

Initial release (extracted from the slaudio mobile app).
