// lib/providers/serial_queue.dart
//
// Owner: P1 — Core and Data (P1-T4/T5 support). Built by P2.
//
// Runs async actions one at a time, in the order they were started. The
// settings and expense notifiers put every storage read and every change
// through one queue, so a change always starts from what the previous one
// left on disk, and a reload never reads storage while a change is being
// written (map v2, court C1/C2). A failed action does not block the next.

class SerialQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
