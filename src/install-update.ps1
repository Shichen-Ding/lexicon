param(
    [Parameter(Mandatory=$true)][string]$Staging,
    [Parameter(Mandatory=$true)][string]$Application,
    [Parameter(Mandatory=$true)][int]$LexiconPid,
    [switch]$Quiet,
    [switch]$Background,
    [string]$SettingsFile
)

$ErrorActionPreference = 'Stop'
$destination = Split-Path -LiteralPath $Application
$files = Join-Path $Staging 'files'
$backup = Join-Path $Staging 'backup'
$changed = [System.Collections.Generic.List[string]]::new()
$failure = $null
$rollbackFailed = $false

try {
    Expand-Archive -LiteralPath (Join-Path $Staging 'update.zip') -DestinationPath $files
    if (!(Test-Path -LiteralPath (Join-Path $files 'lexicon.exe') -PathType Leaf) -or
        !(Test-Path -LiteralPath (Join-Path $files 'platforms/qwindows.dll') -PathType Leaf)) {
        throw 'The download is missing required Lexicon files.'
    }

    $running = Get-Process -Id $LexiconPid -ErrorAction SilentlyContinue
    if ($Background) {
        if ($running) { $running.WaitForExit() }
        $settings = Get-Content -LiteralPath $SettingsFile -Raw -ErrorAction SilentlyContinue
        if (!$settings -or !($settings | ConvertFrom-Json).automaticUpdates) {
            Remove-Item -LiteralPath $Staging -Recurse -Force
            exit 0
        }
    } elseif ($running -and !$running.WaitForExit(30000)) {
        throw 'Lexicon did not close in time.'
    }

    foreach ($file in Get-ChildItem -LiteralPath $files -Recurse -File -Force) {
        $relative = $file.FullName.Substring($files.Length + 1)
        $target = Join-Path $destination $relative
        $previous = Join-Path $backup $relative
        $folder = Split-Path -LiteralPath $target

        if (Test-Path -LiteralPath $target -PathType Leaf) {
            New-Item -ItemType Directory -Force -Path (Split-Path -LiteralPath $previous) | Out-Null
            Copy-Item -LiteralPath $target -Destination $previous
        }

        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $changed.Add($relative)
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }
} catch {
    $failure = $_.Exception.Message
    for ($index = $changed.Count - 1; $index -ge 0; $index--) {
        $relative = $changed[$index]
        $target = Join-Path $destination $relative
        $previous = Join-Path $backup $relative
        try {
            if (Test-Path -LiteralPath $previous -PathType Leaf) {
                Copy-Item -LiteralPath $previous -Destination $target -Force
            } elseif (Test-Path -LiteralPath $target -PathType Leaf) {
                Remove-Item -LiteralPath $target -Force
            }
        } catch {
            $rollbackFailed = $true
        }
    }
    if ($rollbackFailed) {
        $failure += "`nSome files could not be restored. The backup is in $backup"
    }
}

try {
    if (!$Background -and !(Get-Process -Id $LexiconPid -ErrorAction SilentlyContinue)) {
        Start-Process -FilePath $Application -WorkingDirectory $destination
    }
} catch {
    $failure = "$failure`nOpen Lexicon from $destination to restart it."
}

if ($failure -and !$Quiet) {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show($failure, 'Lexicon update')
}
if (!$rollbackFailed) {
    Remove-Item -LiteralPath $Staging -Recurse -Force
}
if ($failure) {
    [Console]::Error.WriteLine($failure)
    exit 1
}
