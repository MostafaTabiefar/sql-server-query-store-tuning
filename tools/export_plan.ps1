<#
.SYNOPSIS
  Exports Query Store plans (by plan_id) to .sqlplan files you can open in SSMS or read with plan_tree.py.

.EXAMPLE
  .\export_plan.ps1 -Server myserver -Database mydb -PlanIds 1234,5678 -OutDir ..\plans

.NOTES
  - Uses Windows authentication. No passwords are stored or asked for.
  - Query Store plans are *estimated* plans: no per-operator actual rows. Actual runtime numbers
    live in sys.query_store_runtime_stats. For an actual plan, use LAST_QUERY_PLAN_STATS and
    sys.dm_exec_query_plan_stats, or run the query with SET STATISTICS XML ON.
  - Reads through SqlClient rather than sqlcmd, so plans longer than 8000 characters are not truncated.
#>
param(
    [Parameter(Mandatory)] [string]$Server,
    [Parameter(Mandatory)] [string]$Database,
    [Parameter(Mandatory)] [long[]]$PlanIds,
    [string]$OutDir = '.\plans'
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null

$cn = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=$Database;Integrated Security=SSPI;TrustServerCertificate=True;Connect Timeout=60"
$cn.Open()
try {
    foreach ($id in $PlanIds) {
        $cmd = $cn.CreateCommand()
        $cmd.CommandTimeout = 300
        $cmd.CommandText = 'SELECT p.query_id, p.query_plan FROM sys.query_store_plan p WHERE p.plan_id = @id'
        [void]$cmd.Parameters.AddWithValue('@id', $id)
        $r = $cmd.ExecuteReader()
        if ($r.Read()) {
            $qid = $r.GetInt64(0); $xml = $r.GetString(1)
            $path = Join-Path $OutDir ("q{0}_p{1}.sqlplan" -f $qid, $id)
            [System.IO.File]::WriteAllText($path, $xml, (New-Object System.Text.UTF8Encoding($false)))
            "saved $path ($($xml.Length) chars)"
        } else { "plan_id $id not found" }
        $r.Close()
    }
} finally { $cn.Close() }
