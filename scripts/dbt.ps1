# Run dbt with the database settings from .env.
# Usage (from the repo root):  .\scripts\dbt.ps1 build
#                              .\scripts\dbt.ps1 source freshness
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$DbtArgs)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'
if (-not (Test-Path $envFile)) { throw "Missing $envFile. Copy .env.example to .env first." }

# Load KEY=VALUE lines into this process only; nothing is written anywhere.
Get-Content $envFile | Where-Object { $_ -match '^\s*[A-Za-z_][A-Za-z0-9_]*\s*=' } | ForEach-Object {
    $name, $value = $_ -split '=', 2
    Set-Item -Path "Env:$($name.Trim())" -Value $value.Trim()
}

Push-Location (Join-Path $root 'dbt_project')
try {
    & (Join-Path $root '.venv\Scripts\dbt.exe') @DbtArgs
    $code = $LASTEXITCODE
}
finally {
    Pop-Location
}
exit $code
