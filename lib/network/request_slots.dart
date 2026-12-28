import 'dart:async';
import 'dart:collection';

/// Lets a few tasks run at once: the others wait for one to end.
class RequestSlots {
  final _waiting = Queue<Completer<void>>();
  int _free;

  RequestSlots(this._free);

  Future<T> run<T>(Future<T> Function() task) async {
    if (_free > 0) {
      _free--;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await task();
    } finally {
      _waiting.isEmpty ? _free++ : _waiting.removeFirst().complete();
    }
  }
}
