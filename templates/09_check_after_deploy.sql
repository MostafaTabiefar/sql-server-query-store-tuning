/*  After a deploy: compare Query Store before vs after for one procedure. Read-only.
      sqlcmd -S <server> -d <database> -E -C -W -s "|" -v Proc="etl.sp_fact_x_extract_incremental" Deployed="2026-01-31 14:00" -i 09_check_after_deploy.sql
    Deployed is local time; Query Store stores UTC, so adjust @utc_offset_min.
*/
SET NOCOUNT ON;
DECLARE @utc_offset_min int = 0;     -- e.g. 210 for UTC+03:30
DECLARE @deployed datetimeoffset = TODATETIMEOFFSET(DATEADD(minute, -@utc_offset_min, CAST('$(Deployed)' AS datetime2)), 0);

SELECT CASE WHEN rs.last_execution_time < @deployed THEN '1_before' ELSE '2_after' END AS phase,
       COUNT(DISTINCT p.plan_id)                                                     AS plans,
       SUM(rs.count_executions)                                                      AS stmt_execs,
       CAST(SUM(rs.avg_duration * rs.count_executions) / 1e6 AS decimal(18,0))       AS total_sec,
       CAST(MAX(rs.max_duration) / 1e6 AS decimal(18,1))                             AS max_stmt_sec,
       CAST(SUM(rs.avg_logical_io_reads * rs.count_executions) AS bigint)            AS total_reads,
       CAST(MAX(rs.max_query_max_used_memory) * 8 / 1024.0 AS decimal(18,1))         AS max_mem_mb
FROM sys.query_store_query q
JOIN sys.query_store_plan p ON p.query_id = q.query_id
JOIN sys.query_store_runtime_stats rs ON rs.plan_id = p.plan_id
WHERE q.object_id = OBJECT_ID('$(Proc)')
  AND rs.last_execution_time >= DATEADD(day, -14, @deployed)
GROUP BY CASE WHEN rs.last_execution_time < @deployed THEN '1_before' ELSE '2_after' END
ORDER BY phase;
-- Divide total_sec by the number of procedure runs in each phase (see qs_top_procs.sql) for a per-run comparison.
