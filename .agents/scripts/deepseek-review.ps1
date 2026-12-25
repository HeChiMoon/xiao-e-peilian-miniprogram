# Docs: https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes#deepseek-review
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Task,

    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$InputPath,

    [string]$Model,
    [string]$BaseUrl
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
try {
    [Console]::OutputEncoding = $utf8NoBom
}
catch {
}
$OutputEncoding = $utf8NoBom

$localAppData = [Environment]::GetFolderPath('LocalApplicationData')
if ([string]::IsNullOrWhiteSpace($localAppData)) {
    throw 'Windows LocalAppData could not be located.'
}
$configPath = Join-Path $localAppData 'Codex\deepseek-review.json'
$storedConfig = $null
if (Test-Path -LiteralPath $configPath -PathType Leaf) {
    try {
        $storedConfig = [System.IO.File]::ReadAllText($configPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    }
    catch {
        throw "Could not read DeepSeek settings at $configPath. Run configure-deepseek.ps1 again."
    }
}

$storedModel = $null
$storedBaseUrl = $null
$storedProtectedKey = $null
if ($null -ne $storedConfig) {
    $property = $storedConfig.PSObject.Properties['Model']
    if ($null -ne $property) { $storedModel = [string]$property.Value }
    $property = $storedConfig.PSObject.Properties['BaseUrl']
    if ($null -ne $property) { $storedBaseUrl = [string]$property.Value }
    $property = $storedConfig.PSObject.Properties['ApiKeyProtected']
    if ($null -ne $property) { $storedProtectedKey = [string]$property.Value }
}

if ([string]::IsNullOrWhiteSpace($Model)) { $Model = $env:DEEPSEEK_MODEL }
if ([string]::IsNullOrWhiteSpace($Model)) { $Model = $storedModel }
if ([string]::IsNullOrWhiteSpace($Model)) {
    throw 'Run .agents/scripts/configure-deepseek.ps1 before reviewing.'
}

if ([string]::IsNullOrWhiteSpace($BaseUrl)) { $BaseUrl = $env:DEEPSEEK_BASE_URL }
if ([string]::IsNullOrWhiteSpace($BaseUrl)) { $BaseUrl = $storedBaseUrl }
if ([string]::IsNullOrWhiteSpace($BaseUrl)) { $BaseUrl = 'https://api.deepseek.com' }

$apiKey = $env:DEEPSEEK_API_KEY
$keyPointer = [IntPtr]::Zero

try {
    if ([string]::IsNullOrWhiteSpace($apiKey)) {
        if ([string]::IsNullOrWhiteSpace($storedProtectedKey)) {
            throw 'Run .agents/scripts/configure-deepseek.ps1 before reviewing.'
        }
        try {
            $secureKey = ConvertTo-SecureString -String $storedProtectedKey
        }
        catch {
            throw 'The encrypted API key cannot be opened for this Windows user. Run configure-deepseek.ps1 again.'
        }
        $keyPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureKey)
        $apiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($keyPointer)
    }

    $parsedBaseUrl = $null
    if (-not [Uri]::TryCreate($BaseUrl, [UriKind]::Absolute, [ref]$parsedBaseUrl)) {
        throw 'The DeepSeek API base URL must be an absolute URL.'
    }
    if ($parsedBaseUrl.Scheme -ne 'https' -and $parsedBaseUrl.Host -notin @('localhost', '127.0.0.1')) {
        throw 'The DeepSeek API URL must use HTTPS, except for localhost testing.'
    }

    $resolvedInput = (Resolve-Path -LiteralPath $InputPath).Path
    $reviewInput = [System.IO.File]::ReadAllText($resolvedInput, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($reviewInput)) {
        throw "Review input is empty: $resolvedInput"
    }
    if ($reviewInput.Length -gt 300000) {
        throw 'Review input exceeds 300,000 characters. Split it into smaller reviews.'
    }

    $messages = @(
        @{
            role = 'system'
            content = 'You are a read-only reviewer. Do not edit files or rewrite the submission. Report only actionable findings, each with severity, location, evidence, impact, and a suggested correction. Do not invent facts. If there are no blocking findings, say so clearly.'
        },
        @{
            role = 'user'
            content = "Task and acceptance criteria:`n$Task`n`nReview input:`n$reviewInput"
        }
    )

    $payload = @{
        model = $Model
        messages = $messages
        stream = $false
    } | ConvertTo-Json -Depth 8 -Compress

    $body = [Text.Encoding]::UTF8.GetBytes($payload)
    if ($body.Length -gt 1500000) {
        throw 'Serialized review request exceeds 1.5 MB. Split it into smaller reviews.'
    }

    $endpoint = $BaseUrl.TrimEnd('/')
    if (-not $endpoint.EndsWith('/chat/completions', [StringComparison]::OrdinalIgnoreCase)) {
        $endpoint += '/chat/completions'
    }

    $responseText = $null
    try {
        $webResp = Invoke-WebRequest -UseBasicParsing -Method Post -Uri $endpoint `
            -Headers @{ Authorization = "Bearer $apiKey" } `
            -ContentType 'application/json; charset=utf-8' `
            -TimeoutSec 120 `
            -Body $body
        $rawStream = $webResp.RawContentStream
        if ($null -ne $rawStream) {
            if ($rawStream.CanSeek) {
                $rawStream.Position = 0
            }
            $reader = New-Object System.IO.StreamReader($rawStream, [System.Text.Encoding]::UTF8, $true)
            try {
                $responseText = $reader.ReadToEnd()
            }
            finally {
                $reader.Dispose()
            }
        }
        else {
            $responseText = [string]$webResp.Content
        }
    }
    catch {
        $detail = $_.ErrorDetails.Message
        if ([string]::IsNullOrWhiteSpace($detail)) { $detail = $_.Exception.Message }
        throw "DeepSeek request to $endpoint failed: $detail"
    }

    $response = $responseText | ConvertFrom-Json
    $choicesProperty = $response.PSObject.Properties['choices']
    if ($null -eq $choicesProperty) {
        throw 'DeepSeek response did not contain a choices field.'
    }
    $choices = @($choicesProperty.Value)
    if ($choices.Count -lt 1) {
        throw 'DeepSeek returned no choices.'
    }

    $messageProperty = $choices[0].PSObject.Properties['message']
    if ($null -eq $messageProperty -or $null -eq $messageProperty.Value) {
        throw 'DeepSeek response did not contain a message.'
    }
    $contentProperty = $messageProperty.Value.PSObject.Properties['content']
    if ($null -eq $contentProperty -or [string]::IsNullOrWhiteSpace([string]$contentProperty.Value)) {
        throw 'DeepSeek returned an empty review.'
    }

    $finishReasonProperty = $choices[0].PSObject.Properties['finish_reason']
    if ($null -ne $finishReasonProperty -and $finishReasonProperty.Value -eq 'length') {
        Write-Warning 'DeepSeek review was truncated because it reached the model output limit.'
    }
    [string]$contentProperty.Value
}
finally {
    if ($keyPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($keyPointer)
    }
    $apiKey = $null
}
