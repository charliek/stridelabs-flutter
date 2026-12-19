/// The token endpoint's `User-Agent`, which names the app to slauth's log.
///
/// This file deliberately imports nothing (no `package:flutter/*`), so it stays
/// usable from a plain `dart run` tool alongside `HeadlessLogin`.
library;

/// This package's version, as its `pubspec.yaml` says (a test holds the two
/// together).
const String stridelabsSlauthVersion = '0.6.0';

/// Flutter's `kIsWeb`, without importing `package:flutter/foundation`.
const bool _kIsWeb = bool.fromEnvironment('dart.library.js_interop');

/// `stridelabs_slauth/<version> (<appName>)`, or null when [appName] is null
/// or blank, or on the web ([isWeb]), where the browser owns the header and
/// refuses to let a page set it.
///
/// Throws an [ArgumentError] when [appName] cannot sit in an HTTP comment:
/// anything but printable ASCII and spaces, or a `(`, `)` or `\`.
String? slauthUserAgent(String? appName, {bool isWeb = _kIsWeb}) {
  if (appName == null || appName.trim().isEmpty) return null;
  if (!_commentText.hasMatch(appName)) {
    throw ArgumentError.value(
      appName,
      'appName',
      'must be printable ASCII without parentheses or backslashes',
    );
  }
  if (isWeb) return null;
  return 'stridelabs_slauth/$stridelabsSlauthVersion ($appName)';
}

/// RFC 9110 §5.6.5 `ctext` and spaces, ASCII only.
final _commentText = RegExp(r'^[\x20-\x27\x2A-\x5B\x5D-\x7E]+$');
