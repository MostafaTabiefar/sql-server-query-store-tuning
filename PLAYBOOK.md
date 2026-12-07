# SQL Server ETL Query Tuning Playbook

This playbook is distilled from several production tuning projects on SQL Server 2022 ETL procedures and views. It targets the classic pattern of an incremental extract driven by change tracking, then a stage table, then a MERGE into the warehouse. The workflow, anti-patterns and validation method apply to most slow procedures and views.

Typical results with **no new indexes**, from output-identical rewrites:

| Case | Before | After |
|---|---|---|
| Incremental extract, 50K changed keys | 117.6 s | 12.6 s |
| Incremental extract, 10K keys | 47.9 s | 7.0 s |
| Daily batch procedures | 189 s, 491 s, 104 s | 12 s, 0.4 s, 6 s |
| JSON-log filter | 120 s | 12 s |

---

AI agents (Claude Code, Codex, ChatGPT or others) follow [AGENTS.md](AGENTS.md) for scope and authorization. Read [docs/tool-limitations.md](docs/tool-limitations.md) before using the deploy and validation helpers. The timings below are historical examples, not guarantees.

## 1. The ETL pattern that keeps coming back

```
fn_get_changes_<table>(@Prev, @Curr)                 -- change tracking: changed PKs
        |  (UNION ALL of several related tables -> join back to reach the fact PK)
        v
#Tmp_ChangePK (Id IDENTITY, Key)  -> DELETE duplicates with ROW_NUMBER
        v
INSERT INTO stage.fact_X ... FROM #Tmp_ChangePK LEFT JOIN dbo.vw_fact_X      -- 'U' or 'D'
        v
sp_fact_X_load_incremental: MERGE into dw.fact_X + DELETE for 'D'
```

**The slow step is almost always the INSERT from the view.** The view is written for the whole table and is only filtered by joining it to a few thousand keys at the end.

---

## 2. Workflow (in this order)

| # | Step | Output in the project folder |
|---|---|---|
| 0 | **Back up** the current definition of every related view and procedure (`OBJECT_DEFINITION`) | `defs/` or `00_backup_*.sql` |
| 1 | **Diagnose with Query Store:** which statement, how long, how often, how much memory and how many reads (`tools/qs_top_procs.sql`) | `01_diag_*` |
| 2 | **Export plans** of the expensive statements (`tools/export_plan.ps1`) | `plans/*.sqlplan` |
| 3 | **Read the plans** with `tools/plan_tree.py` and match them to the anti-patterns in section 4 | — |
| 4 | **Metadata:** indexes, sizes, column types and nullability, statistics freshness of the source tables | `02_*`, `03_*` |
| 5 | **Rewrite as v2** with *identical* output | `05_alter_*_v2.sql` |
| 6 | **Index and statistics proposals.** These are proposals only and go to the DBA | `04_index_proposals.sql` |
| 7 | **Validate** old vs new on a sample, using temp tables only | `07_validate_*` and `*_result.txt` |
| 8 | **Deploy** with explicit approval, one object at a time (`tools/deploy_v2.ps1`) | `backup/ROLLBACK_*` |
| 9 | **Monitor after deploy** with Query Store, before vs after | `09_check_after_deploy.sql` |

Write a `README.md` in each project folder. It holds the findings table, the file list with each file labelled *read-only* or *DDL – not executed*, and the next steps.

### Where to start

1. **Prioritise by `total_sec` (avg × executions), not avg.** A 2-second procedure that runs every 5 minutes matters more than a 1-minute daily one.
2. **Queries without a procedure** (Analysis Services or Tabular processing, Power Query, reports): find the `query_id` with a precise `LIKE` on `query_sql_text`, then run `tools/qs_query_runtime_waits.sql`. Wait categories show where the time goes:
   - **CPU:** the plan is doing the work
   - **Network IO:** the client reads slowly, so a rowstore index will not help
   - **Buffer IO:** disk reads
3. Export each `plan_id` and read it.

---

## 3. Reading plans

```bash
python -I tools/plan_tree.py plans/<file>.sqlplan
```

It prints the operator tree with est, rows read, table cardinality, subtree cost, predicates, hash keys, warnings, missing indexes and the statistics used. For actual plans it adds actual rows, executions, ms and reads.

**Query Store plans are estimated.** Actual totals are in `sys.query_store_runtime_stats`. For per-operator actuals, use `LAST_QUERY_PLAN_STATS` with `sys.dm_exec_query_plan_stats`, or `SET STATISTICS XML ON`.

Estimated plan without executing:
```sql
SET SHOWPLAN_XML ON;
GO
<query>
GO
SET SHOWPLAN_XML OFF;
```

**Red flags:**

| Sign in the plan | Meaning |
|---|---|
| `read=` (EstimatedRowsRead) much larger than `est=` | A scan with a residual predicate: no usable index, or the predicate is not sargable |
| `card=` equals the whole table on a clustered index scan, though only a few thousand keys are needed | The key predicate is not pushed down (see 4a) |
| `PROBE(Opt_Bitmap…)` on a scan | A bitmap filter. Its estimate is a fixed guess of about 1% and can wreck downstream memory grants |
| Sort or Window Aggregate over millions of rows, with a multi-GB `serialDesired` | Memory pressure and spills |
| `PlanAffectingConvert` / `ImplicitConvert` warnings | Join or filter is not sargable |
| `STATS sampled=0.x%` on a join column of a big table | The distinct-value estimate may be badly wrong (see 4b) |
| Several `Index Insert` operators, each with its own Sort and Eager Spool | Non-clustered index maintenance cost, and possibly duplicate indexes |

---

## 4. Anti-patterns and fixes

### a) A whole-table view with GROUP BY or window functions, joined to the changed keys (the big one)

**Symptom:** the INSERT from the view takes tens of seconds, scans the whole source tables, applies the key filter only at the end, and asks for gigabytes of memory.

**Cause:** the optimizer cannot push `src.key = #keys.key` through:
- a `GROUP BY` on a column other than the join key
- window functions whose `PARTITION BY` is not the join key
- `UNION`, `DISTINCT` and aggregate subqueries

**Fix (the v2 pattern):**
1. Build `#keys (key BIGINT NOT NULL PRIMARY KEY)` with `SELECT DISTINCT` from the UNION ALL of the change branches. This replaces `#Tmp_ChangePK` plus the `DELETE … ROW_NUMBER`.
2. Seek the main rows for `#keys` only: `SELECT … INTO #main`, then `CREATE UNIQUE CLUSTERED INDEX`.
3. Compute each aggregate or subquery of the view **only for the needed keys**, each in its own temp table with a clustered index.
4. **Window function with `PARTITION BY X`:** first collect the X values for the keys into `#X`, then take **all** rows of those partitions (not only the keys) and apply the window there. Keep the join order and filters exactly as in the view, because the window is evaluated *after* the view's INNER JOINs.
5. Copy the view's final SELECT expressions onto the temp tables. Finish with `FROM #keys LEFT JOIN src` and `CASE WHEN src.key IS NULL THEN 'D' ELSE 'U' END`.
6. Add `OPTION (RECOMPILE)` to statements that read temp tables or change-tracking functions, so the real cardinality is used.
7. Create temp tables with `SELECT … INTO`, not `CREATE TABLE`, so column types and **collations** match the source. Text joins to dimensions are collation-sensitive.

### b) Wrong statistics on the join column of a big table

**Symptom:** an aggregate or join estimate is hundreds of times below reality, and the optimizer picks a hash join over whole tables. In one case this produced a 60 GB memory request and 300M reads.

**Example:** a 0.4% sample estimated the distinct values of a foreign-key column at about 200× fewer than the truth.

**Fix** (a proposal for the DBA):
```sql
UPDATE STATISTICS <table> <stat_or_index> WITH FULLSCAN, PERSIST_SAMPLE_PERCENT = ON;
```

**Check:** `sys.dm_db_stats_properties` (rows, rows_sampled, modification_counter), or the `STATS` lines from `plan_tree.py`.

### c) Missing index on a foreign key or join column

- Wide operational tables with several `nvarchar(max)` columns and only a PK get fully scanned on every run.
- Proposal: `CREATE NONCLUSTERED INDEX … (fk) INCLUDE (<columns the view needs>) WITH (ONLINE = ON, SORT_IN_TEMPDB = ON, DATA_COMPRESSION = PAGE)`. A covering INCLUDE usually pays off on wide tables, because key lookups are expensive.
- Check `sys.indexes` first. If the source database is not reachable, recover the indexes from the plan XML in Query Store.
- Ask whether a pipeline DROPs and recreates the table. If it does, the index belongs in the pipeline DDL.

### d) `FORMAT()` in a view

`FORMAT` runs on the CLR and is slow per row.
- `FORMAT(d,'yyyyMMdd')` → `CONVERT(CHAR(8), d, 112)`
- `FORMAT(d,'HHmmss')` → `REPLACE(CONVERT(CHAR(8), d, 108), ':', '')`
- Culture-specific dates, such as `FORMAT(d, …, 'fa')` for Persian: look the date up in a date dimension (put it in a temp table) and fall back to `FORMAT` when the lookup misses.
- ⚠ Verify on a sample that the output is **byte-identical**.

### e) Non-sargable joins and type conversions

- `TRY_CAST(a.id AS NVARCHAR(25)) = b.ref_id` prevents a seek on `a.id`.
- Use `a.id = TRY_CONVERT(BIGINT, b.ref_id) AND CONVERT(NVARCHAR(25), a.id) = b.ref_id` instead. The second condition preserves the old semantics, so that `'00123'` still does not match.

### f) Duplicate indexes on the warehouse table

Two non-clustered indexes with the same key raise the cost of every INSERT and MERGE (an extra sort and spool each) for no benefit. Before proposing a DROP:
- search `sys.sql_modules` in all databases for index hints that name the index
- check with the owner of the reports and cubes

### g) "TOP N" plans lie about the full load

The row goal makes a `TOP` plan structurally different, with nested loops and seeks. In one case, TOP 10000 ran in 0.7 s, but the full plan was a hash join that built on a 77M-row side and wanted about 20 GB of memory. Always evaluate the plan **without TOP**.

### h) Dedup with `DELETE … ROW_NUMBER`

Replace it with `INSERT INTO #keys SELECT DISTINCT …` into a table with a PK. That saves one sort and one delete.

### i) JSON logs dominated by irrelevant rows

When 99% of the rows are, for example, `{"views_count":…}`, put a cheap binary pre-filter before `JSON_VALUE`:
```sql
WHERE CHARINDEX(N'"status"', changes COLLATE Latin1_General_BIN2) > 0
  AND JSON_VALUE(changes, '$.status') IS NOT NULL      -- keep the exact condition
```
The pre-filter is necessary but not sufficient, so keep the exact JSON condition after it. This alone took 120 s to 12 s.

### j) `OPTION (LOOP JOIN)` on an anti-join

The optimizer may spool the whole inner side into a Lazy Spool and rescan it for every outer row, which makes the cost quadratic. If you want a seek per row, put `WITH (FORCESEEK)` on the inner table and check the estimated plan first.

### k) GROUP BY on the primary key plus every column

This pattern usually exists just to SUM over what is really one row per key. If the joins are unique, every group is a single row, and the hash aggregate only burns memory (70 GB in one case). Verify dimension uniqueness on the join columns, then remove the GROUP BY.

### l) Join with `LIKE` instead of `=`

`dim.name LIKE t.status` forces a per-row LIKE inside a nested loop. Check on the real DISTINCT values that LIKE and = give the same result: watch for `_` and `%` in the data, and for trailing spaces. Then switch to `=`.

### m) `STRING_SPLIT` on a daily snapshot

If the same list repeats every day, take `DISTINCT (key, list)` first and split afterwards. In one case that shrank 5.1M rows to 308K distinct lists.

### n) Sliding-window distinct counts (active users in N days)

Instead of a non-equi join on dates, extend each activity to cover `[a, a+N-1]`. Then merge the overlapping intervals per user (gaps and islands) and take a running sum.

### o) Small traps

- `COUNT(DISTINCT CASE … ELSE 0 END)` counts the 0 as a value. Use `ELSE NULL`.
- A cleanup step written as `DELETE … LEFT JOIN view … WHERE key IS NULL`: only the view's INNER JOINs and WHEREs decide whether a row exists. `NOT EXISTS` with the same conditions is equivalent, but it only pays off when the view is expensive.

---

## 5. Validation (before any ALTER)

Use `templates/06_validate_old_vs_new.sql`, or `templates/07_validate_bucketed_checksum.sql` for very large results.

1. **Temp tables only.** Never insert into stage or the warehouse.
2. Pick sample keys from **slightly older, stable** rows (`id <= MAX(id) - margin`). Very recent rows change between the two runs and produce false differences.
3. Add a **non-existent key** to test the `'D'` path, plus keys outside any time filter.
4. Load the old path into `#old` and the new path into `#new`, and time both.
5. Run `EXCEPT` **both ways**, then show row counts and 20 side-by-side samples. EXCEPT compares distinct rows: also compare duplicate multiplicities by grouping complete comparable rows with `COUNT_BIG(*)` and comparing both directions, or establish a unique result key. Check output types and collation separately; byte-sensitive output needs binary string checks.
6. Save the output to `*_result.txt`.
7. Don't run validation during the ETL peak.
8. For tens of millions of rows, compare per-bucket row counts, numeric sums and sums of `BINARY_CHECKSUM` as a screening step. Matching checksums are evidence, not proof. Samples only validate the tested input; document coverage and remaining uncertainty.

---

## 6. Deploy and rollback

- Each v2 file keeps the current code next to every replaced step as `--OLD|` comment lines, so a reviewer sees both versions. `deploy_v2.ps1` strips those lines, parse-checks the result, writes a rollback script from the **live** definition (and aborts if it can't), and then runs the ALTER. The helper assumes reviewed input; it does not enforce the single-object rule or sandbox arbitrary SQL/SQLCMD content. Its `-DryRun` connects to SQL Server. Confirm an explicit correct `USE [database]` in the file; `-Database` alone does not set the helper's sqlcmd execution context. See [docs/tool-limitations.md](docs/tool-limitations.md) before use.
- **Deploy one object at a time, and only after explicit approval.** Parameter signatures and stage columns must not change.
- Put index and statistics changes in a separate proposal file for the DBA. Never run them as part of the tuning.
- After a few ETL runs, run `templates/09_check_after_deploy.sql`: Query Store before vs after, plus U/D counts in stage.
- **Never change the ETL design while tuning:** full vs incremental, the job configuration, the view semantics. Note such ideas, don't implement them.

---

## 7. Environment and tooling notes

- **Parse-only check:** for reviewed input, run `SET PARSEONLY ON` in a preceding `GO` batch. This requires a server connection and checks syntax, not compilation, output equivalence or runtime behavior. Inspect SQLCMD directives, included files and any setting changes first; a prefix is not a sandbox. Use PowerShell AST parsing and local plan inspection for offline checks.
- **sqlcmd v15 (ODBC 17):**
  - `-h -1` and `-y 0` can't be combined.
  - For long text, use `-y 8000` (it truncates at 8000), or SqlClient from PowerShell as in `export_plan.ps1`.
  - Don't pass queries that contain `"` via `-Q` from PowerShell 5.1, because the argument breaks. Use `-i file.sql`.
  - XML methods (`.nodes()`, `.value()`) need `SET QUOTED_IDENTIFIER ON` or the `-I` switch.
  - Use `-f 65001` for non-ASCII comments and strings.
  - For databases that may be locked: `SET LOCK_TIMEOUT 5000` and `-t 60`.
- **Least privilege:** without `VIEW SERVER PERFORMANCE STATE`, server-level DMVs (`dm_os_*`, `dm_db_index_usage_stats`) fail. Query Store and `sys.dm_exec_procedure_stats` still work at database level.
- **"Cannot open database":** check `SELECT name, state_desc FROM sys.databases` from `master` first. RECOVERING is not a permissions problem. The server restart time equals tempdb's `create_date`.
- **Plans saved by SSMS are UTF-16.** `plan_tree.py` reads both UTF-16 and UTF-8.
- **Row counts:** joining `sys.partitions` to `sys.allocation_units` multiplies the rows. Take rows from `sys.partitions` alone.
- **Unstable connections:** split long scripts into `GO` batches.

---

## 8. Quick checklist for a new schema

- [ ] List the fact views and procedures, and back up their definitions into `defs/`
- [ ] Query Store for about 14 days, sorted by `total_sec`. Pick the top 3 statements
- [ ] Export the plans and read them with `plan_tree.py`
- [ ] Check each statement against anti-patterns 4a–4o
- [ ] Metadata: indexes, sizes, column types and nullability, statistics
- [ ] v2 with identical logic. Watch windows and `PARTITION BY`, row-removing INNER JOINs, time filters, collation and NULLs
- [ ] Index and statistics proposals in a separate file, with size and risk
- [ ] Validation script: temp tables, stable keys, a missing key, EXCEPT both ways, row counts and duplicate multiplicities
- [ ] Reviewed server-backed PARSEONLY where appropriate; label offline checks separately
- [ ] Project README, then wait for approval to deploy
