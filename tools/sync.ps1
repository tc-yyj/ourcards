param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Update', 'Publish')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

function Invoke-ProjectGit {
    param([string[]]$Arguments)
    & git -C $projectRoot @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw ('Git failed (exit {0}): {1}' -f $LASTEXITCODE, ($Arguments -join ' '))
    }
}

try {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'Install Git for Windows and Git LFS first.'
    }
    $null = Invoke-ProjectGit -Arguments @('rev-parse', '--show-toplevel')
    $null = Invoke-ProjectGit -Arguments @('lfs', 'version')
    $upstream = Invoke-ProjectGit -Arguments @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}')
    Write-Host ('Project: {0}' -f $projectRoot)
    Write-Host ('Upstream: {0}' -f $upstream)
    $changes = @(Invoke-ProjectGit -Arguments @('status', '--porcelain=v1', '--untracked-files=all'))

    if ($Action -eq 'Update') {
        if ($changes.Count -gt 0) {
            Invoke-ProjectGit -Arguments @('status', '--short')
            throw 'Local changes exist. Save and publish them before updating. No files were discarded.'
        }
        Invoke-ProjectGit -Arguments @('pull', '--ff-only')
        Invoke-ProjectGit -Arguments @('lfs', 'pull')
        Write-Host 'Update completed. You can open the demo now.'
    }
    else {
        if ($changes.Count -gt 0) {
            Invoke-ProjectGit -Arguments @('status', '--short')
            $message = Read-Host 'Describe this change (blank cancels)'
            if ([string]::IsNullOrWhiteSpace($message)) {
                throw 'Cancelled. No commit or upload was made.'
            }
            Invoke-ProjectGit -Arguments @('add', '-A')
            Invoke-ProjectGit -Arguments @('commit', '-m', $message)
        }
        else {
            Write-Host 'No new local file changes. Checking for commits to push.'
        }
        Invoke-ProjectGit -Arguments @('push')
        Write-Host 'Publish completed. The other checkout can update now.'
    }
    exit 0
}
catch {
    Write-Host ('STOPPED: {0}' -f $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Your existing files and commits were kept. Resolve the issue before retrying.'
    exit 1
}
