# Validation protocol for larger tuning efforts

`templates/06` is enough for one rewrite. When several candidates, repeated timings and an evidence trail are involved, these rules keep the conclusions honest. They come from multi-week tuning projects where some rewrites looked faster on a hypothesis and turned out slower when measured.

## Isolation

- Never execute operational extract, load or process procedures to test them: they change stage, control or model state. Inline their read logic into session-local temp tables instead.
- No permanent DDL, source DML, statistics updates, cache flushes, plan forcing, job runs or configuration changes are part of a test. An index or default on a session `#temp` table is test preparation, not a production change.
- Run variants one after another. Concurrent production load is not controlled, so don't call sub-second differences or broad ranges stable gains.

## Three separate verdicts

1. **Correctness on a specified input:** complete typed rows match as multisets (NULLs and duplicate counts included), and inserts obey the real target's shape.
2. **Performance for a specified scenario:** report the number of repetitions, median, min and max, CPU and logical reads, on the same fixed input and a fixed clock.
3. **Deployment readiness:** neither a correctness pass nor a timing win authorizes deployment. Full volume, production indexes and statistics, orchestration, concurrency and rollback are separate questions.

## Result labels

| Label | Means |
|---|---|
| `PASS_CAPTURED_INPUT` | Every comparison matched on a frozen or synthetic input, and neither path failed. Not a proof for all inputs |
| `MATCHED_LIVE_READS` | Sequential live reads matched |
| `LIVE_DIFFERENCES` | Investigate on frozen input. Source drift is a possibility, not a reason to dismiss the difference |
| `PASS_EXISTING_SNAPSHOT` | One old/new pair inside a snapshot transaction on databases that already had snapshot isolation on (PLAYBOOK §5.11). Correctness only: changed read semantics keep it out of timings |
| `INCONCLUSIVE` | Timeouts, setup caps, missing comparisons, harness failures |

A **timeout is a censored result**: never put it into a median as if it finished at the limit, and never compare partial output. A lock timeout (error 1222) is not an execution timeout. Keep every raw attempt, including failed plumbing.

## Comparison contract

- Clone the target with `SELECT TOP (0) … INTO`, which copies types, lengths, precision, scale, nullability and collation. Reproduce its clustered key, uniqueness and defaults. Compare **all** columns. Stop and adapt the harness if the target has an identity column or a sequence default.
- Group all typed columns with `COUNT_BIG(*)` per complete row and compare both directions with `EXCEPT`, including the count. Compare strings as `varbinary(max)`. Hashes and row counts alone are not the equality test.
- A cloned target is not the whole operational behavior: CHECK constraints, unique nonclustered indexes, foreign keys and triggers are not copied. Review them before deployment.
- A fixed clock is an experimental control. Don't deploy a change that merges separate time evaluations of the original code just because tests with one clock passed.

## Measurement

- Time setup (source capture, common preparation) separately from the measured transformation.
- Treat the first execution as a warm-up, not a cold-cache measurement. Alternate old/new and new/old. Don't pool scenarios, evidence levels or days.
- Elapsed time is the client stopwatch for the server-side `INSERT #out`. Take CPU and reads as deltas of the connection's own session counters, and keep the `STATISTICS IO/TIME` text.
- SET options (`ARITHABORT`, `ANSI_WARNINGS`, …) are part of the plan-cache key, and filtered indexes need specific settings. Record them, and keep runs with different settings apart.

## Inputs

- **Synthetic fixtures** are deterministic and replayable: absent parents, NULLs, unknown mappings, duplicate joins, date boundaries, string conversions, missing keys, delete markers. They prove semantics, not speed. Use the real column types, including overflow cases.
- **Frozen real inputs** are captured once per session, with complete child rows for each selected parent (abort rather than truncate). Copies have fresh statistics and a different layout, so they are not a full-volume benchmark. Capture across databases is not atomic: the claim is equality on the captured values.
- Real rows are not exported; they vanish with the session. Keep the selection SQL, input counts, clock, environment and definitions instead.

## Provenance

- Record a hash of each source definition and check it against the live definition before new tests.
- Save every executed SQL (expanded), setup SQL, raw errors and comparison results, plus a ledger that normalizes results without editing raw evidence.
- A runner that exits with code 0 only finished its loop. Read the status, correctness and censored executions of each candidate.
