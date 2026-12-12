# Plan: improving `dwi` with ideas from `aether_thread`

Status: items A–E implemented in 1.4.0 (ADR-038 to ADR-042); F–I not implemented. Written 2026-12-11 against `dwi` 1.3.1
(`packages/dwi*`). Source compared: <https://github.com/Manish1Pandey/aether_thread>
v0.1.2 (0 stars, 5 commits, unverified publisher).

Read first: `AGENTS.md`, `docs/architecture.md` (ADR format, last ADR is 037),
`docs/limitations.md`. Every change below gets its own ADR (038+), tests,
`CHANGELOG.md` entry and release note, following the existing repo practice.

## 1. Verdict

`dwi` is already stronger than `aether_thread` on the web: aether's web backend
runs every task **on the UI thread**, one per event-loop turn, with no Web
Workers, so it gives no parallelism and still blocks frames. Nothing in aether's
web backend should be copied.

The useful ideas are on **native** and in **scheduling / Flutter integration**:

| # | Idea from aether | Gap in dwi today (verified) | Platforms | Priority |
|---|---|---|---|---|
| A | Bounded worker pool on native | `NativeBackend.run` spawns one isolate per call and ignores `maxWorkers`, `maxQueuedTasks` and `queueTimeout` (`dwi_native/lib/src/native_backend.dart`, only use of `maxWorkers` is in `poolState`). 1000 calls = 1000 isolates. | native | **High** |
| B | `Isolate.exit` for one-shot results | `_isolateMain` returns results with `job.reply.send(...)`, which copies the result. The isolate is single-use, so `Isolate.exit(port, msg)` can transfer it without a copy. | native | **High** |
| C | CPU-based default worker count (`max(1, cores − 2)`) | `DwiConfig.maxWorkers` is fixed at 4. | all | Medium |
| D | Latency percentiles in stats (p50/p99/max, bounded ring of 1024 samples) | `DwiMetrics` has total and max call time only. | all | Medium |
| E | Group cancellation in batch maps | `computeParallel*` (dwi_flutter) cannot cancel the rest of a batch after the first failure; their doc says so. | all | Medium |
| F | Lifecycle-aware pausing | `Dwi.pause()/resume()` exist but nothing ties them to `AppLifecycleState`. | Flutter, all | Low |
| G | Frame-aligned, coalesced result application (`scheduleFrameCallback`, keyed supersede) | No helper to feed `runStream` / port messages into the UI once per frame. | Flutter, all | Low |
| H | Task priorities with aging | Web pool waiters and handle queue are strict FIFO. | all | Low (needs API decision) |
| I | Throttled progress reporting (~16 ms) | Possible today via `runStream`, but no helper or convention. | all | Low |

**Do not adopt:**
- Main-thread execution on web (contradicts dwi's "no main-thread fallback" rule).
- aether's FFI shared-memory grid. The web equivalent (`SharedArrayBuffer`)
  needs cross-origin isolation (COOP/COEP headers); treat it as research, not
  this plan.
- Inline execution of nested calls inside a worker.
- A pooled `workerInit` hook: dedicated `DwiWorker` handles already cover warm
  state, and native `Dwi.run` uses fresh isolates, so init would run every call.

Note: the aether report is based on its README, public API and bridge/stitcher
sources; its pool implementation file was not read, so treat its claims about
aging and watchdogs as design ideas, not proven code.

## 2. Work items

Do them in order A → B → C → D → E. F–I are optional; do them only if the owner
says so. Each item is independent and should land as its own commit/PR.

### A. Bound native `Dwi.run` concurrency (ADR-038)

Goal: native `Dwi.run`, `runCancellable`, `runStream` (if routed through the
same backend) honour `maxWorkers`, `maxQueuedTasks`, `queueTimeout`, exactly as
the web pool does. Keep **one fresh isolate per call** (it preserves the ADR-010
kill-on-cancel/timeout semantics); only admission is limited.

Files: `packages/dwi_native/lib/src/native_backend.dart`.

Steps:
1. Add a FIFO waiter queue (`ListQueue<_Waiter>`) and a running counter, modelled
   on `_acquire` / `_drainWaiters` in `packages/dwi_web/lib/src/web_backend.dart`.
2. In `_execute`, before `Isolate.spawn`, await a slot:
   - running < `maxWorkers` and no waiters → take it;
   - waiters ≥ `maxQueuedTasks` → fail with the same
     `DwiUnsupportedException('task queue is full (N waiting)')` text as web;
   - else wait, with `queueTimeout` → `DwiTimeoutException` (same message as web).
3. `taskTimeout` must start only after the slot is acquired (match web).
4. Release the slot in the existing `finally` path for every outcome (success,
   error, timeout, cancel, spawn failure). Then wake the next waiter.
5. Cancelling a queued call removes its waiter and settles with
   `DwiCancelledException` without spawning.
6. `close()` fails all waiters immediately (as web does).
7. Update `poolState()` so `queued` reports the real waiter count.
8. Update the `idleTimeout` doc comment in `dwi_core/lib/src/config.dart` only if
   its wording about native becomes wrong.

Tests (`packages/dwi_native/test/`): N > maxWorkers concurrent calls never exceed
maxWorkers live isolates (count via a registered task that increments/decrements
a counter sent back through a port, or via `poolState()`); queue-full error;
queue timeout; cancel while queued; close while queued; FIFO order.

Risk: behaviour change for native users relying on unbounded parallelism →
mention in release notes; default `maxWorkers = 4` now limits native.

### B. Return native one-shot results with `Isolate.exit` (ADR-039)

Files: `packages/dwi_native/lib/src/native_backend.dart` (`_isolateMain`).

Steps:
1. In the success and failure branches, close `control`, then replace
   `job.reply.send(msg)` with `Isolate.exit(job.reply, msg)`.
2. Leave the first `[null, control.sendPort]` message as a plain `send`.
3. Confirm the host listener still treats a dead isolate correctly (no
   `onExit`/`onError` race that converts a delivered result into a crash).
4. Do **not** change `native_worker_handle.dart` (persistent isolates must not exit).

Tests: existing native suite passes; add a test returning a large `Uint8List`
(e.g. 64 MB) and a `DwiTransferableBytes` result; add one for an error result.
Optional benchmark under `benchmarks/` comparing before/after for a 64 MB result.

### C. Recommended worker count helper (ADR-040)

Do not change the `const DwiConfig()` default (breaking). Add:

```dart
/// max(1, cores - 2), capped at [cap].
static int recommendedMaxWorkers({int cap = 8});
```

- native: `Platform.numberOfProcessors`;
- web: `navigator.hardwareConcurrency` (fallback 4 if 0/undefined).

Put the platform lookup behind the existing conditional-import pattern used by
`dwi/lib/src/backend_web.dart` / `backend_native.dart`. Document usage:
`Dwi.configure(DwiConfig(maxWorkers: DwiConfig.recommendedMaxWorkers()))`.
Tests: result ≥ 1 and ≤ cap on the VM; browser test on web.

### D. Latency percentiles in `DwiMetrics` (ADR-041)

Files: `packages/dwi_core/lib/src/metrics.dart`, `packages/dwi/lib/dwi.dart`
(`_settleCall`, `metrics()`).

Steps:
1. Keep a fixed-size ring buffer (1024 `int` microsecond samples, a
   `Int64List` + index) only when `DwiConfig.metrics` is true.
2. Add nullable fields `p50CallTime`, `p99CallTime` to `DwiMetrics`
   (null when no samples). Compute on `metrics()` by copying and sorting.
3. Keep the existing fields unchanged; update `toString`.

Tests: extend `packages/dwi/test/metrics_test.dart` (known durations → expected
percentiles); `metrics_off_test.dart` stays zero-cost (no buffer allocated).

### E. Cancellable batch helper (ADR-042)

Files: `packages/dwi_flutter/lib/src/compute_parallel.dart`, export in
`packages/dwi_flutter/lib/dwi_flutter.dart`.

Add, without changing the two existing functions:

```dart
Future<List<O>> computeParallelCancellable<I, O>(
  DwiCancellableTask<O> Function(I input) start,
  List<I> inputs, {
  int concurrency = 4,
});
```

Same admission logic as `computeParallelBounded`; on first failure call
`cancel()` on every admitted, unfinished task, stop admission, rethrow the first
error. Usage: `computeParallelCancellable((x) => Dwi.runCancellable<int>('t', x), xs)`.
Tests: mirror the bounded tests plus "a failure cancels in-flight tasks"
(assert they settle with `DwiCancelledException`).

### F–I (optional, confirm with owner before starting)

- **F. `DwiLifecycle.attach()`** in `dwi_flutter`: an `AppLifecycleListener` that
  calls `Dwi.pause()` on `hidden`/`paused` and `Dwi.resume()` on `resumed`.
  Opt-in; returns a disposer. Open question: should running `taskTimeout`
  timers also pause (aether does)? That touches both backends — decide first.
- **G. `DwiFrameBatcher<K, V>`** in `dwi_flutter`: `add(key, value)` keeps only
  the latest value per key, flushes once per frame via
  `SchedulerBinding.instance.scheduleFrameCallback`, and falls back to
  `Timer.run` when frames are disabled. Intended for `runStream` / port results.
- **H. Priorities with aging**: requires a new entry point because `Dwi.run`
  uses an optional positional parameter (Dart forbids adding named ones next to
  it). Proposal: `Dwi.runWith<R>(String task, Object? input, {DwiPriority priority, Duration? timeout})`.
  Web pool and native waiter queue (from A) become three queues; a waiter is
  promoted one level every 250 ms. API naming is the owner's decision.
- **I. Progress convention**: a worker-side `DwiProgress.report(double)` that
  emits through the existing `runStream` channel at most every 16 ms (always
  forwards 1.0), and a host helper `Dwi.runWithProgress`. Needs a protocol
  review (`docs/protocol.md`), so it is the most expensive item.

## 3. Definition of done (per item)

- ADR added to `docs/architecture.md`; `docs/limitations.md` updated if a
  limitation is removed or added.
- Unit tests pass for every touched package (`dart test` in each package);
  browser tests for web-affecting items (C, D on web, H).
- `dart analyze` clean; no changes outside the files the item names.
- `CHANGELOG.md` + release note; version bump decided by the owner.
