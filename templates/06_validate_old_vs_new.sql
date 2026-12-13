/*  Validate that a v2 rewrite returns the same rows as the current code. Read-only:
    everything goes into #temp tables, nothing is written to stage or DW.

    What it checks (see PLAYBOOK §5 and docs/validation-protocol.md):
      1. shape   : same column names, types, lengths, precision, nullability and collation
      2. counts  : total rows on both sides
      3. multiset: every row with its duplicate count, EXCEPT in both directions. Strings are compared
                   as bytes, so case and trailing spaces that a CI collation would hide still count.
      4. samples : up to 20 differing rows from each side, for reading

    Rules:
      - Pick sample keys from slightly older, stable rows (id <= MAX(id) - margin). Very recent rows
        change between the two runs and produce false differences. If the databases already have
        SNAPSHOT isolation enabled, read both paths inside one snapshot transaction (PLAYBOOK §5).
      - Add a key that does not exist (-999999999) to exercise the 'D' (deleted) path.
        If the view has a time filter, also add a few keys outside that window.
      - Don't run during the busy ETL window: the old path may take minutes.
      - Whichever path runs first gets a cold cache. Swap the order, or trust the Query Store numbers.
      - The multiset step groups every column: for tens of millions of rows use
        07_validate_bucketed_checksum.sql instead.
      - A pass proves equality on THIS input only. Record the input scope with the result.

    Replace: <source_table>, <key>, dbo.vw_fact_x (old path), and the v2 body (new path).
    Needs SQL Server 2017+ (STRING_AGG).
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

/* 4) shape: expect 0 rows. Review any row: a type or collation change can alter results downstream */
SELECT COALESCE(o.name, n.name) AS col,
       TYPE_NAME(o.user_type_id) AS old_type, o.max_length AS old_len, o.precision AS old_prec, o.scale AS old_scale, o.is_nullable AS old_null, o.collation_name AS old_coll,
       TYPE_NAME(n.user_type_id) AS new_type, n.max_length AS new_len, n.precision AS new_prec, n.scale AS new_scale, n.is_nullable AS new_null, n.collation_name AS new_coll
FROM      (SELECT * FROM tempdb.sys.columns WHERE object_id = OBJECT_ID('tempdb..#old')) o
FULL JOIN (SELECT * FROM tempdb.sys.columns WHERE object_id = OBJECT_ID('tempdb..#new')) n ON n.column_id = o.column_id
WHERE o.name IS NULL OR n.name IS NULL OR o.name <> n.name OR o.user_type_id <> n.user_type_id
   OR o.max_length <> n.max_length OR o.precision <> n.precision OR o.scale <> n.scale
   OR o.is_nullable <> n.is_nullable OR ISNULL(o.collation_name, '') <> ISNULL(n.collation_name, '');

/* 5) counts */
SELECT (SELECT COUNT_BIG(*) FROM #old) AS old_rows, (SELECT COUNT_BIG(*) FROM #new) AS new_rows;

/* 6) multiset: complete rows plus their duplicate count, both directions. Expect 0 and 0 */
DECLARE @exprs nvarchar(max), @names nvarchar(max), @sql nvarchar(max);
SELECT @exprs = STRING_AGG(CAST(
         CASE WHEN TYPE_NAME(c.user_type_id) IN ('char', 'varchar', 'nchar', 'nvarchar', 'sysname', 'text', 'ntext', 'image', 'hierarchyid')
                   THEN 'CONVERT(varbinary(max), ' + QUOTENAME(c.name) + ')'
              WHEN TYPE_NAME(c.user_type_id) = 'xml'
                   THEN 'CONVERT(varbinary(max), CONVERT(nvarchar(max), ' + QUOTENAME(c.name) + '))'
              WHEN TYPE_NAME(c.user_type_id) IN ('geography', 'geometry')
                   THEN QUOTENAME(c.name) + '.STAsBinary()'
              ELSE QUOTENAME(c.name) END
         + ' AS ' + QUOTENAME(c.name) AS nvarchar(max)), ', ') WITHIN GROUP (ORDER BY c.column_id),
       @names = STRING_AGG(CAST(QUOTENAME(c.name) AS nvarchar(max)), ', ') WITHIN GROUP (ORDER BY c.column_id)
FROM tempdb.sys.columns c
WHERE c.object_id = OBJECT_ID('tempdb..#old');

SET @sql = N'
WITH o AS (SELECT ' + @names + N', COUNT_BIG(*) AS n_dup FROM (SELECT ' + @exprs + N' FROM #old) x GROUP BY ' + @names + N'),
     n AS (SELECT ' + @names + N', COUNT_BIG(*) AS n_dup FROM (SELECT ' + @exprs + N' FROM #new) x GROUP BY ' + @names + N')
SELECT ''old_not_in_new'' AS side, COUNT_BIG(*) AS n FROM (SELECT * FROM o EXCEPT SELECT * FROM n) d
UNION ALL
SELECT ''new_not_in_old'', COUNT_BIG(*) FROM (SELECT * FROM n EXCEPT SELECT * FROM o) d;';
EXEC sys.sp_executesql @sql;

/* 7) side-by-side sample of differing rows, as readable values (xml and spatial shown as text).
      This uses ordinary comparison: rows that differ only in case, trailing spaces or duplicate
      count show up in step 6 but not here. */
DECLARE @read nvarchar(max);
SELECT @read = STRING_AGG(CAST(
         CASE WHEN TYPE_NAME(c.user_type_id) IN ('xml', 'text', 'ntext') THEN 'CONVERT(nvarchar(max), ' + QUOTENAME(c.name) + ')'
              WHEN TYPE_NAME(c.user_type_id) IN ('geography', 'geometry', 'hierarchyid') THEN QUOTENAME(c.name) + '.ToString()'
              WHEN TYPE_NAME(c.user_type_id) = 'image' THEN 'CONVERT(varbinary(max), ' + QUOTENAME(c.name) + ')'
              ELSE QUOTENAME(c.name) END
         + ' AS ' + QUOTENAME(c.name) AS nvarchar(max)), ', ') WITHIN GROUP (ORDER BY c.column_id)
FROM tempdb.sys.columns c
WHERE c.object_id = OBJECT_ID('tempdb..#old');

SET @sql = N'
SELECT TOP (20) ''old'' AS src, * FROM (SELECT ' + @read + N' FROM #old EXCEPT SELECT ' + @read + N' FROM #new) d
UNION ALL
SELECT TOP (20) ''new'', *       FROM (SELECT ' + @read + N' FROM #new EXCEPT SELECT ' + @read + N' FROM #old) d
ORDER BY 2, 1;';
EXEC sys.sp_executesql @sql;
