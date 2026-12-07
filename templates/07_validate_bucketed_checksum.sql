/*  Validate old vs new on a VERY large result (tens of millions of rows) without materialising two
    full copies in tempdb. Both paths are summarised per key bucket, and the buckets are compared.

    Per bucket: row count, sums of the numeric columns, and the sum of BINARY_CHECKSUM over all columns.
    Make sure the column list and types are identical in both paths, or the checksums differ for no reason.
    Matching buckets are strong evidence (not proof); drill into any bucket that differs with
    06_validate_old_vs_new.sql restricted to its key range.

    GO separates batches within the same connection. #temp tables do not survive losing the session.
    Save needed summaries explicitly in an authorized location, or rerun after reconnecting.
*/
SET NOCOUNT ON;
DECLARE @buckets int = 1000;

DROP TABLE IF EXISTS #old_b;
SELECT ABS(<key> % @buckets) AS b, COUNT_BIG(*) AS n,
       SUM(CAST(<amount_col> AS decimal(38,4))) AS s1,
       SUM(CAST(BINARY_CHECKSUM(<col1>, <col2>, <col3>) AS bigint)) AS cs
INTO #old_b
FROM dbo.vw_fact_x                  -- OLD path
GROUP BY ABS(<key> % @buckets);
GO

DECLARE @buckets int = 1000;
DROP TABLE IF EXISTS #new_b;
SELECT ABS(<key> % @buckets) AS b, COUNT_BIG(*) AS n,
       SUM(CAST(<amount_col> AS decimal(38,4))) AS s1,
       SUM(CAST(BINARY_CHECKSUM(<col1>, <col2>, <col3>) AS bigint)) AS cs
INTO #new_b
FROM (/* NEW path */ SELECT 1 AS placeholder) x
GROUP BY ABS(<key> % @buckets);
GO

SELECT COALESCE(o.b, n.b) AS bucket, o.n AS old_n, n.n AS new_n, o.s1 AS old_s1, n.s1 AS new_s1, o.cs AS old_cs, n.cs AS new_cs
FROM #old_b o FULL JOIN #new_b n ON n.b = o.b
WHERE o.b IS NULL OR n.b IS NULL OR o.n <> n.n OR o.s1 <> n.s1 OR o.cs <> n.cs
ORDER BY bucket;
