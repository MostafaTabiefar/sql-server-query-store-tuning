---
name: sql-server-query-tuning
description: Diagnose and fix slow SQL Server stored procedures, views, ETL steps and ad-hoc queries using Query Store and execution plans, then prepare output-equivalent rewrites with validation and rollback. Use when asked to optimize or tune a SQL Server query, procedure, view or ETL step, read a .sqlplan, or investigate Query Store.
---

# SQL Server query tuning

This skill is identical in `.claude/skills/` (Claude Code) and `.agents/skills/` (Codex); edit both together. It depends on files at the repository root, three directories above this file, so keep the repository together.

Read [AGENTS.md](../../../AGENTS.md) for scope and authorization, and [tool-limitations.md](../../../docs/tool-limitations.md) before using the deploy or validation helpers. Use [PLAYBOOK.md](../../../PLAYBOOK.md) selectively; don't load it all up front: §3 plans, §4 anti-patterns, §5 validation, §6 deployment, §7 tooling and sqlcmd gotchas.

## Choose the available mode

- **Files only:** inspect the supplied definitions, metadata, Query Store exports and plan XML. Prepare runnable diagnostic and validation scripts for the user. Name the missing evidence precisely; do not claim a live connection or executed checks.
- **Connected workspace:** read `CONNECTION.local.md` if present, confirm the intended server and database and the available tools, then run read-only diagnosis within the user's scope. Use Windows authentication.

## Workflow

1. **Back up** the current definition of every object you will touch into `defs/`, from supplied source or read-only `OBJECT_DEFINITION` queries.
2. **Rank by total cost** with `tools/qs_top_procs.sql` (procedures), or inspect runtime and waits with `tools/qs_query_runtime_waits.sql` (ad-hoc queries). Sort by `total_sec`, not avg. Keep the time window, `query_id`/`plan_id` and execution counts. If the time is mostly Network IO, the client is the bottleneck, not the plan.
3. **Get the plans** with `tools/export_plan.ps1 -PlanIds …` when connected, and read them with `python -I tools/plan_tree.py <file>.sqlplan`. Report only the lines that matter: rows read vs estimated, full-cardinality scans, memory grants, warnings, stale or low-sample statistics. Keep estimated plan data apart from actual execution evidence.
4. **Match the anti-pattern** (playbook §4) after reading the source metadata. The most common: a whole-table view with GROUP BY or window functions, filtered by the changed keys only at the end. Fix it with `#keys`, per-key temp tables and the final SELECT, plus `OPTION (RECOMPILE)`.
5. **Write the v2** as `05_<object>_v2.sql`, with each replaced step kept nearby as `--OLD|` comment lines. Preserve complete window partitions, row-removing joins, NULLs, duplicates, types, collation and time filters.
6. **Validate** with `templates/06_validate_old_vs_new.sql` (or `07_validate_bucketed_checksum.sql` for huge results) on stable, representative input plus one missing key, using session-local temp tables only. Compare both directions, row counts and duplicate multiplicities. Bucket checksums are screening, not proof. Record the tested scope, timings and differences actually observed.
7. **Propose** indexes and statistics in a separate `04_index_proposals.sql` for the DBA. Never execute them.
8. **Deploy** only with explicit authorization for the concrete server, database, object and action; don't ask again if it was already given. Review the full input and its `USE [database]` first. Run `tools/deploy_v2.ps1 -DryRun` (it connects to the server; it is not a sandbox), then without `-DryRun`. One object at a time, live definition saved first.
9. **Verify** with `templates/09_check_after_deploy.sql` after a few runs, on comparable periods with explicit timezone offsets.

## Hard rules

- Read-only by default. Show any DDL or DML and get explicit approval before it runs.
- Never change the ETL design (full vs incremental, job configuration, view semantics); suggest it instead.
- Windows authentication only. Never ask for or store passwords.
- Never write business data or connection details into files that will be shared or committed.
- Keep a `README.md` per workload: findings, evidence paths, each script's status (drafted / reviewed / syntax-checked / executed / deployed), next steps. When evidence is missing, finish the independent work and state what remains unverified.
