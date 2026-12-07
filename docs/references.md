# References

This is a short list of material worth having next to this kit. It is curated for quality and for token efficiency: an AI agent should open these *on demand*, not load them up front.

## Microsoft documentation (link only)

| Topic | Link | Use it for |
|---|---|---|
| Monitor performance with Query Store | https://learn.microsoft.com/sql/relational-databases/performance/monitoring-performance-by-using-the-query-store | Query Store concepts, configuration, capture modes |
| Query Store catalog views | https://learn.microsoft.com/sql/relational-databases/system-catalog-views/query-store-catalog-views-transact-sql | `query_store_query` / `_plan` / `_runtime_stats` / `_wait_stats` columns and how they join |
| Showplan operator reference | https://learn.microsoft.com/sql/relational-databases/showplan-logical-and-physical-operators-reference | What each plan operator does |
| Cardinality estimation | https://learn.microsoft.com/sql/relational-databases/performance/cardinality-estimation-sql-server | CE versions and the reasons estimates go wrong |
| Statistics | https://learn.microsoft.com/sql/relational-databases/statistics/statistics | Sampling, `PERSIST_SAMPLE_PERCENT`, auto-update thresholds |
| `sys.dm_exec_query_plan_stats` | https://learn.microsoft.com/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-query-plan-stats-transact-sql | Last actual plan (`LAST_QUERY_PLAN_STATS`) |
| Query processing architecture | https://learn.microsoft.com/sql/relational-databases/query-processing-architecture-guide | Parameter sniffing, plan caching, row goals |
| EXCEPT / INTERSECT | https://learn.microsoft.com/sql/t-sql/language-elements/set-operators-except-and-intersect-transact-sql | Distinct-row semantics, NULLs and collation; why validation adds duplicate checks |
| SET PARSEONLY | https://learn.microsoft.com/sql/t-sql/statements/set-parseonly-transact-sql | Syntax-only checking on a server; no compilation or runtime validation |
| Query Store runtime statistics | https://learn.microsoft.com/sql/relational-databases/system-catalog-views/sys-query-store-runtime-stats-transact-sql | Column applicability and SQL Server version requirements |

## Open-source diagnostic procedures

Install these on a dev or test instance first. Check each repo's LICENSE before vendoring code.

| Project | Link | Use it for |
|---|---|---|
| DarlingData: `sp_QuickieStore`, `sp_PressureDetector`, `sp_HumanEvents` | https://github.com/erikdarlingdata/DarlingData | Fast Query Store triage with filters by time, procedure or text. It complements `tools/qs_top_procs.sql` |
| First Responder Kit: `sp_BlitzCache`, `sp_BlitzIndex`, `sp_BlitzFirst` | https://github.com/BrentOzarULTD/SQL-Server-First-Responder-Kit | Plan-cache warnings, index health (duplicates, unused or missing indexes) |
| Glenn Berry's SQL Server diagnostic queries | https://glennsqlperformance.com/resources/ | Version-specific DMV health queries |

## Existing agent skills (community)

Community skills are prompts that an agent will *follow*, so read each `SKILL.md` before installing it.

| Skill | Link | Notes |
|---|---|---|
| `query-optimization` (josiahsiegel) | https://skills.sh/josiahsiegel/claude-plugin-marketplace/query-optimization | T-SQL focused, evidence-first, includes a DMV reference |
| `sql-server-performance` (damusix) | https://skills.sh/damusix/skills/sql-server-performance | Plans, index strategy |
| `sql-pro` (Jeffallan) | https://jeffallan.github.io/claude-skills/skills/language/sql-pro | Multi-dialect, with optimization reference files |

## Agent setup and writing your own skills

Both Claude Code and Codex use the same `SKILL.md` format (frontmatter with `name` and `description`), so one skill file serves both.

- Anthropic, *Skill authoring best practices*: https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices
  - Keep `SKILL.md` short (under about 500 lines).
  - Write the `description` so it says *what the skill does and when to use it*.
  - Push detail into referenced files. This repo's skill points into `PLAYBOOK.md` sections for that reason.
- Anthropic, *Equipping agents for the real world with Agent Skills*: https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills
- OpenAI, *Codex customization*: https://learn.chatgpt.com/docs/customization/overview (`AGENTS.md` and `.agents/skills` locations)
- OpenAI, *Build skills*: https://learn.chatgpt.com/docs/build-skills (frontmatter, discovery and invocation in ChatGPT/Codex)
- OpenAI, *Projects*: https://learn.chatgpt.com/docs/projects (project files and instructions in ChatGPT)

## Key facts cheat sheet

- `query_store_query_text` → `query_store_query` (`query_text_id`) → `query_store_plan` (`query_id`) → `query_store_runtime_stats` (`plan_id`) → `query_store_runtime_stats_interval` (`runtime_stats_interval_id`). Waits are in `query_store_wait_stats` (`plan_id`).
- Durations are in **microseconds**. Memory and tempdb are in **8 KB pages**. Times are **UTC**.
- Runtime stats are **per interval and per execution type**: weight `avg_*` by `count_executions` before summing.
- `query_store_plan.query_plan` is an **estimated** plan, stored as nvarchar(max) (cast it to xml for XQuery).
- A procedure's statements share its `object_id` in `query_store_query`. Ad-hoc statements have `object_id = 0`.
- Red flags: rows read ≫ estimated rows; a full scan where only a few keys are needed; a huge `SerialDesiredMemory`; `PlanAffectingConvert`; a low stats sampling percentage on a join column; row-goal (TOP) plans used to judge a full load.
