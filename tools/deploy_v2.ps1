<#
.SYNOPSIS
  Deploys a reviewed "v2" rewrite of a stored procedure or view, safely.

.DESCRIPTION
  A v2 file keeps the current code next to each replaced step as comment lines starting with
  "--OLD|", so a reviewer sees old and new side by side. This script:
    1. strips the --OLD| lines into deploy_clean\<file>
    2. syntax-checks the clean file with SET PARSEONLY ON (nothing executes)
    3. reads the LIVE definition and writes backup\ROLLBACK_<object>_<stamp>.sql (CREATE -> ALTER).
       If the backup cannot be written, it aborts and nothing is altered.
    4. runs the ALTER

  The database comes from the first "USE [db]" line of the file, unless -Database is given, and is
  passed to sqlcmd with -d. Before connecting, the file is rejected if it contains sqlcmd directives
  (:r, :connect, !!), SET PARSEONLY OFF, or anything other than exactly one ALTER PROCEDURE/VIEW.
  Windows authentication only.

.EXAMPLE
  .\deploy_v2.ps1 -Server myserver -File 05a_sp_fact_orders_v2.sql -DryRun   # clean + parse check only
  .\deploy_v2.ps1 -Server myserver -File 05a_sp_fact_orders_v2.sql           # backup, then ALTER
#>
param(
    [Parameter(Mandatory)] [string]$Server,
    [Parameter(Mandatory)] [string]$File,
    [string]$Database,
    [string]$Sqlcmd = 'sqlcmd',
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$src = if ([System.IO.Path]::IsPathRooted($File)) { $File } else { Join-Path (Get-Location) $File }
$base = Split-Path $src -Parent
$name = Split-Path $src -Leaf
$outDir = Join-Path $base 'deploy_clean'
New-Item -ItemType Directory -Force $outDir | Out-Null
$clean = Join-Path $outDir $name
$utf8Bom = New-Object System.Text.UTF8Encoding($true)

$lines = [System.IO.File]::ReadAllLines($src, [System.Text.Encoding]::UTF8)
$kept = $lines | Where-Object { $_ -notmatch '^\s*--OLD\|' }
[System.IO.File]::WriteAllLines($clean, $kept, $utf8Bom)
"source lines: $($lines.Count) -> deployed lines: $($kept.Count)  ($clean)"
if ($kept -match '--OLD\|') { throw 'clean file still contains --OLD| lines' }

$text = $kept -join "`n"
if (-not $Database) {
    $mu = [regex]::Match($text, '(?im)^\s*USE\s+\[?(\w+)\]?')
    if (-not $mu.Success) { throw 'no USE [db] in file and no -Database given' }
    $Database = $mu.Groups[1].Value
}
$mo = [regex]::Match($text, 'ALTER\s+(PROCEDURE|PROC|VIEW)\s+\[?(\w+)\]?\.\[?(\w+)\]?', 'IgnoreCase')
if (-not $mo.Success) { throw 'could not find ALTER PROCEDURE/VIEW <schema>.<name>' }
$obj = "$($mo.Groups[2].Value).$($mo.Groups[3].Value)"
"target: $Database.$obj"

# Guards before any connection. PARSEONLY is not a sandbox, and sqlcmd runs ':' and '!!' directives itself.
$bad = @($kept | Where-Object { $_ -match '^\s*(:[A-Za-z!]|!!)' })
if ($bad.Count) { throw "sqlcmd directive in file (not allowed): $($bad[0].Trim())" }
$code = [regex]::Replace([regex]::Replace($text, '(?s)/\*.*?\*/', ''), '--[^\n]*', '')
if ($code -match '(?i)SET\s+PARSEONLY\s+OFF') { throw 'file contains SET PARSEONLY OFF' }
$nAlter = [regex]::Matches($code, '(?i)\bALTER\s+(PROCEDURE|PROC|VIEW)\b').Count
$nCreate = [regex]::Matches($code, '(?i)\bCREATE\s+(OR\s+ALTER\s+)?(PROCEDURE|PROC|VIEW|FUNCTION|TRIGGER)\b').Count
if ($nAlter -ne 1 -or $nCreate -ne 0) { throw "expected exactly one ALTER PROCEDURE/VIEW and no CREATE module (found ALTER=$nAlter, CREATE=$nCreate)" }

# Parse-only syntax check. Nothing is executed.
$po = Join-Path $outDir ('_parse_' + $name)
[System.IO.File]::WriteAllText($po, "SET PARSEONLY ON;`r`nGO`r`n" + [System.IO.File]::ReadAllText($clean, [System.Text.Encoding]::UTF8), $utf8Bom)
& $Sqlcmd -S $Server -d $Database -E -C -l 60 -b -f 65001 -i $po
if ($LASTEXITCODE -ne 0) { throw 'parse check failed' }
Remove-Item $po
'parse check: OK'
if ($DryRun) { 'DryRun: nothing executed.'; return }

# Rollback backup from the live definition. No backup means no ALTER.
$cn = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=$Database;Integrated Security=SSPI;TrustServerCertificate=True;Connect Timeout=60"
$cn.Open()
$cmd = $cn.CreateCommand(); $cmd.CommandText = 'SELECT OBJECT_DEFINITION(OBJECT_ID(@n))'; [void]$cmd.Parameters.AddWithValue('@n', $obj)
$def = [string]$cmd.ExecuteScalar(); $cn.Close()
if ([string]::IsNullOrWhiteSpace($def) -or $def -notmatch 'CREATE\s+(OR\s+ALTER\s+)?(PROCEDURE|PROC|VIEW)') { throw "backup failed: could not read current definition of $Database.$obj" }
$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$bkDir = Join-Path $base 'backup'; New-Item -ItemType Directory -Force $bkDir | Out-Null
$bk = Join-Path $bkDir "ROLLBACK_${obj}_$stamp.sql"
$hdr = "/*  BACKUP of $Database.$obj taken $stamp, right before deploying $name.`r`n    ROLLBACK: run this file as-is (original definition, CREATE converted to ALTER).`r`n*/`r`nUSE [$Database];`r`nGO`r`n"
$alt = [regex]::Replace($def, 'CREATE\s+(OR\s+ALTER\s+)?(PROCEDURE|PROC|VIEW)', 'ALTER $2', 'IgnoreCase')
[System.IO.File]::WriteAllText($bk, $hdr + $alt + "`r`nGO`r`n", $utf8Bom)
"backup: $bk ($($def.Length) chars)"

& $Sqlcmd -S $Server -d $Database -E -C -l 60 -b -f 65001 -i $clean
if ($LASTEXITCODE -ne 0) { throw "ALTER failed (exit $LASTEXITCODE)" }
'ALTER: OK'
