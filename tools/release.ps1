param(
    [string]$EnginePath = 'E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe',
    [switch]$SkipSmoke,
    [switch]$CreateZip,
    [switch]$CreateSourceZip,
    [switch]$RunPackagedJourneys,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$OutputName = 'windows'
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$ReleaseRoot = Join-Path $ProjectRoot ('builds\' + $OutputName)
if (Test-Path -LiteralPath (Join-Path $ReleaseRoot 'build_manifest.json')) { throw 'Output already contains a frozen manifest. Choose a new OutputName; frozen builds must not be overwritten.' }
$AuditRoot = Join-Path $ReleaseRoot '_audit'
$LogRoot = Join-Path $ReleaseRoot 'logs'
$ExePath = Join-Path $ReleaseRoot 'OurCards.exe'
$PackPath = Join-Path $ReleaseRoot 'OurCards.pck'
$Stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
foreach ($Directory in @($ReleaseRoot,$AuditRoot,$LogRoot)) {
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
}
if (-not (Test-Path -LiteralPath $EnginePath -PathType Leaf)) { throw "Godot executable not found: $EnginePath" }

function Get-SourceManifest {
    $Paths = @((Join-Path $ProjectRoot 'project.godot'),(Join-Path $ProjectRoot 'export_presets.cfg'),(Join-Path $ProjectRoot 'data\generated\content.json'),(Join-Path $ProjectRoot 'data\run_defaults.json'),(Join-Path $ProjectRoot 'data\events.json'))
    foreach ($Folder in @('scripts','scenes','assets')) {
        $Directory = Join-Path $ProjectRoot $Folder
        if (Test-Path -LiteralPath $Directory) {
            $Paths += Get-ChildItem -LiteralPath $Directory -File -Recurse | Where-Object { $_.Name -notlike '*check.gd' -and $_.Extension -notin @('.uid','.import') } | ForEach-Object FullName
        }
    }
    $Files = [ordered]@{}
    foreach ($Path in ($Paths | Sort-Object -Unique)) {
        if (-not $Path.StartsWith($ProjectRoot + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw "Source path escaped project: $Path" }
        $Relative = $Path.Substring($ProjectRoot.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
        $Files[$Relative] = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $Canonical = ($Files.GetEnumerator() | ForEach-Object { $_.Key + ':' + $_.Value }) -join "`n"
    $Hasher = [Security.Cryptography.SHA256]::Create()
    try { $Digest = ([BitConverter]::ToString($Hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($Canonical)))).Replace('-','').ToLowerInvariant() }
    finally { $Hasher.Dispose() }
    return @{Digest=$Digest;Files=$Files}
}

function Invoke-Engine([string[]]$Arguments,[string]$LogPath) {
    & $EnginePath @Arguments 2>&1 | Tee-Object -FilePath $LogPath
    if ($LASTEXITCODE -ne 0) { throw "Godot failed with exit code $LASTEXITCODE. See $LogPath" }
}

function Write-VerifiedZip([string]$ArchivePath,[System.Collections.IDictionary]$Files) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $Resolved = [IO.Path]::GetFullPath($ArchivePath)
    if ([IO.Path]::GetDirectoryName($Resolved) -ne [IO.Path]::GetFullPath($ReleaseRoot)) { throw 'Archive path must stay in builds/windows.' }
    $Pending = $Resolved + '.pending'
    $Stream = [IO.File]::Open($Pending,[IO.FileMode]::Create,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $Archive = [IO.Compression.ZipArchive]::new($Stream,[IO.Compression.ZipArchiveMode]::Create,$false)
    try {
        foreach ($EntryName in $Files.Keys) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($Archive,$Files[$EntryName],$EntryName,[IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $Archive.Dispose(); $Stream.Dispose() }
    $Archive = [IO.Compression.ZipFile]::OpenRead($Pending)
    $EntryHashes = [ordered]@{}
    try {
        if ($Archive.Entries.Count -ne $Files.Count) { throw 'Zip entry count mismatch.' }
        foreach ($Entry in $Archive.Entries) {
            if (-not $Files.Contains($Entry.FullName)) { throw "Unexpected archive entry: $($Entry.FullName)" }
            $EntryStream = $Entry.Open()
            $Hasher = [Security.Cryptography.SHA256]::Create()
            try { $Hash = ([BitConverter]::ToString($Hasher.ComputeHash($EntryStream))).Replace('-','').ToLowerInvariant() }
            finally { $Hasher.Dispose(); $EntryStream.Dispose() }
            $ExpectedHash = (Get-FileHash -LiteralPath $Files[$Entry.FullName] -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($Hash -ne $ExpectedHash) { throw "Archive entry differs from source: $($Entry.FullName)" }
            $EntryHashes[$Entry.FullName] = $Hash
        }
    } finally { $Archive.Dispose() }
    Move-Item -LiteralPath $Pending -Destination $Resolved -Force
    return @{path=$Resolved;bytes=(Get-Item -LiteralPath $Resolved).Length;sha256=(Get-FileHash -LiteralPath $Resolved -Algorithm SHA256).Hash.ToLowerInvariant();entries=$EntryHashes}
}

function Get-SourceArchiveFiles {
    $Paths = @()
    foreach ($Relative in @('project.godot','export_presets.cfg','README.md','.gitignore','data/generated/content.json','data/run_defaults.json','data/events.json','data/generated/verification_cases.json')) {
        $Path = Join-Path $ProjectRoot $Relative
        if (Test-Path -LiteralPath $Path -PathType Leaf) { $Paths += $Path }
    }
    foreach ($Folder in @('scripts','scenes','assets','tools','tests','docs')) {
        $Directory = Join-Path $ProjectRoot $Folder
        if (-not (Test-Path -LiteralPath $Directory)) { continue }
        $Paths += Get-ChildItem -LiteralPath $Directory -File -Recurse -Force | Where-Object {
            $_.FullName -notmatch '[\\/](__pycache__|\.godot|builds)[\\/]' -and
            $_.Extension -notin @('.pyc','.pyo','.tmp','.log','.import','.xlsx','.xls','.docx','.pdf') -and
            $_.Name -notmatch '(snapshot|_report\.json$|_result\.json$)'
        } | ForEach-Object FullName
    }
    $Files = [ordered]@{}
    foreach ($Path in ($Paths | Sort-Object -Unique)) {
        $Relative = $Path.Substring($ProjectRoot.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
        $Files[$Relative] = $Path
    }
    return $Files
}

function Test-SourceArchive([string]$ArchivePath) {
    $VerifyParent = [IO.Path]::GetFullPath((Join-Path $ProjectRoot 'builds\source_verify'))
    $VerifyRoot = [IO.Path]::GetFullPath((Join-Path $VerifyParent ($Stamp + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8))))
    if (-not $VerifyRoot.StartsWith($VerifyParent + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Unexpected source-verification path.' }
    if (Test-Path -LiteralPath $VerifyRoot) { throw 'Source verification requires a new empty directory.' }
    New-Item -ItemType Directory -Path $VerifyRoot -Force | Out-Null
    [IO.Compression.ZipFile]::ExtractToDirectory($ArchivePath,$VerifyRoot)
    if (Test-Path -LiteralPath (Join-Path $VerifyRoot '.godot')) { throw 'Source archive contains an editor cache.' }
    $IconPath = Join-Path $VerifyRoot 'assets\ui\our_cards_icon.svg'
    if (-not (Test-Path -LiteralPath $IconPath -PathType Leaf)) { throw 'Source archive is missing the project icon.' }
    $UidCount = @(Get-ChildItem -LiteralPath $VerifyRoot -Recurse -File -Filter '*.uid').Count
    if ($UidCount -lt 1) { throw 'Source archive is missing resource UID files.' }
    $ImportLog = Join-Path $LogRoot ($Stamp + '_source_import.txt')
    Invoke-Engine @('--headless','--path',$VerifyRoot,'--editor','--import') $ImportLog | Out-Host
    $ImportText = [IO.File]::ReadAllText($ImportLog)
    if ($ImportText -match '(?m)^(SCRIPT ERROR|ERROR):') { throw "Fresh source import failed. See $ImportLog" }
    if (-not (Test-Path -LiteralPath (Join-Path $VerifyRoot '.godot'))) { throw 'Source import did not create a fresh editor cache.' }
    $SourceSmokeLog = Join-Path $LogRoot ($Stamp + '_source_smoke.txt')
    Invoke-Engine @('--headless','--path',$VerifyRoot,'--quit-after','300','--','--smoke') $SourceSmokeLog | Out-Host
    $Line = Get-Content -LiteralPath $SourceSmokeLog | Where-Object { $_.StartsWith('PACKAGE_SMOKE ') } | Select-Object -Last 1
    if (-not $Line) { throw 'Reopened source archive did not produce a smoke result.' }
    $Result = $Line.Substring(14).Trim() | ConvertFrom-Json
    if ($Result.status -ne 'ok' -or $Result.cards -ne $ExpectedCards -or $Result.characters -ne $ExpectedCharacters -or $Result.screen -ne 'battle' -or $Result.hand -lt 1) { throw 'Reopened source archive failed its gameplay smoke test.' }
    return @{passed=$true;extracted_path=$VerifyRoot;fresh_cache=$true;icon_present=$true;uid_files=$UidCount;import_log=$ImportLog;smoke_log=$SourceSmokeLog;smoke=$Result;verified_at_utc=(Get-Date).ToUniversalTime().ToString('o')}
}

function Test-PackagedJourneys {
    $QaScript = Join-Path $ProjectRoot 'tests\run_flow.gd'
    if (-not (Test-Path -LiteralPath $QaScript -PathType Leaf)) { throw 'Missing external journey QA script.' }
    $QaRoot = Join-Path $ProjectRoot 'builds\qa'
    New-Item -ItemType Directory -Path $QaRoot -Force | Out-Null
    $ReportPath = Join-Path $QaRoot ($Stamp + '_packaged_run_flow.json')
    $QaLog = Join-Path $LogRoot ($Stamp + '_packaged_journeys.txt')
    $PackHashBefore = (Get-FileHash -LiteralPath $PackPath -Algorithm SHA256).Hash.ToLowerInvariant()
    Push-Location -LiteralPath $AuditRoot
    try {
        Invoke-Engine @('--headless','--main-pack',$PackPath,'--script',$QaScript,'--',('--report-path='+$ReportPath)) $QaLog | Out-Host
    } finally { Pop-Location }
    if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) { throw 'Packaged journey test did not produce a report.' }
    $Report = Get-Content -LiteralPath $ReportPath -Raw | ConvertFrom-Json
    $Victories = @($Report.autoplay | Where-Object {$_.screen -eq 'victory'}).Count
    $Defeats = @($Report.autoplay | Where-Object {$_.screen -eq 'defeat'}).Count
    if ($Report.status -ne 'passed' -or $Report.failures.Count -ne 0 -or $Report.autoplay.Count -ne 25 -or $Victories -lt 1 -or $Victories + $Defeats -ne 25) { throw 'Packaged journey test failed: all runs must resolve, with at least one complete three-act victory.' }
    $PackHashAfter = (Get-FileHash -LiteralPath $PackPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($PackHashAfter -ne $PackHashBefore) { throw 'Journey test changed the PCK.' }
    $Result = @{passed=$true;assertions=$Report.assertions;runs=$Report.autoplay.Count;wins=$Victories;losses=$Defeats;pck_sha256=$PackHashAfter;qa_script_sha256=(Get-FileHash -LiteralPath $QaScript -Algorithm SHA256).Hash.ToLowerInvariant();report=$ReportPath;log=$QaLog;isolated_working_directory=$AuditRoot;verified_at_utc=(Get-Date).ToUniversalTime().ToString('o')}
    $Result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath ($ReportPath+'.meta.json') -Encoding utf8
    Copy-Item -LiteralPath $ReportPath -Destination (Join-Path $QaRoot 'packaged_run_flow.json') -Force
    $Result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $QaRoot 'packaged_run_flow.meta.json') -Encoding utf8
    return $Result
}

$Before = Get-SourceManifest
$ExpectedContent = Get-Content -LiteralPath (Join-Path $ProjectRoot 'data\generated\content.json') -Raw | ConvertFrom-Json
$ExpectedCards = @($ExpectedContent.cards).Count
$ExpectedCharacters = @($ExpectedContent.characters).Count
if ($ExpectedCards -lt 1 -or $ExpectedCharacters -lt 1) { throw 'Runtime content must contain cards and characters.' }
$EngineVersion = (& $EnginePath --version | Out-String).Trim()
@{started_at_utc=(Get-Date).ToUniversalTime().ToString('o');engine=$EngineVersion;source_sha256=$Before.Digest;source_files=$Before.Files} | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $LogRoot ($Stamp + '_source.json')) -Encoding utf8
$ExportLog = Join-Path $LogRoot ($Stamp + '_export.txt')
Invoke-Engine @('--headless','--path',$ProjectRoot,'--export-release','Windows Desktop',$ExePath) $ExportLog
foreach ($Path in @($ExePath,$PackPath)) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing export output: $Path" }
}
# Delete only the explicitly named obsolete debug wrapper, never directories.
$OldWrapper = [IO.Path]::GetFullPath((Join-Path $ReleaseRoot 'OurCards.console.exe'))
if ([IO.Path]::GetDirectoryName($OldWrapper) -ne [IO.Path]::GetFullPath($ReleaseRoot)) { throw 'Unexpected console-wrapper path.' }
if (Test-Path -LiteralPath $OldWrapper -PathType Leaf) { Remove-Item -LiteralPath $OldWrapper -Force }

@'
config_version=5
[application]
config/name="OurCardsPackageAudit"
'@ | Set-Content -LiteralPath (Join-Path $AuditRoot 'project.godot') -Encoding utf8

@'
extends SceneTree
var entries = []
func _initialize():
    var arguments = OS.get_cmdline_user_args()
    if arguments.size() < 3: quit(2);return
    if not ProjectSettings.load_resource_pack(arguments[0],true): quit(3);return
    visit("res://")
    var required = ["res://data/generated/content.json","res://data/run_defaults.json","res://data/events.json"]
    var missing = []
    for path in required:
        if not FileAccess.file_exists(path):missing.append(path)
    var forbidden = []
    var json_paths = []
    for path in entries:
        if path.ends_with(".json"):json_paths.append(path)
        if path.begins_with("res://tests/") or path.begins_with("res://tools/") or path.begins_with("res://docs/") or path.begins_with("res://builds/") or "check.gd" in path or path.ends_with(".xlsx") or path.ends_with(".docx"):
            forbidden.append(path)
        if path.ends_with(".json") and path not in required:forbidden.append(path)
    var content = JSON.parse_string(FileAccess.get_file_as_string(required[0])) if missing.is_empty() else {}
    var cards = content.get("cards",[]).size()
    var characters = content.get("characters",[]).size()
    var passed = missing.is_empty() and forbidden.is_empty() and cards==arguments[1].to_int() and characters==arguments[2].to_int()
    print("PACK_AUDIT "+JSON.stringify({"passed":passed,"cards":cards,"characters":characters,"file_count":entries.size(),"json_paths":json_paths,"content_sha256":FileAccess.get_sha256(required[0]),"run_defaults_sha256":FileAccess.get_sha256(required[1]),"events_sha256":FileAccess.get_sha256(required[2]),"missing":missing,"forbidden":forbidden,"entries":entries}))
    quit(0 if passed else 4)
func visit(path):
    var directory = DirAccess.open(path)
    if directory==null:return
    directory.include_hidden=true
    directory.list_dir_begin()
    var name=directory.get_next()
    while name!="":
        if name!="." and name!="..":
            var child=path.path_join(name)
            if directory.current_is_dir():visit(child)
            elif child not in ["res://audit.gd","res://project.godot"]:entries.append(child)
        name=directory.get_next()
    directory.list_dir_end()
'@ | Set-Content -LiteralPath (Join-Path $AuditRoot 'audit.gd') -Encoding utf8

$AuditLog = Join-Path $LogRoot ($Stamp + '_pack_audit.txt')
Invoke-Engine @('--headless','--path',$AuditRoot,'--script',(Join-Path $AuditRoot 'audit.gd'),'--',$PackPath,[string]$ExpectedCards,[string]$ExpectedCharacters) $AuditLog
$AuditLine = Get-Content -LiteralPath $AuditLog | Where-Object { $_.StartsWith('PACK_AUDIT ') } | Select-Object -Last 1
if (-not $AuditLine) { throw 'Package audit did not produce a result.' }
$Audit = $AuditLine.Substring(11) | ConvertFrom-Json
if (-not $Audit.passed) { throw 'Package contents failed validation.' }
if ($Audit.content_sha256 -ne $Before.Files['data/generated/content.json'] -or $Audit.run_defaults_sha256 -ne $Before.Files['data/run_defaults.json'] -or $Audit.events_sha256 -ne $Before.Files['data/events.json']) { throw 'Packed JSON differs from source JSON.' }

$ExeStream = [IO.File]::OpenRead($ExePath)
$ExeReader = New-Object IO.BinaryReader($ExeStream)
try {
    $ExeStream.Position = 0x3c
    $PeOffset = $ExeReader.ReadUInt32()
    $ExeStream.Position = $PeOffset + 24 + 68
    $Subsystem = $ExeReader.ReadUInt16()
} finally { $ExeReader.Dispose(); $ExeStream.Dispose() }
if ($Subsystem -ne 2) { throw 'Release executable is not a Windows GUI application.' }

$SmokeResult = $null
if (-not $SkipSmoke) {
    $SmokeLog = Join-Path $LogRoot ($Stamp + '_release_smoke.txt')
    $OutLog = Join-Path $LogRoot ($Stamp + '_release_stdout.txt')
    $ErrLog = Join-Path $LogRoot ($Stamp + '_release_stderr.txt')
    $Arguments = @('--headless','--log-file',('"'+$SmokeLog+'"'),'--quit-after','300','--','--smoke')
    $Process = Start-Process -FilePath $ExePath -ArgumentList $Arguments -WindowStyle Hidden -RedirectStandardOutput $OutLog -RedirectStandardError $ErrLog -PassThru
    if (-not $Process.WaitForExit(30000)) { $Process.Kill(); throw 'Release executable smoke test timed out after 30 seconds.' }
    $SmokeText = ''
    foreach ($Path in @($SmokeLog,$OutLog,$ErrLog)) { if (Test-Path -LiteralPath $Path) { $SmokeText += [IO.File]::ReadAllText($Path) + "`n" } }
    if ($Process.ExitCode -ne 0) { throw "Release executable exited $($Process.ExitCode). See $SmokeLog" }
    $Line = $SmokeText -split "`n" | Where-Object { $_.StartsWith('PACKAGE_SMOKE ') } | Select-Object -Last 1
    if (-not $Line) { throw "Release smoke marker missing. See $SmokeLog" }
    $SmokeResult = $Line.Substring(14).Trim() | ConvertFrom-Json
    $SmokePassed = ($SmokeResult.passed -eq $true) -or ($SmokeResult.status -eq 'ok')
    if (-not $SmokePassed -or $SmokeResult.cards -ne $ExpectedCards -or $SmokeResult.characters -ne $ExpectedCharacters -or $SmokeResult.screen -ne 'battle' -or $SmokeResult.hand -lt 1) { throw 'Release executable smoke test failed.' }
    # Exercise the normal title/UI startup as well; smoke deliberately skips UI construction.
    $NormalLog = Join-Path $LogRoot ($Stamp + '_normal_start.txt')
    $NormalOut = Join-Path $LogRoot ($Stamp + '_normal_stdout.txt')
    $NormalErr = Join-Path $LogRoot ($Stamp + '_normal_stderr.txt')
    $NormalArguments = @('--headless','--log-file',('"'+$NormalLog+'"'),'--quit-after','30')
    $NormalProcess = Start-Process -FilePath $ExePath -ArgumentList $NormalArguments -WindowStyle Hidden -RedirectStandardOutput $NormalOut -RedirectStandardError $NormalErr -PassThru
    if (-not $NormalProcess.WaitForExit(30000)) { $NormalProcess.Kill(); throw 'Normal release startup timed out.' }
    $NormalText = ''
    foreach ($Path in @($NormalLog,$NormalOut,$NormalErr)) { if (Test-Path -LiteralPath $Path) { $NormalText += [IO.File]::ReadAllText($Path) + "`n" } }
    if ($NormalProcess.ExitCode -ne 0 -or $NormalText -match '(?m)^(SCRIPT ERROR|ERROR):') { throw "Normal release startup failed. See $NormalLog" }
}
$PackagedJourneyResult = $null
if ($RunPackagedJourneys) { $PackagedJourneyResult = Test-PackagedJourneys }
$After = Get-SourceManifest
if ($After.Digest -ne $Before.Digest) { throw 'Source changed during export. Rerun release.ps1 after edits settle.' }
$Manifest = [ordered]@{
    built_at_utc = (Get-Date).ToUniversalTime().ToString('o')
    engine = $EngineVersion
    source_sha256 = $Before.Digest
    source_files = $Before.Files
    expected_counts = @{cards=$ExpectedCards;characters=$ExpectedCharacters;enemies=@($ExpectedContent.enemies).Count}
    export_log = $ExportLog
    pack_audit_log = $AuditLog
    pack_audit = $Audit
    executable_smoke = $SmokeResult
    packaged_journeys = $PackagedJourneyResult
    normal_start_passed = (-not $SkipSmoke)
    smoke_skipped = [bool]$SkipSmoke
    windows_subsystem = $Subsystem
    outputs = @{
        'OurCards.exe' = @{bytes=(Get-Item -LiteralPath $ExePath).Length;sha256=(Get-FileHash -LiteralPath $ExePath -Algorithm SHA256).Hash.ToLowerInvariant()}
        'OurCards.pck' = @{bytes=(Get-Item -LiteralPath $PackPath).Length;sha256=(Get-FileHash -LiteralPath $PackPath -Algorithm SHA256).Hash.ToLowerInvariant()}
    }
}
if ($CreateZip) {
    if ($SkipSmoke) { throw 'A distribution zip requires the release executable smoke test.' }
    $InstructionSource = Join-Path $ProjectRoot 'docs\游玩说明.txt'
    if (-not (Test-Path -LiteralPath $InstructionSource -PathType Leaf)) { throw 'Missing docs/游玩说明.txt.' }
    $InstructionOutput = Join-Path $ReleaseRoot '游玩说明.txt'
    Copy-Item -LiteralPath $InstructionSource -Destination $InstructionOutput -Force
    $ZipPath = Join-Path $ReleaseRoot 'OurCards_Windows.zip'
    $DistributionFiles = [ordered]@{'OurCards.exe'=$ExePath;'OurCards.pck'=$PackPath;'游玩说明.txt'=$InstructionOutput}
    $LicenseSource = Join-Path $ProjectRoot 'docs\音效来源与许可.txt'
    if (Test-Path -LiteralPath $LicenseSource -PathType Leaf) {
        $LicenseOutput = Join-Path $ReleaseRoot '音效来源与许可.txt'
        Copy-Item -LiteralPath $LicenseSource -Destination $LicenseOutput -Force
        $DistributionFiles['音效来源与许可.txt'] = $LicenseOutput
    }
    $Manifest['distribution_archive'] = Write-VerifiedZip $ZipPath $DistributionFiles
    Write-Host "ZIP_READY $ZipPath"
}
if ($CreateSourceZip) {
    $SourceZipPath = Join-Path $ReleaseRoot 'OurCards_Source.zip'
    $Manifest['source_archive'] = Write-VerifiedZip $SourceZipPath (Get-SourceArchiveFiles)
    $Manifest['source_reopen'] = Test-SourceArchive $SourceZipPath
    Write-Host "SOURCE_ZIP_READY $SourceZipPath"
}
$FinalSource = Get-SourceManifest
if ($FinalSource.Digest -ne $Before.Digest) { throw 'Runtime source changed during archive creation. Rebuild after edits settle.' }
$Manifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $ReleaseRoot 'build_manifest.json') -Encoding utf8
$Manifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $LogRoot ($Stamp + '_manifest.json')) -Encoding utf8
Write-Host "RELEASE_READY $ExePath source=$($Before.Digest)"
