$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$modelPath = Join-Path $repoRoot 'Android\av_assistant\android\app\src\main\assets\vosk-model-small-fa-0.42.zip'
$modelUrl = 'https://alphacephei.com/vosk/models/vosk-model-small-fa-0.42.zip'
New-Item -ItemType Directory -Force (Split-Path -Parent $modelPath) | Out-Null
if (-not (Test-Path $modelPath)) {
    Write-Output 'Downloading the official Persian Vosk model archive...'
    Invoke-WebRequest -Uri $modelUrl -OutFile $modelPath -UseBasicParsing
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead($modelPath)
try {
    $required = @('vosk-model-small-fa-0.42/am/final.mdl', 'vosk-model-small-fa-0.42/graph/HCLr.fst')
    $names = @($archive.Entries | ForEach-Object { $_.FullName })
    foreach ($entry in $required) {
        if ($names -notcontains $entry) { throw "The downloaded archive is missing required model content: $entry" }
    }
} finally {
    $archive.Dispose()
}
$file = Get-Item $modelPath
if ($file.Length -lt 40000000) { throw 'The model archive is unexpectedly small; refusing to use it.' }
Write-Output ("Persian Vosk model ready: {0:N1} MB" -f ($file.Length / 1000000))
Write-Output ('Path: ' + $modelPath)
