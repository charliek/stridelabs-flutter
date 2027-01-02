import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:stridelabs_drive/stridelabs_drive.dart';

void main() {
  // One test: a binding can only be installed once per isolate, so this file
  // must not use testWidgets, which installs the test binding.
  test('initMarionetteDriver installs the binding and forwards debugPrint', () {
    final printed = <String?>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => printed.add(message);
    addTearDown(() => debugPrint = originalDebugPrint);

    initMarionetteDriver();
    final collector =
        MarionetteBinding.instance.configuration.logCollector!
            as PrintLogCollector;
    final collected = <String>[];
    collector.start(collected.add);

    initMarionetteDriver(); // A second call must not add a second wrapper.
    debugPrint('MSTATE ready');

    expect(printed, ['MSTATE ready']);
    expect(collected, ['MSTATE ready']);
  });
}
