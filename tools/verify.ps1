param(
    [string]$EnginePath = 'E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe',
    [switch]$WithUI
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$ReportRoot = Join-Path $ProjectRoot 'builds\qa'
New-Item -ItemType Directory -Path $ReportRoot -Force | Out-Null
if (-not (Test-Path -LiteralPath $EnginePath -PathType Leaf)) { throw "Godot executable not found: $EnginePath" }

$Checks = @(
    'tests/combat_rules.gd',
    'tests/combat_save.gd',
    'tests/energy_feedback.gd',
    'tests/combat_progress.gd',
    'tests/combat_balance_guards.gd',
    'tests/combat_design_audit.gd',
    'tools/combat_data_semantics.gd',
    'tools/combat_coverage.gd',
    'tests/combat_fuzz.gd',
    'tests/run_save.gd',
    'tests/run_audit.gd',
    'tests/run_revision.gd',
    'tests/feedback_flow.gd',
    'tests/run_flow.gd'
    'tests/combat_revision04.gd'
    'tests/run_revision04.gd'
    'tests/combat_revision05.gd'
    'tests/run_revision05.gd'
    'tests/combat_revision052.gd'
    'tests/run_revision052.gd'
    'tests/combat_revision054.gd'
)
if ($WithUI) {
    $Checks += @('scripts/ui/interaction_check.gd','scripts/ui/pointer_check.gd','scripts/ui/battle_layout_check.gd','scripts/ui/card_layout_check.gd','scripts/ui/event_ui_check.gd','scripts/ui/forecast_check.gd','scripts/ui/rule_indicator_check.gd','scripts/ui/hand_fan_check.gd','scripts/ui/feedback_map_emblem_check.gd','scripts/ui/feedback_ui_check.gd')
}
$Results = @()
foreach ($Check in $Checks) {
    $Name = [IO.Path]::GetFileNameWithoutExtension($Check)
    $LogPath = Join-Path $ReportRoot ($Name + '.txt')
    $Started = Get-Date
    Write-Host "CHECK_START $Check"
    & $EnginePath --headless --path $ProjectRoot --script ('res://' + $Check) 2>&1 | Tee-Object -FilePath $LogPath
    $ExitCode = $LASTEXITCODE
    $Log = [IO.File]::ReadAllText($LogPath)
    $Passed = $ExitCode -eq 0 -and $Log -notmatch '(?m)^(SCRIPT ERROR:|ERROR:)'
    $Results += [ordered]@{check=$Check;passed=$Passed;exit_code=$ExitCode;seconds=[Math]::Round(((Get-Date)-$Started).TotalSeconds,2);log=$LogPath}
    if (-not $Passed) {
        $Results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $ReportRoot 'latest_summary.json') -Encoding utf8
        throw "Check failed: $Check. See $LogPath"
    }
    Write-Host "CHECK_PASS $Check"
}
$Results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $ReportRoot 'latest_summary.json') -Encoding utf8
Write-Host "VERIFY_PASSED checks=$($Results.Count) report=$ReportRoot"
