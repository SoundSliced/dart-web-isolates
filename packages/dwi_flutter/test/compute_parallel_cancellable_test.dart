import 'dart:async';

import 'package:dwi/dwi.dart';
import 'package:dwi_flutter/dwi_flutter.dart';
import 'package:test/test.dart';

/// A cancellable handle that the test settles.
class _Fake {
  _Fake() {
    handle = DwiCancellableTask<int>(
      cancel: () async {
        handle.completeError(DwiCancelledException('cancelled'));
        return true;
      },
    );
  }

  late final DwiCancellableTask<int> handle;
}

void main() {
  test('results follow input order and respect concurrency', () async {
    var running = 0;
    var peak = 0;
    DwiCancellableTask<int> start(int input) {
      final task = DwiCancellableTask<int>(cancel: () async => false);
      running++;
      if (running > peak) peak = running;
      Future<void>.delayed(Duration(milliseconds: 20 - input * 5), () {
        running--;
        task.complete(input * input);
      });
      return task;
    }

    final result = await computeParallelCancellable(start, <int>[0, 1, 2, 3], concurrency: 2);
    expect(result, [0, 1, 4, 9]);
    expect(peak, 2);
  });

  test('a failure cancels the unfinished calls and rethrows', () async {
    final fakes = <int, _Fake>{};
    _Fake start(int input) => fakes.putIfAbsent(input, _Fake.new);

    final future = computeParallelCancellable<int, int>(
      (input) {
        final fake = start(input);
        return fake.handle;
      },
      <int>[0, 1, 2],
      concurrency: 3,
    );
    // Call 0 fails; calls 1 and 2 are still running.
    fakes[0]!.handle.completeError(StateError('boom'));
    await expectLater(future, throwsA(isA<StateError>()));
    expect(fakes[1]!.handle.isDone, isTrue);
    expect(fakes[2]!.handle.isDone, isTrue);
  });

  test('a synchronous throw from start becomes the error', () async {
    await expectLater(
      computeParallelCancellable<int, int>(
        (input) => throw StateError('sync'),
        <int>[1],
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('empty input never calls start', () async {
    var calls = 0;
    final result = await computeParallelCancellable<int, int>((input) {
      calls++;
      return DwiCancellableTask<int>(cancel: () async => false);
    }, const []);
    expect(result, isEmpty);
    expect(calls, 0);
  });

  test('concurrency below 1 throws synchronously', () {
    expect(
      () => computeParallelCancellable<int, int>(
        (input) => DwiCancellableTask<int>(cancel: () async => false),
        <int>[1],
        concurrency: 0,
      ),
      throwsArgumentError,
    );
  });
}
