# DWI 1.4.0 release notes

Date: 2026-12-11. Minor release. Additive API, plus one behaviour change for native code:
native concurrency is now bounded (see below). No protocol change, so worker artefacts need no rebuild.

## What changed

- **Native concurrency is bounded (ADR-038).** `Dwi.run` on native used to start one isolate
  per call with no limit. It now uses `DwiConfig.maxWorkers` slots (default 4), a first-come
  queue of `maxQueuedTasks`, and `queueTimeout`, matching the web pool. If you relied on more
  parallel isolates, raise `maxWorkers`.
- **Native results return without a copy (ADR-039).** The isolate hands its result over with
  `Isolate.exit`. Measured on a 64 MB result: median 72.2 ms → 59.2 ms.
- **`Dwi.recommendedMaxWorkers()` (ADR-040).** Suggests a worker count from the processor count.
  It is a helper only; the default is unchanged.
- **Latency percentiles (ADR-041).** `Dwi.metrics()` reports `p50CallTime` and `p99CallTime`
  over the last 1024 calls when `DwiConfig.metrics` is on.
- **`computeParallelCancellable` (ADR-042).** A batch helper in `dwi_flutter` that cancels the
  unfinished calls after the first failure.

## Verification

- `packages/dwi_native/test/native_admission_test.dart`: concurrency bound, full queue, queue
  timeout, cancel while queued, 32 MB result.
- `packages/dwi/test/recommended_workers_test.dart`, `latency_percentiles_test.dart`.
- `packages/dwi_flutter/test/compute_parallel_cancellable_test.dart`.
- Browser behaviour is unchanged by this release, because the web pool already had these limits.
