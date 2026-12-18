[CmdletBinding()]
param([ValidateSet('Probe','Build','Install','Release','Signed','Devices','Tunnel')][string]$Mode='Probe',
      [string]$Project='.',[string]$Device='')
$ErrorActionPreference='Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location (Join-Path $root $Project)
try {
    if (-not (Test-Path Package.swift)) {throw 'Missing Package.swift'}
    if (-not (Get-Command xcross -ErrorAction SilentlyContinue)) {throw 'xcross not found. Use the existing Windows workstation.'}
    if ($Mode -in @('Release','Signed') -and (Test-Path build)) {
        if (@(Get-ChildItem build -Filter *.ipa -Recurse -File).Count -gt 0) {
            throw 'Archive existing IPA outside build first. No existing files were removed.'
        }
    }
    switch($Mode) {
        'Probe' {
            xcross --version
            if ($LASTEXITCODE -ne 0) {throw 'Version check failed'}
            xcross swift build --help
        }
        'Devices' { xcross inspect devices }
        'Tunnel' { xcross tunnel --wifi }
        'Build' { & .\build-windows.bat }
        'Install' { & .\install-windows.bat }
        'Release' { & .\release-windows.bat }
        'Signed' {
            if ($Device -notmatch '^[A-Fa-f0-9-]{12,64}$') {throw 'Provide a local device identifier'}
            & .\sign-release-windows.bat -u $Device
        }
    }
    if ($LASTEXITCODE -ne 0) {throw "xcross returned $LASTEXITCODE"}
    if ($Mode -in @('Release','Signed')) {
        $files = @(Get-ChildItem build -Filter *.ipa -Recurse -File)
        if ($files.Count -ne 1) {throw 'Need exactly one new IPA in a clean build directory'}
        $flags = @()
        if (Test-Path Config/WidgetEnabled) { $flags += '--widgets' }
        python "$root\Tools\check_ipa.py" $files[0].FullName @flags
        if ($LASTEXITCODE -ne 0) {throw 'IPA structural checks failed'}
        Get-FileHash -Algorithm SHA256 -LiteralPath $files[0].FullName
    }
} finally { Pop-Location }
