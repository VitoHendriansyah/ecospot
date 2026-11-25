# Run interactively from PowerShell. Passwords are never command-line arguments.
[CmdletBinding()]
param(
    [string]$KeystorePath = (Join-Path $env:USERPROFILE '.ecospot\keys\ecospot-release.jks')
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$propertiesPath = Join-Path $projectRoot 'android\key.properties'
$resolvedKeystore = [IO.Path]::GetFullPath($KeystorePath)
if ((Test-Path -LiteralPath $propertiesPath) -or (Test-Path -LiteralPath $resolvedKeystore)) {
    throw 'Keystore atau key.properties sudah ada. Tidak ditimpa. Ikuti panduan untuk memakai kunci yang sudah ada.'
}
$keytoolPath = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin\keytool.exe' } else { 'keytool.exe' }
if (-not (Get-Command $keytoolPath -ErrorAction SilentlyContinue)) {
    throw 'keytool belum ditemukan. Atur JAVA_HOME ke folder jbr Android Studio sesuai panduan.'
}
function Read-PlainPassword([string]$Prompt) {
    $secureValue = Read-Host $Prompt -AsSecureString
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureValue)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer); $secureValue.Dispose() }
}
function Escape-Property([string]$Value) {
    # java.util.Properties.load(InputStream) reads Latin-1. Escape non-ASCII.
    $builder = [Text.StringBuilder]::new()
    foreach ($character in $Value.ToCharArray()) {
        $number = [int]$character
        if ($number -lt 33 -or $number -gt 126 -or $character -eq '\') {
            [void]$builder.Append(('\u{0:x4}' -f $number))
        } else { [void]$builder.Append($character) }
    }
    return $builder.ToString()
}
$password = $null
$repeat = $null
$previousPassword = [Environment]::GetEnvironmentVariable('ECOSPOT_KEYTOOL_PASSWORD', 'Process')
try {
    $password = Read-PlainPassword 'Buat kata sandi keystore release (minimal 8 karakter)'
    $repeat = Read-PlainPassword 'Ulangi kata sandi'
    if ($password.Length -lt 8 -or $password -cne $repeat) { throw 'Kata sandi terlalu pendek atau tidak sama. Belum ada berkas yang dibuat.' }
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $resolvedKeystore)
    [Environment]::SetEnvironmentVariable('ECOSPOT_KEYTOOL_PASSWORD', $password, 'Process')
    & $keytoolPath -genkeypair -v -keystore $resolvedKeystore -storetype JKS -alias ecospot -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=EcoSpot, OU=Mobile, O=EcoSpot, C=ID' -storepass:env ECOSPOT_KEYTOOL_PASSWORD -keypass:env ECOSPOT_KEYTOOL_PASSWORD
    if ($LASTEXITCODE -ne 0) { throw 'Pembuatan keystore gagal. key.properties belum dibuat; periksa hasil keytool.' }
    $properties = @(
        ('storeFile=' + (Escape-Property ($resolvedKeystore.Replace('\', '/')))),
        ('storePassword=' + (Escape-Property $password)),
        'keyAlias=ecospot',
        ('keyPassword=' + (Escape-Property $password))
    )
    [IO.File]::WriteAllLines($propertiesPath, $properties, [Text.Encoding]::ASCII)
    Write-Output 'Keystore release dan android/key.properties sudah dibuat. Keduanya harus tetap lokal dan dicadangkan dengan aman.'
    Write-Output 'Fingerprint release untuk konfigurasi Firebase/Google:'
    & $keytoolPath -list -v -alias ecospot -keystore $resolvedKeystore -storepass:env ECOSPOT_KEYTOOL_PASSWORD |
        Select-String 'SHA1:|SHA256:'
} finally {
    [Environment]::SetEnvironmentVariable('ECOSPOT_KEYTOOL_PASSWORD', $previousPassword, 'Process')
    $password = $null
    $repeat = $null
}
