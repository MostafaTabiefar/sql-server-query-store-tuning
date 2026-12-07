/*  Query Store: duration / CPU / reads / memory of stored procedures, per procedure and per statement. Read-only.

    Run in the database where the procedures live:
      sqlcmd -S <server> -d <database> -E -C -W -s "|" -f 65001 -t 300 ^
             -v ObjectLike="etl.sp_fact_%" Days=14 -i tools\qs_top_procs.sql -o 01_diag_query_store_result.txt

    ObjectLike  LIKE pattern on schema.name (e.g. "sales.%", "%sp_fact_orders%", "%")
    Days        look-back window

    Prioritise by total_sec (avg x executions), not avg_sec: a 2-second proc that runs every
    5 minutes costs more than a 1-minute proc that runs once a day.
    Query Store times are UTC.
*/
SET NOCOUNT ON;
DECLARE @since datetimeoffset = DATEADD(day, -$(Days), SYSDATETIMEOFFSET());

SELECT o.object_id, QUOTENAME(s.name) + '.' + QUOTENAME(o.name) AS proc_name
INTO #objs
FROM sys.objects o
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE o.type IN ('P', 'PC') AND s.name + '.' + o.name LIKE '$(ObjectLike)';

SELECT ob.proc_name, q.query_id, p.plan_id, rs.execution_type_desc,
       SUM(rs.count_executions)                            AS execs,
       MAX(rs.last_execution_time)                         AS last_end,
       SUM(rs.avg_duration          * rs.count_executions) AS tot_dur_us,
       MAX(rs.max_duration)                                AS max_dur_us,
       SUM(rs.avg_cpu_time          * rs.count_executions) AS tot_cpu_us,
       SUM(rs.avg_logical_io_reads  * rs.count_executions) AS tot_reads,
       SUM(rs.avg_physical_io_reads * rs.count_executions) AS tot_phys,
       SUM(rs.avg_rowcount          * rs.count_executions) AS tot_rows,
       MAX(rs.max_query_max_used_memory)                   AS max_mem_pages,
       MAX(rs.max_tempdb_space_used)                       AS max_tempdb_pages,
       MAX(rs.max_dop)                                     AS max_dop
INTO #agg
FROM #objs ob
JOIN sys.query_store_query AS q          ON q.object_id = ob.object_id
JOIN sys.query_store_plan AS p           ON p.query_id = q.query_id
JOIN sys.query_store_runtime_stats AS rs ON rs.plan_id = p.plan_id
WHERE rs.last_execution_time >= @since
GROUP BY ob.proc_name, q.query_id, p.plan_id, rs.execution_type_desc;

/* 1) per procedure. runs = executions of its most-executed statement */
SELECT proc_name,
       MAX(execs_stmt) AS runs,
       CAST(SUM(tot_dur_us) / 1e6 AS decimal(18,0)) AS total_sec,
       CAST(SUM(tot_dur_us) / NULLIF(MAX(execs_stmt),0) / 1e6 AS decimal(18,1)) AS avg_sec_per_run,
       CAST(SUM(tot_cpu_us) / NULLIF(MAX(execs_stmt),0) / 1e6 AS decimal(18,1)) AS avg_cpu_sec_per_run
FROM (SELECT proc_name, query_id, SUM(execs) AS execs_stmt, SUM(tot_dur_us) AS tot_dur_us, SUM(tot_cpu_us) AS tot_cpu_us
      FROM #agg GROUP BY proc_name, query_id) x
GROUP BY proc_name
HAVING SUM(tot_dur_us) > 30e6           -- ignore procs under 30 s total in the window
ORDER BY SUM(tot_dur_us) DESC;

/* 2) per statement / plan. Use plan_id with tools\export_plan.ps1 */
SELECT a.proc_name, a.query_id, a.plan_id, a.execution_type_desc AS outcome, a.execs,
       CAST(a.tot_dur_us / NULLIF(a.execs,0) / 1e6 AS decimal(18,1)) AS avg_sec,
       CAST(a.max_dur_us / 1e6 AS decimal(18,1))                     AS max_sec,
       CAST(a.tot_dur_us / 1e6 AS decimal(18,0))                     AS total_sec,
       CAST(a.tot_cpu_us / NULLIF(a.execs,0) / 1e6 AS decimal(18,1)) AS avg_cpu_sec,
       CAST(a.tot_reads  / NULLIF(a.execs,0) AS bigint)              AS avg_logical_reads,
       CAST(a.tot_phys   / NULLIF(a.execs,0) AS bigint)              AS avg_physical_reads,
       CAST(a.tot_rows   / NULLIF(a.execs,0) AS bigint)              AS avg_rows,
       CAST(a.max_mem_pages    * 8 / 1024.0 AS decimal(18,1))        AS max_memory_mb,
       CAST(a.max_tempdb_pages * 8 / 1024.0 AS decimal(18,1))        AS max_tempdb_mb,
       a.max_dop,
       LEFT(REPLACE(REPLACE(REPLACE(qt.query_sql_text, CHAR(13),' '), CHAR(10),' '), CHAR(9),' '), 80) AS stmt
FROM #agg a
JOIN sys.query_store_query q       ON q.query_id = a.query_id
JOIN sys.query_store_query_text qt ON qt.query_text_id = q.query_text_id
WHERE a.tot_dur_us > 30e6
ORDER BY a.tot_dur_us DESC;
