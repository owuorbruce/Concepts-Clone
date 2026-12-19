import 'package:butterfly/theme/components/lw_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starts the app [slow] times in a row with slow first frames.
Future<void> _slowStarts(int slow) async {
  for (var i = 0; i < slow; i++) {
    await LwEffects.load();
    await LwEffects.recordStart(slow: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LwEffects.resetForTest();
  });

  test('one slow start reduces effects for that session only, and says '
      'so', () async {
    var told = 0;
    await LwEffects.load();
    await LwEffects.recordStart(slow: true, onReduced: () => told++);
    expect(LwEffects.reduce.value, isTrue);
    expect(told, 1);
    // The next start has effects again.
    LwEffects.resetForTest();
    await LwEffects.load();
    expect(LwEffects.reduce.value, isFalse);
  });

  test('three slow starts in a row keep effects reduced', () async {
    await _slowStarts(LwEffects.slowStartsToKeep);
    LwEffects.resetForTest();
    await LwEffects.load();
    expect(LwEffects.reduce.value, isTrue);
    expect(LwEffects.automatic.value, isTrue);
  });

  test('a smooth start counts again from zero', () async {
    await _slowStarts(LwEffects.slowStartsToKeep - 1);
    await LwEffects.recordStart(slow: false);
    await _slowStarts(1);
    LwEffects.resetForTest();
    await LwEffects.load();
    expect(LwEffects.reduce.value, isFalse);
  });

  test('the user choice is never overridden', () async {
    await LwEffects.set(false);
    var told = 0;
    await LwEffects.recordStart(slow: true, onReduced: () => told++);
    expect(LwEffects.reduce.value, isFalse);
    expect(told, 0);
  });
}
