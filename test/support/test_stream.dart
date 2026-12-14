import 'dart:async';

class TestValueStream<T> {
  TestValueStream(this.value);

  T value;
  final StreamController<T> _changes = StreamController<T>.broadcast();

  late final Stream<T> stream = Stream<T>.multi((controller) {
    controller.add(value);
    final subscription = _changes.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = subscription.cancel;
  });

  void emit(T next) {
    value = next;
    _changes.add(next);
  }

  void emitError(Object error) => _changes.addError(error);

  Future<void> dispose() => _changes.close();
}
