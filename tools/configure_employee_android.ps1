# Run from existing Flutter project root. The native scaffold is intentionally local.
$ErrorActionPreference = 'Stop'
$manifest = Join-Path (Get-Location).Path 'android\app\src\main\AndroidManifest.xml'
if (!(Test-Path $manifest)) { throw 'AndroidManifest.xml not found. Run from your existing Flutter project.' }
$xml = Get-Content $manifest -Raw
if ($xml -notmatch '<application\b') { throw 'Inspect AndroidManifest.xml before proceeding.' }
if ($xml -match '<application\b[^>]*android:label="[^"]*"') {
    $xml = ([regex]'(<application\b[^>]*?android:label=)"[^"]*"').Replace($xml,'$1"Smart Developer ERP"',1)
} else {
    $xml = ([regex]'<application\b').Replace($xml,'<application android:label="Smart Developer ERP"',1)
}
if ($xml -notmatch 'android.permission.POST_NOTIFICATIONS') {
    $xml = ([regex]'(<manifest\b[^>]*>)').Replace($xml,('$1'+[Environment]::NewLine+'    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />'),1)
}
Set-Content -Path $manifest -Value $xml -Encoding UTF8
Write-Host 'Android launcher name and notification permission configured.'
