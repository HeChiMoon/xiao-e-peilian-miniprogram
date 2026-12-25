# Docs: https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes#configure-deepseek
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$defaultModel = 'deepseek-flash'
$model = Read-Host "DeepSeek model ID [$defaultModel]"
if ([string]::IsNullOrWhiteSpace($model)) {
    $model = $defaultModel
}

$defaultBaseUrl = 'https://api.deepseek.com'
$baseUrl = Read-Host "DeepSeek API base URL [$defaultBaseUrl]"
if ([string]::IsNullOrWhiteSpace($baseUrl)) {
    $baseUrl = $defaultBaseUrl
}
$baseUrl = $baseUrl.TrimEnd('/')
$parsedBaseUrl = $null
if (-not [Uri]::TryCreate($baseUrl, [UriKind]::Absolute, [ref]$parsedBaseUrl)) {
    throw 'The API base URL must be an absolute URL.'
}
if ($parsedBaseUrl.Scheme -ne 'https' -and $parsedBaseUrl.Host -notin @('localhost', '127.0.0.1')) {
    throw 'Use HTTPS for a remote API endpoint.'
}

$secureKey = Read-Host 'DeepSeek API key (input is hidden)' -AsSecureString
if ($secureKey.Length -eq 0) {
    throw 'A DeepSeek API key is required.'
}
$protectedKey = ConvertFrom-SecureString -SecureString $secureKey

$configDirectory = Join-Path $env:LOCALAPPDATA 'Codex'
$configPath = Join-Path $configDirectory 'deepseek-review.json'
New-Item -ItemType Directory -Path $configDirectory -Force | Out-Null
$config = [ordered]@{
    Model = $model
    BaseUrl = $baseUrl
    ApiKeyProtected = $protectedKey
}
$json = $config | ConvertTo-Json -Depth 3
Set-Content -LiteralPath $configPath -Value $json -Encoding UTF8

Write-Host "DeepSeek review configured for model '$model'."
Write-Host "Encrypted user-scoped settings saved outside the project: $configPath"
