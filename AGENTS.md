# SQL Server Query Store tuning — agent guide

This file is the single source of project rules for any AI agent: Codex and other tools read `AGENTS.md` directly, and Claude Code loads it through [CLAUDE.md](CLAUDE.md). In a chat-only project (ChatGPT or Claude), attach it with [PLAYBOOK.md](PLAYBOOK.md) and use [prompts/PROJECT_INSTRUCTIONS.md](prompts/PROJECT_INSTRUCTIONS.md).

Use this repository to diagnose SQL Server workloads and prepare output-equivalent rewrites. Respond in the user's language; use Persian when the user writes Persian. Do not translate object names or executable code.

## Start here

- Use [PLAYBOOK.md](PLAYBOOK.md) for the method. Read sections on demand: §3 plans, §4 anti-patterns, §5 validation, §6 deploy, §7 tooling.
- The repository skill is `sql-server-query-tuning`, at [.agents/skills/](.agents/skills/sql-server-query-tuning/SKILL.md) (Codex) and [.claude/skills/](.claude/skills/sql-server-query-tuning/SKILL.md) (Claude Code). The two files are identical.
- Read [docs/tool-limitations.md](docs/tool-limitations.md) before using the deploy or validation helpers. For several candidates or repeated timings, follow [docs/validation-protocol.md](docs/validation-protocol.md).
- If present, read `CONNECTION.local.md` for the intended environment. Its absence does not block offline analysis. Confirm missing server or database details only when a connection is needed. Never guess a production target.
- In a chat without filesystem access, use the attached files. Ask for the smallest missing definition, metadata or plan needed to resolve the next uncertainty.

## Authorization and scope

- A tuning request authorizes analysis, local scripts and reviewable proposals. Prepare these without repeatedly asking for confirmation.
- Live diagnosis uses read-only source queries and session-local `#temp` tables. Review a script's complete contents before running it. Stored procedures can have side effects; `EXEC` is not automatically read-only.
- Persistent DDL/DML, deployment, rollback, plan forcing and configuration changes require explicit authorization naming the server, database, object and action. Reuse valid authorization already given in the conversation. A request to tune does not authorize deployment.
- Show the concrete scripts and validation evidence before asking for a missing deployment approval. Deploy one object at a time, with a rollback script taken from its current live definition.
- Index and statistics changes belong in `04_index_proposals.sql` for the DBA. Never run them as part of query tuning.
- Preserve the ETL design, full/incremental behavior, scheduling, parameter signatures, stage columns and view semantics. Record broader suggestions separately.
- Use the user's Windows authentication (`-E` / integrated security). Never request or store passwords. Do not change authentication methods or server settings to get around a connection failure.

## Evidence and correctness

- Rank Query Store statements by total resource cost (avg × executions), keeping execution counts, time window, execution type, `query_id` and `plan_id`. Weight averages by execution count.
- Query Store plans are estimated. Do not invent per-operator actual rows from them. Separate observations, hypotheses and untested proposals. If Network IO dominates, investigate the consumer as well as the SQL.
- Preserve types, precision, nullability, collation, duplicate multiplicity, row-removing joins and complete window partitions. Do not push a filter into a window partition if that changes its result.
- Validate into `#old` and `#new`, never stage or warehouse tables. Use the same stable input, boundary cases, and a missing key when the workload has a delete path.
- Bidirectional `EXCEPT` checks distinct rows only. Also compare row counts and multiplicities (group full comparable rows with `COUNT_BIG(*)`, then compare both ways), or establish a unique result key. Add a binary comparison for byte-sensitive strings. Checksums and samples are evidence, not universal proof.
- Report timings, reads and differences only when observed. Say whether each script was drafted, statically reviewed, syntax-checked on a server, executed, or deployed. Parsing is not testing.
- Query Store timestamps are UTC. Report explicit offsets and verify the offset for the dates being compared.

## Files and verification

- Keep each workload under `projects/<short-name>/` with a README covering findings, evidence paths, each script's status and next steps. Suggested names: `01_diag_*`, `02_metadata.sql`, `04_index_proposals.sql`, `05_<object>_v2.sql`, `07_validate_*`, `09_check_after_deploy.sql`.
- In a v2 file keep replaced steps next to the new code as `--OLD|` comment lines. Keep the original full definition under `defs/`.
- Plans, definitions, results, connection details and rollback files are local evidence. Do not commit or share business data without the user's authorization. `.gitignore` helps with version control; it does not redact files.
- Offline: read code, inspect local plans with `python -I tools/plan_tree.py <file>.sqlplan`, and parse PowerShell with its AST parser. On Windows, `py -3` can replace `python`.
- `deploy_v2.ps1 -DryRun` is a server-backed syntax check and writes local files. Inspect its input first; it is not an offline check or a sandbox. Make sure the reviewed script contains the correct explicit `USE [database]` and only the intended object, even when passing `-Database`.
- The SQL templates contain placeholders and need adapting before execution, for the target SQL Server version and the available permissions. The bundled diagnostics target SQL Server 2017+.
- Do not add advertisements, referral links or promotional footers.
