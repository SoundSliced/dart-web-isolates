import 'dart:typed_data';

import 'package:dwi_core/dwi_core.dart';
import 'package:dwi_native/dwi_native.dart';
import 'package:test/test.dart';

void main() {
  late DwiTaskRegistry registry;
  late NativeBackend backend;

  setUp(() {
    registry = DwiTaskRegistry()
      ..register('slow', (Object? input) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return 'done';
      })
      ..register('bigBytes', (Object? input) {
        final length = input! as int;
        return Uint8List(length)..fillRange(0, length, 9);
      });
    backend = NativeBackend(registry);
  });

  test('never runs more than maxWorkers isolates at once (ADR-038)', () async {
    await backend.configure(const DwiConfig(maxWorkers: 2));
    final stopwatch = Stopwatch()..start();
    final calls = [for (var i = 0; i < 6; i++) backend.run('slow', null)];

    // Let the first two isolates start; the other four must be queued.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final state = backend.poolState();
    expect(state.queued, 4);
    expect(state.workers.where((w) => w.busy).length, 2);

    expect(await Future.wait(calls), everyElement('done'));
    // Three rounds of 200 ms at concurrency 2.
    expect(stopwatch.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 550)));
  });

  test('fails at once when the queue is full (ADR-038)', () async {
    await backend.configure(
      const DwiConfig(maxWorkers: 1, maxQueuedTasks: 1),
    );
    final running = backend.run('slow', null);
    final queued = backend.run('slow', null);
    await expectLater(
      backend.run('slow', null),
      throwsA(isA<DwiUnsupportedException>()),
    );
    expect(await running, 'done');
    expect(await queued, 'done');
  });

  test('a call that waits longer than queueTimeout fails (ADR-038)', () async {
    await backend.configure(
      const DwiConfig(
        maxWorkers: 1,
        queueTimeout: Duration(milliseconds: 50),
      ),
    );
    final running = backend.run('slow', null);
    await expectLater(
      backend.run('slow', null),
      throwsA(isA<DwiTimeoutException>()),
    );
    expect(await running, 'done');
  });

  test('cancelling a queued call never starts its isolate (ADR-038)', () async {
    await backend.configure(const DwiConfig(maxWorkers: 1));
    final running = backend.run('slow', null);
    final handle = backend.start('slow', null);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.poolState().queued, 1);

    expect(await handle.cancel(), isTrue);
    await expectLater(
      handle.result,
      throwsA(isA<DwiCancelledException>()),
    );
    expect(await running, 'done');
    expect(backend.poolState().queued, 0);
  });

  test('a large result returns intact through Isolate.exit (ADR-039)', () async {
    await backend.configure(const DwiConfig());
    const length = 32 * 1024 * 1024;
    final result = await backend.run('bigBytes', length) as Uint8List;
    expect(result.length, length);
    expect(result.first, 9);
    expect(result.last, 9);
  });
}
