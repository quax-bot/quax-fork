import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/network/request_slots.dart';

void main() {
  test('Should run a few tasks at once, and go on after a failure', () async {
    final slots = RequestSlots(2);
    final tasks = List.generate(4, (_) => Completer<int>());
    final started = <int>[];
    final results = [
      for (final (index, task) in tasks.indexed)
        slots.run(() {
          started.add(index);
          return task.future;
        }),
    ];
    final failure = expectLater(results[0], throwsStateError, reason: 'The caller should know');
    await pumpEventQueue();
    expect(started, [0, 1], reason: 'The others wait');

    tasks[0].completeError(StateError('refused'));
    await failure;
    await pumpEventQueue();
    expect(started, [0, 1, 2], reason: 'A failure should leave its place');

    for (final task in tasks.skip(1)) {
      task.complete(0);
    }
    expect(await Future.wait(results.skip(1)), [0, 0, 0], reason: 'Every task should run');
  });
}
