param(
    [string]$Database = "tedw",
    [string]$DbUser = "postgres",
    [string]$PgHost = "localhost",
    [int]$PgPort = 5432
)

$ErrorActionPreference = "Stop"

Set-Location $PSScriptRoot

New-Item -ItemType Directory -Force evidence | Out-Null

function Invoke-DbFile {
    param(
        [string]$File,
        [string]$LoadDate
    )

    Write-Output "Executing $File"

    $psqlArgs = @(
        "-X",
        "-h", $PgHost,
        "-p", $PgPort,
        "-U", $DbUser,
        "-d", $Database,
        "-v", "ON_ERROR_STOP=1",
        "-P", "pager=off"
    )

    if ($LoadDate) {
        $psqlArgs += @("-v", "load_date=$LoadDate")
    }

    $psqlArgs += @("-f", $File)

    & psql @psqlArgs

    if ($LASTEXITCODE -ne 0) {
        throw "SQL execution failed: $File"
    }
}

function Invoke-DbCommand {
    param([string]$Sql)

    & psql -X -h $PgHost -p $PgPort -U $DbUser -d $Database -v ON_ERROR_STOP=1 -P pager=off -c $Sql

    if ($LASTEXITCODE -ne 0) {
        throw "Database command failed."
    }
}

$oldPassword = $env:PGPASSWORD
$securePassword = Read-Host "Enter PostgreSQL password" -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)

try {

    $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)

    $serverVersion = & psql -X -h $PgHost -p $PgPort -U $DbUser -d postgres -Atc "SHOW server_version_num;"

    if ($LASTEXITCODE -ne 0) {
        throw "Unable to connect to PostgreSQL."
    }

    if ([int]$serverVersion -lt 160000 -or [int]$serverVersion -ge 170000) {
        throw "PostgreSQL 16 is required."
    }

    & createdb -h $PgHost -p $PgPort -U $DbUser $Database

    if ($LASTEXITCODE -ne 0) {
        throw "Database creation failed. Use a new database name."
    }

    # Shared dimensions and original source
    Invoke-DbFile "shared/01_shared_dimensions.sql"
    Invoke-DbFile "source/01_grades_source.sql"

    # Initial load
    Invoke-DbFile "sql/01_model.sql"
    Invoke-DbFile "sql/02_staging_cleaning.sql"
    Invoke-DbFile "sql/03_load.sql" "2026-06-07"
    Invoke-DbFile "sql/04_quality_tests.sql"

    # CDC
    Invoke-DbFile "sql/05_cdc_before.sql"
    Invoke-DbFile "source/02_grades_changes.sql"
    Invoke-DbFile "sql/02_staging_cleaning.sql"
    Invoke-DbFile "sql/03_load.sql" "2026-06-10"
    Invoke-DbFile "sql/04_quality_tests.sql"
    Invoke-DbFile "sql/06_cdc_evidence.sql"
    Invoke-DbFile "sql/07_gwa_cdc.sql"
    Invoke-DbFile "sql/08_schema_check.sql"

    # Idempotent rerun
    Invoke-DbCommand "CREATE TABLE IF NOT EXISTS audit.grade_after_cdc AS SELECT * FROM mart.fct_grade;"

    Invoke-DbFile "sql/02_staging_cleaning.sql"
    Invoke-DbFile "sql/03_load.sql" "2026-06-10"
    Invoke-DbFile "sql/04_quality_tests.sql"
    Invoke-DbFile "sql/09_rerun_verify.sql"

    # Analytics, performance and security
    Invoke-DbFile "sql/10_analytics.sql"
    Invoke-DbFile "sql/11_performance.sql"
    Invoke-DbFile "sql/12_security.sql"
    Invoke-DbFile "sql/13_security_test.sql"
    Invoke-DbFile "sql/14_integration.sql"
    Invoke-DbFile "sql/15_recovery_totals.sql"

    Write-Output "TEDW REBUILD COMPLETED SUCCESSFULLY"

}
finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    $securePassword.Dispose()

    if ($null -eq $oldPassword) {
        Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    }
    else {
        $env:PGPASSWORD = $oldPassword
    }
}
