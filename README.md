<div align="center">

# SQL Server Query Store Tuning Kit

**Find slow SQL Server stored procedures, views and queries with Query Store, rewrite them with identical output, and deploy with a rollback script ready.**

[![SQL Server](https://img.shields.io/badge/SQL%20Server-2017%2B-CC2927)](#requirements)
[![Query Store](https://img.shields.io/badge/Query%20Store-T--SQL-0078D4)](https://learn.microsoft.com/sql/relational-databases/performance/monitoring-performance-by-using-the-query-store)
[![Python](https://img.shields.io/badge/Python-3.8%2B%2C%20no%20dependencies-3776AB?logo=python&logoColor=white)](#requirements)
[![AGENTS.md](https://img.shields.io/badge/AGENTS.md-Claude%20Code%20%C2%B7%20Codex%20%C2%B7%20ChatGPT-6E56CF)](#use-it-with-an-ai-agent)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**English** · [فارسی](README.fa.md)

<img src="assets/social-preview.png" alt="SQL Server Query Store tuning kit: rank statements by total time, read the execution plan as a tree, validate the old and new output, then deploy with a rollback script" width="900">

</div>

---

## How it works

1. Pull the most expensive statements from **Query Store**.
2. Export and read their **execution plans**.
3. Rewrite them so the output is **identical** but faster.
4. **Prove** the output is identical: rows, duplicate counts, types, NULLs and collation.
5. Deploy with an automatic rollback script.

The method is in [PLAYBOOK.md](PLAYBOOK.md). It grew out of tuning real ETL workloads. Three procedures, with output-identical rewrites and no new indexes:

| Before | After | Faster |
|---:|---:|---:|
| 491 s | 0.4 s | about 1,200× |
| 120 s | 12 s | 10× |
| 117 s | 13 s | 9× |

The kit works by hand, and with any AI agent. The rules live in one file, [AGENTS.md](AGENTS.md), and one skill file serves both Claude Code and Codex.

## Contents

| Path | What it does |
|---|---|
| [PLAYBOOK.md](PLAYBOOK.md) | Workflow, how to read plans, 23 anti-patterns with fixes (memory grants, batch mode, parallel inserts, …), validation and deploy rules, sqlcmd gotchas |
| `tools/qs_top_procs.sql` | Query Store: cost per procedure and per statement, with `plan_id`, for a `schema.name` pattern |
| `tools/qs_query_runtime_waits.sql` | Query Store for ad-hoc queries (Tabular, Power Query, reports): runtime, wait categories, timeline |
| `tools/export_plan.ps1` | Saves Query Store plans to `.sqlplan` files, without sqlcmd's 8000-character truncation |
| `tools/plan_tree.py` | Prints a showplan as an indented operator tree with estimates, rows read, predicates, warnings, missing indexes, stats and actuals |
| `tools/deploy_v2.ps1` | Strips `--OLD\|` review lines, rejects unsafe or multi-object files, parse-checks, writes a rollback script from the live definition, then ALTERs |
| `templates/06_validate_old_vs_new.sql` | Old vs new on temp tables: column shape, row counts, and a multiset compare (duplicates counted, strings as bytes) |
| `templates/07_validate_bucketed_checksum.sql` | The same for huge results: per-bucket counts, sums and checksums |
| `templates/09_check_after_deploy.sql` | Query Store before vs after a deploy |
| [docs/validation-protocol.md](docs/validation-protocol.md) | Rules for larger efforts: three separate verdicts, result labels, censored timeouts, comparison contract, provenance |
| [docs/tool-limitations.md](docs/tool-limitations.md) | What the helpers do *not* prove: DryRun connects to the server, EXCEPT ignores duplicates, version requirements |
| [docs/references.md](docs/references.md) | Curated external references |
| **For AI agents** | |
| [AGENTS.md](AGENTS.md) | The single set of project rules: scope, authorization, evidence and correctness |
| [CLAUDE.md](CLAUDE.md) | Claude Code entry point; imports `AGENTS.md` |
| `.claude/skills/sql-server-query-tuning/` | Skill for Claude Code |
| `.agents/skills/sql-server-query-tuning/` | The same skill for Codex (identical file) |
| [CONNECTION.md.template](CONNECTION.md.template) | Environment details for an agent, copied to the git-ignored `CONNECTION.local.md`. No passwords |
| [prompts/PROJECT_INSTRUCTIONS.md](prompts/PROJECT_INSTRUCTIONS.md) | Paste-ready instructions for a ChatGPT or Claude chat project |
| [prompts/START.md](prompts/START.md), [prompts/HANDOFF.md](prompts/HANDOFF.md) | Starter and handoff prompts, in English and Persian |

## Use it by hand

```powershell
# 1. Most expensive procedures in the last 14 days (read-only; creates session #temp tables)
sqlcmd -S <server> -d <db> -E -C -b -W -s "|" -f 65001 -t 300 -v ObjectLike="etl.%" Days=14 -i tools\qs_top_procs.sql

# 2. Export the plans of the top statements
.\tools\export_plan.ps1 -Server <server> -Database <db> -PlanIds 1234,5678 -OutDir .\plans

# 3. Read them (no SQL connection needed)
python -I tools\plan_tree.py plans\q42_p1234.sqlplan
```

Sample `plan_tree.py` output:
```
STMT cost=812.4 estRows=50000 DOP=8 CE=160 | INSERT INTO stage.fact_x ...
  MEM(KB) serialDesired=6291456 requested=6291456 granted=6291456 maxUsed=1203320
  STATS dbo.line_items IX_parent_id sampled=0.50% mods=1000 updated=2026-01-10T03:00:00
  [0] Insert/Insert stage.fact_x est=50000 ...
    [3] Hash Match/Aggregate  est=1.0e6 ... HashKeysBuild:parent_id
      [4] Clustered Index Scan/Clustered Index Scan dbo.line_items.PK est=5.0e7 read=5.0e7 card=5.0e7 ...
```

Then follow [PLAYBOOK.md](PLAYBOOK.md) §2 from step 4.

## Use it with an AI agent

**Claude Code:** open this folder. `CLAUDE.md` loads the rules from `AGENTS.md`, and the skill runs as `/sql-server-query-tuning`.

**Codex:** open this folder. Codex reads `AGENTS.md` and finds the skill in `.agents/skills/`; invoke it as `$sql-server-query-tuning`.

**Either agent, connected to a server:** copy `CONNECTION.md.template` to `CONNECTION.local.md` and fill in the server, database and scope. Offline analysis doesn't need it. This file gives context, not permission: deployment always needs explicit approval in the conversation.

**ChatGPT or Claude chat project (files only):** paste [prompts/PROJECT_INSTRUCTIONS.md](prompts/PROJECT_INSTRUCTIONS.md) into the project instructions, add `AGENTS.md`, `PLAYBOOK.md` and `docs/tool-limitations.md` as project files, then attach only the definition, metadata, Query Store output and plan for the problem at hand. If a `.sqlplan` upload is refused, paste its XML or the `plan_tree.py` output as text. Review environment details before sharing them.

Ready-made prompts are in [prompts/START.md](prompts/START.md). To continue in a new conversation, use [prompts/HANDOFF.md](prompts/HANDOFF.md).

## Requirements

- SQL Server **2017** or later with Query Store enabled on the database. The diagnostics use `sys.query_store_wait_stats` and tempdb columns that SQL Server 2016 lacks
- `sqlcmd`
- Python 3.8+ (standard library only). On Windows, `py -3` works too
- PowerShell 5.1 or 7

All tools use Windows authentication and are read-only, except `deploy_v2.ps1` without `-DryRun`. `-DryRun` still connects to the server; see [docs/tool-limitations.md](docs/tool-limitations.md).

## Safety principles

- Read-only diagnosis. All DDL and DML is shown and explicitly approved before it runs.
- Rewrites must return **identical** output. EXCEPT both ways on temp tables, plus row counts and duplicate multiplicities, because EXCEPT compares distinct rows only. Checksums and samples are evidence, not proof.
- One object per deploy, always with a rollback script taken from the live definition first.
- Indexes and statistics are proposals for the DBA, not part of the tuning change.
- Tuning never changes the ETL design (full vs incremental, scheduling, view semantics).
- Plans, definitions and results stay local; `.gitignore` excludes them, but it does not redact files.

## Contributing

Corrections and new anti-patterns are welcome. Open an issue or a pull request, and replace real object names, query text and data with synthetic ones first.

## Install the agent skill

```bash
npx skills add MostafaTabiefar/sql-server-query-store-tuning
```

This adds the skill to Claude Code, Codex, Cursor, Gemini CLI or another agent through the open [skills CLI](https://skills.sh). The skill uses this repository's tools and docs, so also clone the repository (`git clone https://github.com/MostafaTabiefar/sql-server-query-store-tuning`) and open your agent in that folder.

## License

Released under the [MIT License](LICENSE).
