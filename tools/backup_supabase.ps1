# Full backup of the live Scholaris Supabase database (schemas public, auth,
# storage) with the PostgreSQL 17 command-line tools.
#
#   powershell -ExecutionPolicy Bypass -File tools\backup_supabase.ps1
#
# It asks for the database password (Supabase > Project Settings > Database)
# without showing it, keeps it only in this process, and writes to
# C:\scholaris-backups\<date-time>\ — outside the repo, because a backup holds
# real account emails and student data. Never commit or share backup files.
#
# Output:
#   scholaris.dump        custom format, for pg_restore (whole or per table)
#   scholaris.sql         the same as plain SQL, readable in any editor
#   contents.txt          every table, view and function in the dump
#   SHA256SUMS.txt        checksums, to check a copy later
#
# Stored files (storage buckets) are NOT in a database dump; see
# docs/BACKUPS.md.

param(
  [string]$OutRoot = 'C:\scholaris-backups',
  [string]$PgBin = 'C:\Program Files\PostgreSQL\17\bin'
)

$ErrorActionPreference = 'Stop'

# Session pooler: works on IPv4 networks (the direct host is IPv6-only).
$dbHost = 'aws-0-ap-southeast-1.pooler.supabase.com'
$dbPort = '5432'
$dbUser = 'postgres.yqwbarzxpduzmtrxnrbm'
$dbName = 'postgres'

$pgDump = Join-Path $PgBin 'pg_dump.exe'
$pgRestore = Join-Path $PgBin 'pg_restore.exe'
if (-not (Test-Path $pgDump)) {
  throw "pg_dump not found at $pgDump. Install PostgreSQL 17 command-line tools first."
}

$stamp = Get-Date -Format 'yyyy-MM-dd_HHmm'
$outDir = Join-Path $OutRoot $stamp
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$secure = Read-Host -AsSecureString 'Supabase database password (hidden)'
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
  $env:PGSSLMODE = 'require'
  $common = @('--host', $dbHost, '--port', $dbPort, '--username', $dbUser,
              '--dbname', $dbName, '--no-password',
              '--schema', 'public', '--schema', 'auth', '--schema', 'storage')

  Write-Host "Backing up to $outDir ..."
  & $pgDump @common --format custom --file (Join-Path $outDir 'scholaris.dump')
  if ($LASTEXITCODE -ne 0) { throw "pg_dump (custom) failed with exit code $LASTEXITCODE" }
  & $pgDump @common --format plain --file (Join-Path $outDir 'scholaris.sql')
  if ($LASTEXITCODE -ne 0) { throw "pg_dump (plain) failed with exit code $LASTEXITCODE" }
}
finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}

& $pgRestore --list (Join-Path $outDir 'scholaris.dump') |
  Out-File -Encoding utf8 (Join-Path $outDir 'contents.txt')

Get-ChildItem $outDir -File -Include *.dump, *.sql -Recurse |
  Get-FileHash -Algorithm SHA256 |
  ForEach-Object { "$($_.Hash.ToLower())  $(Split-Path $_.Path -Leaf)" } |
  Out-File -Encoding utf8 (Join-Path $outDir 'SHA256SUMS.txt')

$tables = (Select-String -Path (Join-Path $outDir 'contents.txt') -Pattern ' TABLE DATA ').Count
Write-Host ''
Write-Host "Done: $outDir"
Write-Host "Tables with data: $tables"
Get-ChildItem $outDir | Format-Table Name, Length -AutoSize
