# dwi

Run CPU-heavy Dart work off the UI thread with native isolates or dedicated browser workers. The worker-backed API is available in Dart and Flutter.

## Start with one task

For a Dart app, run `dart pub add dwi dwi_annotations` and
`dart pub add --dev dwi_builder`. Use `flutter pub add` in a Flutter app.
For automatic Flutter web builds, add `dwi_builder` as a regular dependency
on a Flutter toolchain that supports the build hook.

Create `lib/tasks.dart`:

```dart
import 'package:dwi_annotations/dwi_annotations.dart';

@DwiTask()
int sumTo(int n) => n * (n + 1) ~/ 2;
```

From the app root, run:

```sh
dart run dwi_builder:dwi build
```

Create `lib/main.dart`:

```dart
import 'package:dwi/dwi.dart';
import 'dwi_tasks.g.dart';

Future<void> main() async {
  try {
    print(await DwiTasks.sumTo(100)); // 5050
  } finally {
    await Dwi.close();
  }
}
```

Run `dart run lib/main.dart` on native Dart. For a browser app, compile the
host with `dart compile js -o web/main.dart.js lib/main.dart`, load that
script from your HTML, and serve `web/` over HTTP. Deploy the generated
`web/dwi/` directory with the same origin as the host. For Flutter web use
your normal Flutter run or build command after worker generation.

## Wasm hosts, HTTP headers and arguments

You can compile the browser host with either `dart compile js` or
`dart compile wasm`. The host can use the default JavaScript worker or opt in
to a Wasm worker independently. For a plain Dart Wasm host, generate the worker
as above, then run:

```sh
dart compile wasm -o web/main.wasm lib/main.dart
```

Load the generated module from `web/index.html`:

```html
<script type="module">
  import { compileStreaming } from './main.mjs';
  const module = await compileStreaming(fetch('./main.wasm'));
  const app = await module.instantiate({});
  app.invokeMain();
</script>
```

For Flutter, generate the worker and proxies first, then run
`flutter build web --wasm`. Use a browser that can run the Wasm output from
your Dart or Flutter SDK. The [Wasm worker example](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/wasm_worker)
shows how to opt in to that worker target.

DWI works without `Cross-Origin-Opener-Policy` (COOP) or
`Cross-Origin-Embedder-Policy` (COEP) for both worker targets, including
ordinary copied arguments and `DwiTransferableBytes`. Flutter's multithreaded
Wasm renderer has its own cross-origin isolation requirements. Serve DWI's
worker assets from the app's origin, use `application/wasm` for `.wasm` and a
JavaScript MIME type for `.mjs`. If you set a Content Security Policy, allow the
worker entry in `worker-src` and allow Wasm compilation when using Wasm.

Web task inputs and results each have a configurable **64 MiB default**
estimated payload budget (`DwiConfig.maxPayloadBytes`). You can raise it for
larger messages or send data in chunks. Browser memory and cloning limits
still apply. Generated proxies support typed collections, records, enums,
`DateTime`, `Duration`, `BigInt`, `Uri` and `@DwiPayload` models. Raw `Dwi.run`
calls accept wire values such as primitives, acyclic collections with string
map keys, and typed data. See the [serialization guide](https://github.com/SoundSliced/dart-web-isolates/blob/main/docs/serialization.md)
for wire types and numeric precision, and the [compatibility matrix](https://github.com/SoundSliced/dart-web-isolates/blob/main/docs/compatibility-matrix.md)
for the measured host and worker combinations.

## Basic example: pooled calls and a dedicated worker

This program uses native task registration. Browser apps use the generated
`DwiTasks` proxies shown above instead.

```dart
import 'package:dwi/dwi.dart';

Future<void> main() async {
  Dwi.registerTask('sum', (input) {
    final limit = input! as int;
    var total = 0;
    for (var i = 1; i <= limit; i++) {
      total += i;
    }
    return total;
  });

  // One call, borrowing a worker from the shared pool.
  final pooled = await Dwi.run<int>('sum', 100);
  print('pooled: $pooled');

  // A dedicated worker keeps its own context between calls.
  final worker = await DwiWorker.spawn();
  try {
    final first = await worker.run<int>('sum', 10);
    final second = await worker.run<int>('sum', 20);
    print('dedicated: $first then $second');
  } finally {
    await worker.close();
  }

  // Releases the pool. Safe to call when nothing is running.
  await Dwi.close();
}
```

## Advanced features

The snippets below come from the advanced example. They use native task
registration, so the worker-side helpers are defined in the same file.
The full program is linked at the end of this section.

### Pool configuration

Configure the pool before the first call. `maxWorkers` bounds concurrency on
both web and native (ADR-038): calls beyond it wait in a queue bounded by
`maxQueuedTasks` and `queueTimeout`. `metrics` enables `Dwi.metrics()`, which
includes `p50CallTime` and `p99CallTime` (ADR-041). `cancelGracePeriod` sets how
long a running task may stop after a cancel request. To pick a starting value,
call `Dwi.recommendedMaxWorkers()` (ADR-040).

```dart
await Dwi.configure(
  const DwiConfig(
    maxWorkers: 2,
    metrics: true,
    cancelGracePeriod: Duration(seconds: 1),
  ),
);
```

### Fresh calls, dispatch control and streams

`Dwi.pause` holds dispatch so a call can be queued before work starts.
`Dwi.runFresh` runs in a new context with no state from earlier calls.
`Dwi.runStream` consumes a stream task.

```dart
Dwi.pause();
final call = Dwi.run<int>('double', 21);
Dwi.resume();
print(await call); // 42
print(await Dwi.runFresh<int>('double', 10)); // 20
print(await Dwi.runStream('countStream', 3).toList()); // [1, 2, 3]
```

Worker side, the stream task and the double task are registered by name:

```dart
int doubleInput(Object? input) => (input as int) * 2;

Future<Object?> countStream(Object? request) =>
    DwiStreamTask.serve(request, (input) async* {
      for (var value = 1; value <= (input as int); value++) {
        yield value;
      }
    });
```

### Transferable bytes

`DwiTransferableBytes` moves a byte buffer to the worker without copying it.
The sender's buffer is no longer usable after the transfer.

Worker side, the byte task reads the buffer it receives:

```dart
int byteCount(Object? input) => (input as DwiTransferableBytes).lengthInBytes;
```

Host side:

```dart
import 'dart:typed_data';

final bytes = DwiTransferableBytes(Uint8List.fromList([1, 2, 3]));
print('Transferred bytes: ${await Dwi.run<int>('byteCount', bytes)}'); // 3
```

### Cancelling a queued call

`Dwi.runCancellable` returns a handle with `result` and `cancel()`. Attach
the error handler to `result` before cancelling, as shown here.

Worker side, the task waits until the host cancels it:

```dart
Future<int> waitForCancel(Object? input) async {
  final token = DwiCancelToken.current;
  await token.whenCancelled;
  token.throwIfCancelled();
  return 0;
}
```

Host side:

```dart
Dwi.pause();
final pending = Dwi.runCancellable<int>('waitForCancel');
final observed = pending.result.then<void>(
  (_) => throw StateError('Expected cancellation'),
  onError: (Object error) {
    if (error is! DwiCancelledException) throw error;
    print('Cancelled queued call');
  },
);
await pending.cancel();
Dwi.resume();
await observed;
```

### Dedicated worker health and a named-port round trip

`DwiWorker.using` spawns a dedicated worker and closes it when the callback
ends. `ping` checks that the worker answers. `bindPort` attaches a
`workers`-scope port to that worker, so the worker can reach it by name.

```dart
final echo = Dwi.createPort('echo', scope: DwiPortScope.workers);

await DwiWorker.using((worker) async {
  print('Ping: ${await worker.ping()}');
  final binding = await worker.bindPort(echo);
  try {
    if (!await worker.run<bool>('listenForEcho', echo.name)) {
      throw StateError('The worker did not find the echo port');
    }
    final response = echo.messages.first;
    await echo.send('hello');
    print(await response); // echo: hello
  } finally {
    await binding.close();
    await binding.done;
  }
});
```

Worker side, look up the reserved channel `port:<name>` and reply on it:

```dart
bool listenForEcho(Object? input) {
  final channel = DwiWorkerChannels.find('port:${input as String}');
  if (channel == null) return false;
  channel.messages
      .asyncMap((message) => channel.send('echo: $message'))
      .listen(
        (_) {},
        onError: (Object error) => print('Echo channel closed with $error'),
      );
  return true;
}
```

### Web worker settings and precedence

On web, a generated proxy applies the worker artifact its build selected: the
served path and the `js` or `wasm` backend (ADR-037). A page with no
configuration therefore needs no worker URL.

Precedence, highest first:

1. An explicit `Dwi.configure(DwiConfig(...))` call. It always wins, even when
   it names the default path or an empty path; `Dwi.configure` called after the
   first generated call applies to workers spawned afterwards.
2. The artifact recorded by the generated proxy at build time.
3. The `DwiConfig` default (`dwi/worker.dart.js`, `js`).

Two generated catalogs with different artifacts in one program fail with
`DwiUnsupportedException`.

### Typed dedicated worker

`DwiTasks.withWorker` runs the generated typed calls on one dedicated worker and
releases it when the callback settles. The native tasks are registered before
the worker starts, so this is the first call a program can make. Stream tasks
are not included; use `Dwi.runStream` for them.

```dart
final sums = await DwiTasks.withWorker<List<int>>((tasks) async {
  final a = await tasks.sumTo(10);
  final b = await tasks.sumTo(20);
  return <int>[a, b];
});
```

Browser backends use the generated worker artifact selected at build time; a
custom worker URL is still set through `DwiConfig` as before.

### Scoped channels and links

`DwiWorker.withChannel` and `DwiWorker.withLink` open a channel or link before
the callback, and close it when the callback settles. Both handles stay usable
afterwards. A startup failure (for example a duplicate name) is the result and
the callback does not run (ADR-035).

```dart
await DwiWorker.using((worker) async {
  final echoed = await worker.withChannel('echo', (channel) async {
    final reply = channel.messages.first;
    await channel.send('hi');
    return reply;
  });
  print(echoed);
});
```

### Host broadcast

A `hostOnly` port with `DwiPortListeners.broadcast` delivers each message to
every host listener. Look the port up again with `Dwi.port` to get a second
listener.

```dart
final local = Dwi.createPort(
  'status',
  scope: DwiPortScope.hostOnly,
  listeners: DwiPortListeners.broadcast,
);

final first = local.messages.first;
final second = Dwi.port('status')!.messages.first;
await local.send('starting worker');
print(await Future.wait([first, second])); // [starting worker, starting worker]
```

### Diagnostics and cleanup

`capabilities`, `poolState` and `metrics` report what the backend supports and
what the pool is doing. Close the ports you created, then close Dwi. Passing
`drain: true` waits for tracked pool work to finish.

```dart
print((await Dwi.capabilities()).toMap());
print(Dwi.poolState());
print(Dwi.metrics());

await echo.close();
await local.close();
await Dwi.close(drain: true);
```

The full program with all of these features is
[dwi_advanced.dart](https://github.com/SoundSliced/dart-web-isolates/tree/main/packages/dwi/example/dwi_advanced.dart).

## Port rules

A `hostOnly` port delivers messages in the host. A `workers` port sends host
messages to its bindings and delivers worker replies to host listeners. Open
the port and bind it before sending. Subscribe before expecting a reply, and
await sends to respect backpressure. Close a binding to detach one worker and
close the port to end all its listeners and bindings.

For one temporary exchange, use a scope. The scope creates the port, closes
it when the callback returns or throws, and never adopts a port that is
already open under the same name (a duplicate throws
`DwiChannelStateException` and the first port stays open).

Host-only, with no worker:

```dart
final status = await Dwi.withPort('status', (port) async {
  final received = port.messages.first;
  await port.send('ready');
  return await received;
});
```

Bound to a worker you choose. The port is bound before the callback runs. The
worker must confirm its listener is installed before the first send, because
the binding acknowledgement only means the channel is open. Pass the port name;
the worker looks up the reserved channel `port:<name>`:

```dart
final response = await DwiWorker.using((worker) {
  return worker.withPort('echo', (port) async {
    final ready = await worker.run<bool>('listenForEcho', port.name);
    if (!ready) throw StateError('Echo listener failed to start');
    final reply = port.messages.first;
    await port.send('hello');
    return await reply;
  });
});
```

If the worker stops or the binding fails while the callback waits, the scope
fails with a typed error (`DwiWorkerClosedException`, `DwiWorkerFailedException`
or `DwiChannelClosedException`). If the callback throws, its error is the
result. Closing the port during the callback ends it early and cannot cancel
work the callback already started. See
[`examples/scoped_port`](../../examples/scoped_port) (ADR-033).

Use the explicit lifecycle above for shared, long-lived, or multi-worker ports.
Close a port you created yourself; a scope closes only the port it created.

## Choose an API by workload

| Workload | API and example |
| --- | --- |
| Run independent tasks | Use generated `DwiTasks` methods or `Dwi.run`. Configure pool size, limits and timeouts with `Dwi.configure` before dispatch. |
| Choose a registered function at runtime, pass records or enums, or return progress as a stream | Use `DwiFunctions.run` and generated stream proxies in the [automatic worker example](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/automatic_worker). Use `Dwi.runStream` for a task registered by name. |
| Start with fresh worker state | Call `Dwi.runFresh`. |
| Keep worker-owned state across calls | Use `DwiWorker.using` or pair `spawn` with `close`. See the [stateful worker](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/stateful_worker). |
| Cancel a task | Use `Dwi.runCancellable` or `worker.runCancellable`. Attach an error handler to `result` before cancelling. See [cooperative cancellation](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/cooperative_cancel) for the worker token and grace period. |
| Pause dispatch or check a dedicated worker | Use `Dwi.pause`, `Dwi.resume` and `worker.ping`. See [dispatch controls](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/dispatch_control). |
| Inspect shutdown or recover a dedicated worker | Read `state`, `isUsable`, `stopReason` and `stops`. See the [stop observer](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/stop_observer) for restart and stop handling. |
| Exchange messages with one worker or relay between two workers | Use `worker.openChannel` and `DwiWorker.link`. See the [worker link](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/worker_link). Use `sendBytes` with `DwiTransferableBytes` for transferable binary payloads. |
| Route messages by name | Use `Dwi.createPort`, `Dwi.port` and `worker.bindPort`. See the named-port examples above. |
| Inspect backend and pool activity | Read `Dwi.capabilities()`, `Dwi.poolState()` and `Dwi.metrics()`. Enable metrics in `DwiConfig`. |
| Shut down | Use `Dwi.close(drain: true)` to drain tracked pool work and explicitly close dedicated workers and named ports when their owners are done. |
| Use a Wasm worker | Follow the [Wasm example](https://github.com/SoundSliced/dart-web-isolates/tree/main/examples/wasm_worker) for build target, runtime config, MIME types and CSP. Host and worker compilation targets are separate. |
| Run a typed batch in Flutter | See [dwi_flutter](https://pub.dev/packages/dwi_flutter). |

[Source and issue tracker](https://github.com/SoundSliced/dart-web-isolates)
