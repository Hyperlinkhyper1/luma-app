import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/background_memory.dart';

void main() {
  late bool onScreen;
  late List<String> done;
  late BackgroundMemory memory;

  setUp(() {
    onScreen = true;
    done = [];
    memory = BackgroundMemory(
      onScreen: () async => onScreen,
      dropCaches: () => done.add('caches'),
      trim: () => done.add('trim'),
      releaseModel: () async => done.add('model'),
    );
  });

  Future<void> pass(Duration time) async {
    final checks = time.inSeconds ~/ BackgroundMemory.checkEvery.inSeconds;
    for (var i = 0; i < checks; i++) {
      await memory.check();
    }
  }

  test('leaves a window that can be seen alone', () async {
    await pass(const Duration(hours: 1));
    expect(done, isEmpty);
  });

  test('gives memory back once the window is out of sight', () async {
    onScreen = false;
    await pass(BackgroundMemory.checkEvery);
    expect(done, ['caches', 'trim']);
  });

  test('keeps the on-device model for a short break', () async {
    onScreen = false;
    await pass(BackgroundMemory.releaseModelEvery - BackgroundMemory.checkEvery);
    expect(done, isNot(contains('model')));
    await pass(BackgroundMemory.checkEvery);
    expect(done, contains('model'));
  });

  test('trims again while hidden, but not on every check', () async {
    onScreen = false;
    await pass(BackgroundMemory.trimEvery * 3);
    expect(done.where((step) => step == 'trim'), hasLength(3));
    expect(done.where((step) => step == 'caches'), hasLength(1));
  });

  test('starts over after the window was opened', () async {
    onScreen = false;
    await pass(BackgroundMemory.checkEvery);
    onScreen = true;
    await pass(BackgroundMemory.checkEvery);
    onScreen = false;
    await pass(BackgroundMemory.checkEvery);
    expect(done, ['caches', 'trim', 'caches', 'trim']);
  });

  test('goes on after a step failed', () async {
    var asked = 0;
    final failing = BackgroundMemory(
      onScreen: () async => ++asked == 1 ? throw StateError('no window') : false,
      dropCaches: () {},
      trim: () => done.add('trim'),
      releaseModel: () async {},
    );
    await failing.check();
    await failing.check();
    expect(done, ['trim']);
  });
}
