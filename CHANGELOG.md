# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.4.0] - 2026-12-11

Native concurrency bounds, faster native results, and small helpers (ADR-038 to ADR-042).

### Changed (behaviour)

- **Native `Dwi.run` honours `maxWorkers`, `maxQueuedTasks` and `queueTimeout`.** Calls beyond
  `maxWorkers` (default 4) wait in a first-come queue instead of starting unbounded isolates
  (ADR-038). Raise `DwiConfig.maxWorkers` to keep the previous fan-out.
- Native task results return through `Isolate.exit`, which avoids a copy of the result (ADR-039).
  Measured: 64 MB result median 72.2 ms → 59.2 ms (7 runs, Dart 3.14.0, macOS arm64).

### Added

- `Dwi.recommendedMaxWorkers({int cap = 8})`: one worker per processor, minus two (ADR-040).
- `DwiMetrics.p50CallTime` and `DwiMetrics.p99CallTime`, nearest-rank over the last 1024 calls (ADR-041).
- `computeParallelCancellable` in `dwi_flutter`: bounded batch that cancels unfinished calls on failure (ADR-042).

### Versions

- All eight packages are version-aligned at 1.4.0. Internal dependency lower bounds are `^1.4.0`.

## [1.3.1]

- `dwi` and `dwi_web` document Wasm host builds, HTTP header requirements, and web task payload limits.
- `dwi_web` reports cyclic raw payloads as `DwiSerializationException` with the offending path.
- All eight packages are version-aligned at 1.3.1; `dwi_builder` also extends its
  browser payload fixture to the payload boundary and isolation checks.

## [1.3.0] - 2026-11-19

Developer-experience additions (ADR-034 to ADR-036). Additive; no existing API changes and no protocol change.

### Added

- `DwiWorker.withChannel` and `DwiWorker.withLink`: scoped channels and links that close on exit (ADR-035).
- Generated proxies apply the build-selected worker path and backend (`Dwi.useGeneratedWorker`, ADR-037). An explicit `Dwi.configure` wins.
- `DwiTasks.withWorker` and `DwiDedicatedTasks`: generated typed calls on one dedicated worker (ADR-036).
- `computeParallelBounded` in `dwi_flutter`: bounded batch helper with ordered results (ADR-034).

### Documentation

- Clean-checkout Flutter build path and CLI scope in `dwi_builder` and the root README.

## [1.2.0] - 2026-11-19

Scoped ports (ADR-033). Additive; no existing API changes and no protocol change.

### Added

- `Dwi.withPort(name, body)` creates a host-only port for one callback and closes it
  on every exit path. `DwiWorker.withPort(name, body)` binds that port to the handle
  before the callback runs.
- A duplicate open name throws `DwiChannelStateException` and never closes the first port.

### Fixed

- A worker stop or failure now fails a port binding even while the host listener is
  paused by backpressure.

## [1.1.1] - 2026-11-17

Documentation only. The pub.dev README of each package shows its basic and advanced examples inline. No API, protocol or behaviour change.

## [1.1.0] - 2026-11-17

Named ports: an emulated port layer over the existing channels (ADR-032). Additive;
no existing API changes and no protocol change, so worker artefacts need no rebuild.

### Added

- `Dwi.createPort`, `Dwi.port`, `DwiPort`, `DwiPortScope` (`hostOnly`, `workers`),
  `DwiPortListeners` (`single`, `broadcast`) and `DwiWorker.bindPort` returning
  `DwiPortBinding`. Worker task code reaches a bound port with
  `DwiWorkerChannels.find('port:<name>')`.
- Ports carry copied values (`send`) and transferable bytes (`sendBytes`).

### Notes

- Broadcast and single listeners both make a sender wait for a full listener queue;
  no message is dropped.
- Port names are at most 58 characters.

## [1.0.0] - 2026-11-15

First stable release. The supported API and its compatibility promise are in
`docs/architecture.md` (ADR-031) and `docs/release-notes-1.0.0.md`.

### Added

- `dartdoc` on every exported member of `dwi` and `dwi_core`.
- `DwiConfig.requireWorkerScript` refuses `blob:`, `data:` and `javascript:` worker
  URLs with a typed startup error (ADR-006, critical review S9).
- Platform compatibility columns and the final reports in `docs/FINAL_*.md`.

## [0.11.0] - 2026-11-15

### Added

- Tasks with several required positional parameters. They travel as one record
  and the generated proxy keeps the separate parameters (ADR-029).
- Functions passed by name to `DwiFunctions.run`, `run0`, `stream` and `stream0`
  are discovered without `@DwiTask` when they are top-level or static functions
  of this package. Closures are a recorded no-go (ADR-030).

### Changed

- `docs/limitations.md` numbering: duplicate items 19 and 29 renumbered to 56
  and 57; limitation 8 describes the new discovery and parameter rules.

## [0.10.0] - 2026-11-14

### Toolchain

- Research and implementation use Dart 3.15.0-133.0.dev, installed at
  `~/Development/dart-sdk-3.15.0-dev`. Flutter 3.50.0 runs its own embedded Dart
  3.14.0; Flutter cannot be pointed at another Dart, so Flutter measurements are
  labelled 3.14.0. Package constraints stay `^3.13.0`, so published consumers
  are unaffected.
- Benchmarks re-run on the new toolchain (browser matrix Chrome 157.0.8103.78
  and Safari 26.5, JS-vs-Wasm worker); results are new dated sections in
  `docs/benchmarks.md` and `docs/browser-matrix.md`. Earlier numbers are kept
  with their own version stamps.

### Flutter helpers and examples (ADR-025)

- New package `dwi_flutter` with `computeParallel(task, inputs)`: one call per
  input on the shared pool, results in input order, the first error fails the
  call. Pure Dart; it does not depend on Flutter.
- Runnable examples `examples/flutter_counter` and `examples/flutter_jank_demo`.
  The jank demo compares the main thread, `computeParallel` and Flutter's
  `compute()`. Empty example directories were removed.

### Call metrics and pool state (ADR-026 G1, G2)

- `DwiConfig(metrics: true)` and `Dwi.metrics()` return a `DwiMetrics` snapshot:
  started, completed and failed `Dwi.run` calls, total and maximum call duration,
  and bytes sent as `DwiTransferableBytes`. Off by default.
- `Dwi.poolState()` returns a `DwiPoolState`: `maxWorkers`, queued calls, and
  each live worker's `busy` and `failed` flags. On native, workers are the running
  calls and `queued` is 0.

### Protocol version check (ADR-026 G3)

- The host fails a worker's startup when its `ready` message reports a protocol
  version other than the host's, or no version at all. Previously the version was
  reported but not checked.

### Tests and continuous integration

- `.github/workflows/ci.yml` runs format, analyze and VM tests for every package
  on Dart 3.15.0-133.0.dev. The first run on GitHub has not been seen yet.
- Packages were formatted with `dart format`; no behaviour change.

### Pausing dispatch and ping (ADR-028)

- `Dwi.pause()`, `Dwi.resume()` and `Dwi.isPaused`: hold new pooled and fresh
  calls (generated proxies included) and dispatch them in order on resume.
  Held calls obey `maxQueuedTasks` and `queueTimeout`, can be cancelled, are
  failed by `close()` and run by `close(drain: true)`.
- `DwiWorker.ping({timeout})` / `DwiWorkerHandle.ping`: round-trip time to a
  dedicated worker's event loop; `DwiTimeoutException` while a synchronous
  task holds it, without failing the handle.

### Cooperative cancellation (ADR-027)

- `DwiConfig.cancelGracePeriod`: cancelling a running pooled call signals
  `DwiCancelToken.current` in the task and terminates the worker only if the
  task has not stopped when the period ends. A web worker whose task stops in
  time is reused. Off by default; without it cancellation terminates at once.
- `DwiCancelToken` (`isCancelled`, `whenCancelled`, `throwIfCancelled`),
  exported from `package:dwi/dwi.dart` and `package:dwi_core/dwi_worker.dart`.
- Fixed: cancelling a native call while its isolate was still spawning could
  raise an unhandled `DwiCancelledException`.

### Idle retirement and draining close (ADR-024)

- `DwiConfig.idleTimeout` retires pooled web workers that stayed idle that
  long; the next call starts a replacement. Off by default.
- `Dwi.close(drain: true)` refuses new pooled and fresh calls, lets the ones
  already started settle, then closes. `Dwi.close()` is unchanged.

### Links between handles (ADR-023)

- `DwiWorker.link(a, b, name)` connects channel `name` in two handles; task
  code in each worker uses `DwiWorkerChannels.find(name)`. Returns a `DwiLink`
  with `done`, `isClosed` and `close()`.
- Link channels acknowledge a message when the reader takes it
  (`ackOnConsume`), so a slow reader paces an awaiting writer instead of making
  its sends fail. Ordinary channels are unchanged.
- New example: `examples/worker_link`.

## [0.9.0] - 2026-11-13

Minor release. New public API: registered static function selection
(`DwiFunctions`), generated payload types (`@DwiPayload`, enums, `DateTime`,
`Duration`, `BigInt`, `Uri`, records) and tasks returning `Stream<T>`
(`Dwi.runStream`, `DwiStreamTask`). Existing APIs, the protocol (v2) and
generated code for previously supported types are unchanged; rebuild workers
with `dart run dwi_builder:dwi build`. Release review:
`docs/release-notes-0.9.0.md`.

### Stream tasks (ADR-022)

- A `@DwiTask` may return `Stream<T>`. `DwiTasks.task(input)` returns a typed
  stream; `Dwi.runStream(name, input)` is the name-based form, and
  `DwiFunctions.stream`/`stream0` select by function.
- Each listen runs in a fresh worker or isolate; a slow listener pauses the
  producer through credit-based flow control; cancelling terminates the
  context; a task error arrives after the items sent before it.
- ADR-014 corrected: a full channel buffer rejects the send instead of
  delaying its acknowledgement, as the code always did.

### Payload types (ADR-021)

- Task inputs and results may be public enums, `DateTime`, `Duration`,
  `BigInt`, `Uri`, records and classes annotated with the new `@DwiPayload()`,
  alone or inside typed collections. The generator emits the encoders and
  decoders; existing types produce the same generated code as before.
- A record input passes several values to a task in one typed call, which is
  the supported replacement for capturing them in a closure.
- Invalid payload classes, private or non-`lib/` enums and the bare `Record`
  and `Enum` types are `DWI001` build errors with a source location.

### Registered static functions (ADR-020) and audit corrections

- Generated `DwiFunctions.run` / `run0` select registered static tear-offs
  through existing typed proxies; named APIs and transports are unchanged.
- Annotated public class static methods are supported with qualified task IDs
  and collision-checked `Class$method` proxy names.
- Native and 16 browser/compiler combinations verified, including typed result
  decoding on Wasm hosts, unknown-function rejection, remote errors, timeouts
  and startup failure. Earlier prototype coverage claims are corrected.
- Arbitrary closures remain unsupported. DWI-5 and DWI-6 are not raised.
- Annotated static methods of public non-generic enums are supported on the
  same terms as class static methods (`Enum.method`, proxy `Enum$method`).
- Audit corrections (2026-11-11): discovery now reports `DWI003` for every
  unsupported `@DwiTask` placement that was previously ignored without a
  diagnostic — extension and extension-type members, enum instance methods,
  constructors, fields, local functions, parameters and annotated type
  declarations — and rejects `external` top-level and static functions.
- Acceptance now covers `DwiUnsupportedException` for incompatible caller
  signatures on dart2js and dart2wasm hosts, `run0` rejection, `FutureOr`
  results, async/void/zero-input/nullable/renamed static methods, enum static
  methods, the protocol
  version and worker termination. Evidence stamps the annotation package and
  the whole acceptance suite; native acceptance writes its own stamped record.
- README status corrected from 0.7.0 to the published 0.8.1.
- The pool lifecycle contract test (timeout, overflow, close, startup failure,
  cancellation, transfer, heartbeat) now runs in Chrome, Safari, Firefox and
  Edge instead of Chrome only, and can write stamped evidence.
- Added a measured host-bundle-cost test for the generated registry.
- Fixed: on web, cancelling a pooled call while its worker was still starting
  returned `false` and the task then ran to completion. The call is now
  cancelled (`DwiCancelledException`), nothing is sent, and the started worker
  is kept for the next caller. Found by running the lifecycle contract in
  Safari, where startup outlasted the test's 200 ms wait; reproduced in Chrome.
- Added `docs/completion-plan.md`; stale "not in 0.7.0" wording for the Wasm
  worker backend now says it shipped in 0.8.0.

## [0.8.1] - 2026-11-10

Published to pub.dev on 2026-11-10 from `main` at `406a750`, in dependency order
(`dwi_annotations`, `dwi_protocol`, `dwi_core`, `dwi_native`, `dwi_web`,
`dwi_builder`, `dwi`), each verified before the next. All seven packages move to
`0.8.1` in lockstep.

The web runtime now settles missing worker assets as typed startup failures,
and the Flutter hook detects a `dwi.yaml` created after an earlier build.

### Changed

- Re-measured the fresh-build ordering gap on Flutter 3.47.6 / Dart 3.13.5
  per mode: first builds fail for `--release`, `--wasm` and `--debug`;
  `flutter run -d chrome` (debug) succeeds because the resident web runner
  awaits build hooks before its DDC compile. ADR-009 amended.
- Corrected two earlier observations: an app-root `hook/build.dart` does run on
  Flutter 3.47.6 when the app depends on `hooks` (still unordered relative to
  the compiler), and the earlier "did not run" claim no longer reproduces.
- `tooling/proxy_gate` now pins the checkout with a `pubspec_overrides.yaml`;
  without it the fixture cannot resolve against the published `dwi_builder`.

### Added

- `docs/upstream/flutter-web-hook-ordering.md`: prepared (not posted) proposal
  to order web build hooks before Dart compilation, with the 3.47.6 build-graph
  references, a disposable-SDK prototype (`BuildHooks(platform: HookPlatform.web)`
  in `Dart2WebTarget.dependencies`), two Flutter tool regression tests, and
  measured js/wasm results.
- `audit/evidence/flutter-fresh-build-ordering-2026-11-10.txt`.
- Limitations 51 and 52 record the original findings and the verified fixes.
- A real-browser regression covers missing JS and Wasm worker assets for pooled
  calls and dedicated handles. Browser test files run sequentially to avoid
  Safari WebDriver session contention.

### Fixed

- Guard worker-error details that browsers may omit, so a missing worker
  script settles with `DwiStartupException`.
- Track optional `dwi.yaml` as a Flutter hook input even when absent; creating
  it on an already-built app switches targets on the next build. While absent,
  Flutter reruns the hook to detect creation.
- `Dwi.close()` keeps the applied `DwiConfig`; the replacement backend is
  configured before the next call, so a closed pool cannot fall back to the
  default worker script.
- Correct the ADR-009 note about an app-root `hook/build.dart`: it does run when
  the app depends on `hooks`, but it is not ordered before the compiler.

## [0.8.0] - 2026-11-10

Published to pub.dev on 2026-11-10 from `main` at `fcb8af6`, in dependency order
(`dwi_annotations`, `dwi_protocol`, `dwi_core`, `dwi_native`, `dwi_web`,
`dwi_builder`, `dwi`), each verified before the next. All seven packages move to
`0.8.0` in lockstep.

### Added

- Opt-in dart2wasm worker backend (ADR-018), selected by
  `DwiConfig.workerBackend` / `DwiConfig.defaultWasmWorkerScript` or by
  `dwi.yaml: target: wasm`. The default remains the dart2js worker.
- `DwiWorkerBackend` in `dwi_core`, re-exported by `dwi`; the worker reports its
  compiler in the `ready` capabilities and the host rejects a mismatch.
- `dwi build --target=wasm`: a content-addressed `gen-<hash>/` generation plus a
  small atomically switched `worker.boot.mjs` entry, with per-file manifest
  digests and generation-aware `check`/`clean`.
- One target setting (`dwi.yaml`) shared by the Flutter build hook and the CLI.

### Changed

- The generated `int` decoder and the worker/host channel meta readers accept
  integral doubles, which a dart2wasm boundary yields.
- A Wasm build never deletes a published `gen-*` generation. A browser can keep
  the `worker.boot.mjs` it cached, and that bootstrap names one generation until
  it is revalidated, so retaining a generation is a deployment decision, not a
  build one (ADR-018, amended 2026-11-10). A build only removes abandoned
  `.dwi-wasm-*` temporary directories. `dwi clean` still removes every
  generation; a failed publication still leaves the previous entry usable.

### Compatibility

- Public task, proxy, handle, channel, transferable, cancellation, timeout,
  stop-observation and error contracts are unchanged on the JS path.
- The Wasm worker is opt-in and not the default. Deployment requires
  `application/wasm`, a JavaScript MIME for `.mjs`, same-origin assets, and a
  CSP with `worker-src` and `'wasm-unsafe-eval'`; unsupported configurations
  fail with a typed `DwiStartupException`.
- Measured in Chrome 157, Edge 157, Firefox 159 and Safari 26.5 for dart2js and
  dart2wasm hosts at `/` and `/sub/app/`.
- Deployment must upload generations before the entry and delete them last.
  Serve `worker.boot.mjs` with `no-cache` (or a lifetime shorter than the
  generation retention window) and `gen-*` files as immutable. A client whose
  cached bootstrap names a removed generation fails with a typed
  `DwiStartupException`; no client loads a mixed generation. Flutter 3.47.6's
  generated service worker caches nothing, so these are HTTP cache-header
  decisions.

## [0.7.0] - 2026-11-09

Published to pub.dev on 2026-11-09. All seven packages uploaded in dependency
order.

### Added

- `DwiWorker.stopReason` and `DwiWorker.stops` (ADR-017, DWI-4 increment 2):
  observe why a dedicated handle's context stopped, including an idle crash that
  no call observed. `stopReason` is `null` while the context is healthy and
  records one of `DwiWorkerStop.callerClosed`, `crashed`, `timedOut`,
  `cancelled` or `protocolViolation`; `stops` is a broadcast stream with one
  event per context generation. The first terminal cause wins, a failed
  `restart()` emits nothing, queued timeouts and remote task errors emit
  nothing, and the stream closes after the final event of `close()` (including
  `Dwi.close()`). Observation only: existing typed call, channel and startup
  errors are unchanged, no protocol message or new error type was added, and
  this is not `dart:isolate` `onExit`/`onError` parity.
  `examples/stop_observer/` shows the public usage. Verified on native and on
  three page loads in each of Chrome, Safari, Firefox and Edge.

### Fixed

- `DwiWorker.close()` no longer waits for a subscriber to process the final
  `stops` event. The event and stream completion are queued, so a paused or slow
  listener cannot hold worker teardown after the context is released; the event
  is still delivered before `done` when the subscriber resumes. This also covers
  `Dwi.close()`, a failed-then-closed handle and cancelling a paused
  subscription, and repeated `close()` stays prompt and idempotent.

### Changed

- The Firefox browser probe disables every per-process sandbox switch the
  installed build exposes, so the ADR-017 matrix can record Firefox instead of a
  blocked cell under this host.
- The hosted consumer fixture's opening comment now describes its actual default
  (`DWI_HOSTED_VERSION`, `0.6.0`) instead of the historical `^0.5.3`.

## [0.6.0] - 2026-11-08

Published to pub.dev on 2026-11-08 (`dwi_annotations`, `dwi_core`,
`dwi_protocol`, `dwi_native`, `dwi_web`, `dwi_builder`, `dwi`).

### Added

- `DwiWorker.using` (ADR-015): a scoped helper that spawns one dedicated
  handle, awaits the callback's `FutureOr<R>` value, and closes that handle on
  every path. Spawn failures propagate unchanged; closing inside the callback
  is allowed because `close()` is idempotent. The helper does not wait for
  unawaited work — on exit `close()` cancels it. `examples/scoped_worker/`
  shows the shape.
- `Dwi.runFresh` (ADR-016, DWI-4 increment 1): runs exactly one task in a fresh
  dedicated context and closes it before completing, so no worker-local state is
  shared between calls on either backend. Composed from `DwiWorker.using`; no
  backend or protocol change. `Dwi.run` keeps its pooled semantics.

### Fixed

- A double failure in a scope (callback throws, then `close()` throws) keeps the
  callback error as the returned future's error, unchanged, and appends the
  cleanup failure to that error's stack trace. It is no longer delivered through
  `Zone.current.handleUncaughtError`, which ordinary callers and plain
  `package:test` runs treated as an uncaught error.

### Changed

- All seven packages move to `0.6.0`; `dwi` requires the other DWI packages at
  `^0.6.0`. No backend or protocol change.

## [0.5.3] - 2026-11-08

Dependency and metadata patch for `dwi_builder` and `dwi_native`. No public DWI
API, handle, channel or protocol changes.

### Changed

- `dwi_builder` now depends on `analyzer: ^14.0.0` (resolved to 14.7.0), two
  majors ahead of the previous `^10.1.0`, which restores the pub.dev
  dependency-freshness points. Discovery was ported to the analyzer 14 API:
  AST `NamedExpression` is now `NamedArgument`, and
  `AnalysisContextCollection` no longer accepts `excludedPaths` (analyzer 14
  deprecates it in favour of `analysis_options.yaml` excludes; discovery already
  filters excluded files before handing paths to the analyzer). Discovery
  results, generated output, diagnostics and the public API are unchanged, and
  the builder suite passes against 14.7.0.
- The other six packages are version-bumped only.

### Fixed

- `dwi_native`'s description was 48 characters, below the 50-character minimum
  pub.dev analysis enforces; it is now 73. Metadata only; no code changes.

## [0.5.2] - 2026-11-07

Example-only patch. No public API, protocol or behavioural changes.

### Added

- `example/` in every package, so the pub.dev Example tab shows working usage
  of `dwi`, the annotation, the builder, the core abstractions, both backends
  and the wire protocol. This also completes the pub.dev points: the missing
  `0/10: Package has an example` was the only deduction at 0.5.1.

## [0.5.1] - 2026-11-07

Discovery-only patch. No public API, protocol or behavioural changes; the
`0.5.0` artefacts are otherwise identical.

### Changed

- All seven packages declare pub.dev `topics` (`isolate`, `concurrency`,
  `web-worker`, `wasm`) so they are reachable from topic listings rather than
  only by exact name.

### Fixed

- The repository URL was unreachable while
  `https://github.com/SoundSliced/dart-web-isolates` was private, which made
  pub.dev report `Repository URL doesn't exist` in the pub points analysis and
  left every package page with a dead source link. The repository is now public
  and the analysis re-runs against it with this release.

## [0.5.0] - 2026-11-06

Long-lived worker handles under ADR-013. All additive: `Dwi.run` keeps its
signature, pool behaviour and semantics.

### Added

- `DwiWorker.spawn()` with `run<R>`, `runCancellable<R>`, `state`, `isUsable`,
  `restart()` and `close()`. One handle owns one persistent isolate (native) or
  one dedicated Web Worker (web), independent of the `Dwi.run` pool.
- Worker-local state is retained between calls on one handle; separate handles
  have separate state. Losing the handle (close, timeout, crash, heartbeat
  failure, running cancellation) loses that state; `restart()` starts fresh and
  never replays work.
- `DwiWorkerState` (`created`, `starting`, `ready`, `closing`, `closed`,
  `failed`) and typed errors `DwiWorkerClosedException`,
  `DwiWorkerFailedException`, `DwiWorkerStateException`.
- `DwiBackend.spawnHandle()` for backends; backends track live handles so
  `Dwi.close()` releases them.
- Contract tests across native, the `dwi` facade, and Chrome, Safari and Firefox
  (three page loads per engine from one shared assertion list), including
  timeout, crash, malformed message, heartbeat, cancellation, queue bounds and
  queue deadline, and restart settlement. All four engines now have a measured
  result: Chrome, Safari, Firefox and Edge pass three page loads each
  (`docs/browser-matrix.md`).
- `examples/stateful_worker/` and a committed native benchmark comparing handles
  with `Dwi.run` for retained-state work (`benchmarks/native_handle/`).
- DWI-3 channels (ADR-014): `DwiWorker.openChannel(name)` returns a named duplex
  `DwiChannel` with a single-subscription `messages` stream, `send`, `sendBytes`
  and `close`. Task code inside the worker finds the same channel with
  `DwiWorkerChannels.find(name)`. Delivery is FIFO per channel, sends complete
  when the peer enqueues them, and the acknowledgement window is bounded by
  `DwiConfig.channelBufferSize` (default 64): a full receiver rejects a send with
  `DwiChannelBufferException` instead of dropping or buffering without bound.
  Typed `DwiChannelStateException` and `DwiChannelClosedException` cover misuse;
  channels never survive `close()` or `restart()`.
- Channel coverage: `dwi_core` endpoint semantics, `dwi_web` dispatcher, real
  `dwi_native` isolate round trips incl. transfers, crash, restart and close, and
  the browser handle matrix in Chrome, Safari, Firefox and Edge.

### Changed

- Web dedicated handles fail on a non-object inbound message instead of leaving
  the call to time out.
- Protocol v2 adds the channel message types and advertises
  `ready.meta.capabilities = {protocolVersion: 2, channels: true}`. Existing
  worker artefacts must be rebuilt (`dwi build`); a v1 artefact is rejected with
  `DwiUnsupportedException` rather than silently lacking channels.
- Channel messages carry a per-channel generation, so closing and reopening a
  name cannot route a late reply into the new channel.

### Documentation

- Release notes for 0.5.0: `docs/release-notes-0.5.0.md` (prepared; packages are
  not published yet).
- ADR-013 in `docs/architecture.md`; `docs/api-proposal.md`,
  `docs/compatibility-matrix.md`, `docs/limitations.md` and
  `docs/benchmarks.md` updated for the handle contract and measurements.
- Fresh typed-proxy build ordering re-measured on Flutter 3.47.6 with a writable
  SDK; `tooling/proxy_gate` reproduces the first-build failure and the
  succeeding second build, so the limitation cannot silently go stale
  (`audit/evidence/flutter-fresh-build-gate-2026-11-05.txt`).
- Worker replacement during development re-measured: a hot reload rebuilds the
  worker artefact but the live page keeps running the old worker; a hot restart
  or page reload is required. v0.5 does not replace a running worker
  automatically (ADR-009 amendment,
  `audit/evidence/flutter-worker-replacement-2026-11-05.txt`).
- ADR-014 defines DWI-3 channels; `docs/protocol.md` is protocol v2,
  `docs/api-proposal.md` carries the channel surface, and `docs/limitations.md`
  and `docs/compatibility-matrix.md` record what channels are not
  (`SendPort`/`ReceivePort` parity, broadcast, cross-channel ordering).

## [0.4.0] - unreleased

Cancellation, transferable bytes and crash detection, under ADR-010. All
additive: `Dwi.run` keeps its signature and semantics.

### Added

- `Dwi.runCancellable<R>(task, input)` returning `DwiCancellableTask<R>`
  (`result`, `cancel()`, `isDone`). Queued cancellation removes the waiter;
  running cancellation terminates the web worker or kills the native isolate.
  `DwiCancelledException` is delivered through `result` only, and `cancel()`
  never throws (ADR-010 §10.1).
- `DwiTransferableBytes`: binary payloads move instead of copying, for arguments
  and for values returned by the worker. Views that do not span their buffer are
  copied to exact size at construction; a successful send detaches the sender
  and a second send throws `DwiSerializationException` (ADR-010 §10.2).
- Heartbeat-based crash detection: idle workers are pinged, a worker that misses
  `DwiConfig.heartbeatMisses` consecutive pings is replaced lazily, and startup
  retries stay bounded (ADR-010 §10.3).
- `DwiConfig.heartbeatInterval` (5 s) and `DwiConfig.heartbeatMisses` (2).
- `DwiCapabilities.cancellation` (`none`/`queued`/`running`) and
  `transferables: true` on web.
- `dwi_builder` accepts `DwiTransferableBytes` as a task parameter and result.
- Committed browser harness `benchmarks/browser_matrix` with methodology, and
  Chrome evidence in `audit/evidence/browser-matrix-chrome-2026-11-04.json`.

### Changed

- The native backend now keeps an `Isolate.spawn` handle per call so a task can
  be cancelled and a timeout can kill the isolate instead of abandoning it.
- Web capability reporting: `transferables` is `true` (it was `false` while the
  copy-only path was the only one).

### Fixed

- A **dart2wasm application can now host DWI**. `flutter build web --wasm`
  packaged the worker correctly, but the app failed at the first envelope with
  `message.v must be an int` because an integral JS number can arrive as
  `double` across the wasm/JS boundary. `DwiEnvelope.fromMap` now coerces
  integral doubles for `v`, `id` and `error.taskId` and still rejects
  fractional numbers; measured in Chrome 156 on Flutter 3.47.6 stable.
- `dart compile js` companion files (`<temp>.deps`, `<temp>.map`) no longer leak
  next to the published worker or into `build/web`.
- Worker artefacts and generated files are published atomically, and builds for
  one project are serialized, so an overlapping CLI and Flutter hook build
  cannot lose the last valid artefact or publish stale outputs.

### Known limitations measured in this release

- **Flutter hot reload does not replace a running worker**: it rebuilds the
  artefact on disk, but the page keeps its existing `Worker`. Hot restart
  reloads the page and picks the new worker up, and in release mode neither key
  reloads the page at all. Measured on Flutter 3.47.6 stable with `-d chrome`
  and `-d web-server`; see `docs/limitations.md` §16.

## [0.3.1] - unreleased

Correctness and lifecycle pass over the automatic-worker pipeline. No public
Dart API was removed; `DwiConfig.queueTimeout` is additive (ADR-012).

### Added

- Generated proxies register their own native implementations, so
  `DwiTasks.foo(input)` runs on an isolate on the VM with no manual
  `Dwi.registerTask` (ADR-011).
- Generated, type-directed payload codecs for input (worker side) and result
  (proxy side): nullable and nested `List`/`Set`/`Map<String, V>`, typed data,
  and precise `DwiSerializationException` paths. Typed collections now
  round-trip in Chrome and on native.
- `DwiConfig.queueTimeout`: queue waiting is bounded separately from
  `taskTimeout` and `startupTimeout` (ADR-012).
- Manifest `artifactDigest`; `dwi check` rejects missing, truncated or corrupt
  worker artefacts and `dwi build` rebuilds them.
- Browser regression tests (Chrome via CDP) for collection conversion and for
  pool recovery after timeout, queue overflow, close, oversized payload and
  startup failure.
- Tests for generated native dispatch, imported-type compilation, artifact
  corruption, failed-compilation preservation, compiler-identity hashing,
  package-resolution invalidation, and watch over dependencies outside
  `--include`.

### Fixed

- `Uint8List`/imported and qualified types produced invalid generated source;
  types are now captured from the analyzer's resolved element model with
  deterministic, qualified imports.
- Generated proxies no longer raise `DwiUnknownTaskException` on the VM.
- Worker `close()` settles queued and in-flight requests promptly and is
  idempotent; a closed pool can be reconfigured and reused.
- `messageerror` is handled; terminated workers settle their pending requests;
  repeated startup failures are capped instead of restarting in a loop.
- Native task failures are delivered as `DwiRemoteException` with remote type
  and stack instead of leaking the remote error object.
- The worker hash now covers the selected compiler's identity, the DWI runtime
  and generator sources, and `package_config.json`; the watcher follows the
  dependency closure and rebuilds when inputs change during a build.
- Compilation publishes by rename, so a failed compile never overwrites a
  previously valid artefact.

### Known limitations

- Flutter 3.47.6 runs web build hooks concurrently with `dart2js`. A fresh
  project with no `lib/dwi_tasks.g.dart` can fail its first
  `flutter build web` before the hook writes the proxy; generate once with
  `dart run dwi_builder:dwi build` (or `dwi build --flutter-build`) first.
  Evidence: `audit/evidence/flutter-fresh-build-ordering-2026-11-04.txt`.

## [0.3.0] - unreleased

### Added

- `dwi_annotations` with the `@DwiTask({String? name})` marker.
- `dwi_builder` Flutter web build hook (`hook/build.dart`, ADR-009). With
  `dwi_builder` as a normal dependency, `flutter run -d chrome` and
  `flutter build web` generate and compile the worker automatically; no separate
  DWI command is required. Tested on Flutter 3.47.6.
- `dwi_builder`: analyzer-based discovery of annotated top-level functions,
  deterministic worker/proxy/manifest generation, `dart compile js`
  compilation, SHA-256 content-hash caching, and the
  `build`/`generate`/`check`/`watch`/`clean` CLI.
- `dwi_web` worker runtime (`DwiWorkerRuntime`, `DwiWorkerDispatcher`,
  `DwiWorkerTask`) for generated entrypoints, with VM-testable protocol
  dispatch.
- Typed generated proxies (`DwiTasks.calculatePrimes(input)`) and a generated
  worker manifest.
- Build-time diagnostics `DWI001`–`DWI010` for unsupported signatures,
  duplicate tasks, non-transferable types, non-worker-safe imports and
  compilation failures.
- `examples/automatic_worker`, verified in Chrome.
- `research/R013_RUNTIME_WORKER_COMPILATION.md`, ADR-008 and
  `docs/automatic-workers.md`.
- 20 `dwi_builder` tests, 8 worker-runtime tests, and facade/annotation tests.

### Changed

- `DwiConfig.workerScript` now defaults to `dwi/worker.dart.js`, matching the
  generated artefact; explicit configuration is optional.
- The `DwiTask` typedef is renamed `DwiTaskFunction`; `@DwiTask` is now the
  annotation exported by `package:dwi/dwi.dart`.
- `package:dwi` depends on and re-exports `dwi_annotations`.
- All packages now declare version `0.3.0`.

### Fixed

- Worker-pool callers queued behind a task no longer starve when a worker times
  out, fails to start, or crashes. Termination and failure now hand capacity to
  waiting callers and spawn replacement workers.
- A synchronous `postMessage` failure (for example `DataCloneError`) no longer
  leaves a worker slot permanently busy.
- Non-cloneable payloads (closures, class instances, enums, non-String map keys)
  now fail with `DwiSerializationException` in both directions instead of being
  silently delivered as `{}`.
- `WebBackend.capabilities()` reports `transferables: false`; v0.3 does not
  implement transfer semantics.
- Discovery rejects types that cannot round-trip in v0.3 (`List<int>`,
  `Map<String,int>`, `Set<int>`, classes, enums, `DateTime`, unknown interface
  types) instead of generating a proxy that fails at runtime.
- `dwi build --no-compile` no longer prints a manifest path as if a manifest had
  been written. Documentation now states that the manifest is a compilation
  output.

- `DwiConfig.maxPayloadBytes` is now enforced approximately by the host before
  sending and by the worker for results; oversized payloads fail with
  `DwiSerializationException` instead of crossing the boundary.

### Known limitations (v0.3)

- Plain `flutter build web` now triggers worker generation and compilation when
  `dwi_builder` is a normal dependency and Flutter exposes web build hooks
  (measured on Flutter 3.47.6). Older Flutter versions still need
  `dwi build`/`dwi build --flutter-build`.
- No closures, function tear-offs, `Dwi.run(fn)` or runtime compilation.
- No Wasm worker generation, hot reload of a running worker, or Flutter
  `compute()` integration.
- Only Chrome has been measured.

## [Unreleased]

### Added

- Repository scaffolding, governance documents and the engineering rules in
  `AGENTS.md`.
- Phase 0 evidence base: `docs/current-state-2026.md`, `docs/prior-art.md` and
  research reports R001–R010, grounded in `dart-lang/sdk` @ `e21f9245`, the local
  Flutter SDK, `package:web` 1.1.2, MDN sources and reproducible probes.
- `experiments/dart_worker_poc` (M001): Flutter Web demo comparing CPU work on
  the main thread against a Web Worker, with ticker-based frame measurement,
  headless `?auto=1` mode, raw evidence JSON and an error-propagation probe.
- `M001_FINDINGS.md` with the verdict **PASS WITH LIMITATIONS** (Chrome measured;
  Firefox/Safari/Edge unverified).
- `docs/architecture.md` (ADR-001…007), `docs/api-proposal.md`,
  `docs/protocol.md`, `docs/critical-review.md`, `docs/limitations.md`,
  `docs/compatibility-matrix.md`, `docs/dart-isolate-semantics.md`,
  `docs/serialization.md`, `docs/compiler-strategy.md`,
  `docs/upstream-strategy.md`, `docs/benchmarks.md` and
  `docs/browser-matrix.md`.
- Packages `dwi_protocol`, `dwi_core`, `dwi_native`, `dwi_web` and `dwi`:
  versioned envelopes, typed errors, task registry, isolate backend, pooled
  worker backend with startup/task timeouts, and a conditional-import facade.
- Unit tests for protocol, core, native and facade (29 tests), plus a browser
  integration test that exercises the protocol end to end.
- `examples/fibonacci` and a measured benchmark table.

### Known limitations

- Only Chrome 156 has been measured; Firefox, Safari and Edge remain unverified.
- Named precompiled tasks only; no closures or arbitrary functions.
- JS backend only; no Wasm worker.
- Worker compilation is a separate build step.
- `dart2wasm`, ports, cancellation and pooling policies are proposed, not
  shipped.

<!-- Packages are versioned independently and keep their own CHANGELOG.md. -->
