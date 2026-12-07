/*  Query Store for ad-hoc queries that have no stored procedure (Power Query, Analysis Services /
    Tabular processing, reports). Read-only. Run it in the database where the query executes.

    Step 1: find the query_id. LIKE over query_sql_text is slow on a big Query Store, so use a
            precise pattern and TOP:
      SELECT TOP (50) q.query_id, q.object_id, LEFT(qt.query_sql_text, 300) AS txt
      FROM sys.query_store_query_text qt JOIN sys.query_store_query q ON q.query_text_id = qt.query_text_id
      WHERE qt.query_sql_text LIKE N'%vw_fact_sales%' AND qt.query_sql_text NOT LIKE N'%query_store%';

    Step 2: run this file with those ids:
      sqlcmd -S <server> -d <database> -E -C -W -s "|" -f 65001 -v QueryIds="123,456" -i tools\qs_query_runtime_waits.sql

    Output: runtime per plan, waits by category, and the execution timeline.
    Reading the waits:
      CPU          -> the plan does the work; tune the query or the indexes
      Network IO   -> the client reads slowly (e.g. a Tabular refresh); the SQL side may be fine
      Buffer IO    -> disk reads; look at indexes, compression, columnstore
      Memory       -> grant waits; look at the estimates and the grant size
*/
SET NOCOUNT ON;

/* 1) runtime per plan */
SELECT p.query_id, p.plan_id, SUM(rs.count_executions) AS execs,
       CAST(SUM(rs.avg_duration * rs.count_executions) / NULLIF(SUM(rs.count_executions), 0) / 1e6 AS DECIMAL(10,1)) AS avg_sec,
       CAST(MAX(rs.max_duration) / 1e6 AS DECIMAL(10,1)) AS max_sec,
       CAST(SUM(rs.avg_duration * rs.count_executions) / 1e6 AS DECIMAL(12,0)) AS total_sec,
       CAST(SUM(rs.avg_cpu_time * rs.count_executions) / NULLIF(SUM(rs.count_executions), 0) / 1e6 AS DECIMAL(10,1)) AS avg_cpu_sec,
       CAST(SUM(rs.avg_logical_io_reads * rs.count_executions) / NULLIF(SUM(rs.count_executions), 0) AS BIGINT) AS avg_lreads,
       CAST(SUM(rs.avg_physical_io_reads * rs.count_executions) / NULLIF(SUM(rs.count_executions), 0) AS BIGINT) AS avg_preads,
       CAST(SUM(rs.avg_rowcount * rs.count_executions) / NULLIF(SUM(rs.count_executions), 0) AS BIGINT) AS avg_rows,
       MAX(rs.max_query_max_used_memory) * 8 / 1024 AS max_mem_mb, MAX(rs.max_dop) AS dop,
       MIN(rs.first_execution_time) AS first_exec, MAX(rs.last_execution_time) AS last_exec
FROM sys.query_store_plan p
JOIN sys.query_store_runtime_stats rs ON rs.plan_id = p.plan_id
WHERE p.query_id IN ($(QueryIds))
GROUP BY p.query_id, p.plan_id
ORDER BY total_sec DESC;

/* 2) waits by category: where does the time go? */
SELECT p.query_id, ws.plan_id, ws.wait_category_desc,
       CAST(SUM(ws.total_query_wait_time_ms) / 1000.0 AS DECIMAL(12,0)) AS total_wait_sec
FROM sys.query_store_wait_stats ws
JOIN sys.query_store_plan p ON p.plan_id = ws.plan_id
WHERE p.query_id IN ($(QueryIds))
GROUP BY p.query_id, ws.plan_id, ws.wait_category_desc
HAVING SUM(ws.total_query_wait_time_ms) > 1000
ORDER BY ws.plan_id, total_wait_sec DESC;

/* 3) execution timeline (one row per Query Store interval) */
SELECT p.query_id, rs.plan_id, rsi.start_time, rs.count_executions,
       CAST(rs.avg_duration / 1e6 AS DECIMAL(10,0)) AS avg_sec, CAST(rs.avg_cpu_time / 1e6 AS DECIMAL(10,0)) AS cpu_sec,
       rs.avg_physical_io_reads, CAST(rs.avg_rowcount AS BIGINT) AS rows_
FROM sys.query_store_runtime_stats rs
JOIN sys.query_store_runtime_stats_interval rsi ON rsi.runtime_stats_interval_id = rs.runtime_stats_interval_id
JOIN sys.query_store_plan p ON p.plan_id = rs.plan_id
WHERE p.query_id IN ($(QueryIds))
ORDER BY p.query_id, rsi.start_time;
