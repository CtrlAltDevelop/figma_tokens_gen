import 'dart:async';

import 'package:test/test.dart';

import '../bin/figma_tokens_gen.dart' show rebuildOn;

void main() {
  const window = Duration(milliseconds: 20);

  test('collapses a burst of events into one rebuild', () async {
    // Arrange
    final controller = StreamController<Object?>();
    var rebuilds = 0;
    final done = rebuildOn(
      controller.stream,
      () async => rebuilds++,
      window: window,
    );

    // Act — one save, several events.
    controller
      ..add(null)
      ..add(null)
      ..add(null);
    await controller.close();
    await done;

    // Assert
    expect(rebuilds, 1);
  });

  test('rebuilds again for a change that lands during a rebuild', () async {
    // Arrange
    final controller = StreamController<Object?>();
    final started = Completer<void>();
    var rebuilds = 0;
    final done = rebuildOn(controller.stream, () async {
      rebuilds++;
      if (!started.isCompleted) started.complete();
      await Future<void>.delayed(window * 3);
    }, window: window);

    // Act
    controller.add(null);
    await started.future;
    controller.add(null);
    await controller.close();
    await done;

    // Assert
    expect(rebuilds, 2);
  });

  test('returns without rebuilding when no event ever arrives', () async {
    // Arrange
    final controller = StreamController<Object?>();
    var rebuilds = 0;

    // Act
    final done = rebuildOn(
      controller.stream,
      () async => rebuilds++,
      window: window,
    );
    await controller.close();
    await done;

    // Assert
    expect(rebuilds, 0);
  });
}
