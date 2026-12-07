/*  Compare distinct result rows for a v2 rewrite against the current code. Read-only:
    everything goes into #temp tables, nothing is written to stage or DW.

    Rules:
      - Pick sample keys from slightly older, stable rows (id <= MAX(id) - margin). Very recent rows
        change between the two runs and produce false differences.
      - Add a key that does not exist (-999999999) to exercise the 'D' (deleted) path.
        If the view has a time filter, also add a few keys outside that window.
      - Don't run during the busy ETL window: the old path may take minutes.
      - Whichever path runs first gets a cold cache. Swap the order, or trust the Query Store numbers.

    EXCEPT compares DISTINCT rows, not duplicate multiplicities. Before claiming equivalent output,
    also compare total counts and grouped full-row COUNT_BIG(*) values in both directions, or
    establish a unique result key. Check types/collation separately and use binary string checks
    if byte equality matters. A sample covers only the tested input.

    Replace: <source_table>, <key>, dbo.vw_fact_x (old path), and the v2 body (new path).
*/
SET NOCOUNT ON;
DECLARE @t0 datetime2, @margin bigint = 100000, @n int = 10000;

/* 1) sample keys */
DROP TABLE IF EXISTS #keys;
SELECT TOP (@n) <key> AS k
INTO #keys
FROM <source_table>
WHERE <key> <= (SELECT MAX(<key>) - @margin FROM <source_table>)
ORDER BY <key> DESC;
INSERT #keys VALUES (-999999999);                    -- non-existent -> must come out as 'D'
ALTER TABLE #keys ADD PRIMARY KEY (k);

/* 2) OLD path */
SET @t0 = SYSDATETIME();
DROP TABLE IF EXISTS #old;
SELECT CASE WHEN v.<key> IS NULL THEN 'D' ELSE 'U' END AS op, k.k, v.*
INTO #old
FROM #keys k LEFT JOIN dbo.vw_fact_x v ON v.<key> = k.k;
PRINT CONCAT('old path: ', DATEDIFF(ms, @t0, SYSDATETIME()), ' ms');

/* 3) NEW path: paste the v2 logic here, reading #keys, ending in INTO #new */
SET @t0 = SYSDATETIME();
DROP TABLE IF EXISTS #new;
-- ... v2 body ...
PRINT CONCAT('new path: ', DATEDIFF(ms, @t0, SYSDATETIME()), ' ms');

/* 4) compare both ways */
SELECT 'old_not_in_new' AS side, COUNT(*) AS n FROM (SELECT * FROM #old EXCEPT SELECT * FROM #new) d
UNION ALL
SELECT 'new_not_in_old', COUNT(*)            FROM (SELECT * FROM #new EXCEPT SELECT * FROM #old) d;

/* 5) side-by-side sample of differences */
SELECT TOP (20) 'old' AS src, * FROM (SELECT * FROM #old EXCEPT SELECT * FROM #new) d
UNION ALL
SELECT TOP (20) 'new', * FROM (SELECT * FROM #new EXCEPT SELECT * FROM #old) d
ORDER BY 2, 1;
