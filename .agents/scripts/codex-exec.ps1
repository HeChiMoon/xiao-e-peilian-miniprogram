# Docs: https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes#codex-exec
[CmdletBinding()]
param(
    [string]$Prompt,

    [string]$PromptFile,

    [ValidateSet('read-only', 'workspace-write')]
    [string]$Sandbox = 'workspace-write',

    [string]$Model = 'gpt-6.2-sol',

    [switch]$HighDifficulty,

    [ValidateSet('none', 'minimal', 'low', 'medium', 'high', 'xhigh')]
    [string]$ReasoningEffort = 'high',

    [string]$WorkingDir,

    [string]$OutputLastMessagePath,

    [string[]]$ProtectedDirs = @(),

    [switch]$Json,

    [switch]$PersistSession,

    [switch]$IncludeDesktopMcp
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Format-WindowsArgument {
    param(
        [AllowEmptyString()]
        [string]$Value
    )

    if ($null -eq $Value -or $Value.Length -eq 0) {
        return '""'
    }
    if ($Value -notmatch '[\s"\\]') {
        return $Value
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $backslashCount = 0
    for ($i = 0; $i -lt $Value.Length; $i++) {
        $ch = $Value[$i]
        if ($ch -eq '\') {
            $backslashCount++
        }
        elseif ($ch -eq '"') {
            if ($backslashCount -gt 0) {
                [void]$sb.Append('\', $backslashCount * 2)
                $backslashCount = 0
            }
            [void]$sb.Append('\"')
        }
        else {
            if ($backslashCount -gt 0) {
                [void]$sb.Append('\', $backslashCount)
                $backslashCount = 0
            }
            [void]$sb.Append($ch)
        }
    }
    if ($backslashCount -gt 0) {
        [void]$sb.Append('\', $backslashCount * 2)
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Resolve-FullNormalizedPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$BaseDir
    )

    $combined = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $BaseDir $Path }
    return [System.IO.Path]::GetFullPath($combined)
}

function Test-IsPathUnderDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetPath,

        [Parameter(Mandatory = $true)]
        [string]$DirectoryPath
    )

    $normTarget = $TargetPath.TrimEnd('\', '/')
    $normDir = $DirectoryPath.TrimEnd('\', '/')
    if ($normTarget.Equals($normDir, [StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }
    return $normTarget.StartsWith($normDir + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-ConfiguredProtectedDirs {
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspaceRoot
    )

    $results = New-Object System.Collections.Generic.List[string]
    foreach ($rel in @('multi-agent\config\agents.json', '04-多智能体\config\agents.json')) {
        $cfgPath = Join-Path $WorkspaceRoot $rel
        if (Test-Path -LiteralPath $cfgPath -PathType Leaf) {
            try {
                $cfg = [System.IO.File]::ReadAllText($cfgPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                $prop = $cfg.PSObject.Properties['protected_dirs']
                if ($null -ne $prop -and $null -ne $prop.Value) {
                    foreach ($item in @($prop.Value)) {
                        if (-not [string]::IsNullOrWhiteSpace([string]$item)) {
                            $results.Add([string]$item)
                        }
                    }
                }
            }
            catch {
            }
        }
    }
    return $results.ToArray()
}

function Protect-DiagnosticText {
    param(
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }

    $sanitized = [System.Text.RegularExpressions.Regex]::Replace($Text, 'sk-[A-Za-z0-9_\-]{6,}', '[REDACTED_KEY]')
    $sanitized = [System.Text.RegularExpressions.Regex]::Replace(
        $sanitized,
        'Bearer\s+\S+',
        'Bearer [REDACTED]',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
    return $sanitized
}

function Protect-OutputText {
    param(
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }

    $sanitized = [System.Text.RegularExpressions.Regex]::Replace($Text, 'sk-[A-Za-z0-9_\-]{6,}', '[REDACTED_KEY]')
    $sanitized = [System.Text.RegularExpressions.Regex]::Replace(
        $sanitized,
        'Bearer\s+[A-Za-z0-9_\-\.=+/]{16,}',
        'Bearer [REDACTED]',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
    return $sanitized
}

function Remove-DesktopMcpNoise {
    param(
        [AllowEmptyString()]
        [string]$StderrText
    )

    if ([string]::IsNullOrEmpty($StderrText)) {
        return ''
    }

    $lines = $StderrText -split "`r?`n"
    $kept = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        if ($line -match '(?i)mcp\.canva\.com') {
            continue
        }
        if ($line -match '(?i)rmcp::.*(canva|node_repl)') {
            continue
        }
        $kept.Add($line)
    }
    return ($kept -join [Environment]::NewLine).Trim()
}

function Resolve-CodexLauncher {
    $codexSource = $null
    $cmdInfo = Get-Command codex -ErrorAction SilentlyContinue
    if ($null -ne $cmdInfo -and -not [string]::IsNullOrWhiteSpace($cmdInfo.Source)) {
        $codexSource = $cmdInfo.Source
    }
    else {
        $candidates = New-Object System.Collections.Generic.List[string]
        if (-not [string]::IsNullOrWhiteSpace($env:NPM_CONFIG_PREFIX)) {
            $candidates.Add((Join-Path $env:NPM_CONFIG_PREFIX 'codex.ps1'))
            $candidates.Add((Join-Path $env:NPM_CONFIG_PREFIX 'codex.cmd'))
        }
        if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
            $candidates.Add((Join-Path $env:APPDATA 'npm\codex.ps1'))
            $candidates.Add((Join-Path $env:APPDATA 'npm\codex.cmd'))
        }
        foreach ($candidate in $candidates) {
            if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                $codexSource = $candidate
                break
            }
        }
    }

    if ([string]::IsNullOrWhiteSpace($codexSource)) {
        throw 'Codex CLI could not be located via PATH or standard npm global directories.'
    }

    $ext = [System.IO.Path]::GetExtension($codexSource)
    if ($ext.Equals('.exe', [StringComparison]::OrdinalIgnoreCase)) {
        return @{
            FileName   = $codexSource
            PrefixArgs = @()
        }
    }

    if ($ext.Equals('.ps1', [StringComparison]::OrdinalIgnoreCase) -or
        $ext.Equals('.cmd', [StringComparison]::OrdinalIgnoreCase) -or
        $ext.Equals('.bat', [StringComparison]::OrdinalIgnoreCase)) {
        $baseDir = [System.IO.Path]::GetDirectoryName($codexSource)
        $codexJs = Join-Path $baseDir 'node_modules\@openai\codex\bin\codex.js'
        if (Test-Path -LiteralPath $codexJs -PathType Leaf) {
            $nodeExe = Join-Path $baseDir 'node.exe'
            if (-not (Test-Path -LiteralPath $nodeExe -PathType Leaf)) {
                $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
                if ($null -ne $nodeCmd -and -not [string]::IsNullOrWhiteSpace($nodeCmd.Source)) {
                    $nodeExe = $nodeCmd.Source
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($nodeExe) -and (Test-Path -LiteralPath $nodeExe -PathType Leaf)) {
                return @{
                    FileName   = $nodeExe
                    PrefixArgs = @($codexJs)
                }
            }
        }

        if ($ext.Equals('.ps1', [StringComparison]::OrdinalIgnoreCase)) {
            $psExe = Join-Path $PSHOME 'powershell.exe'
            return @{
                FileName   = $psExe
                PrefixArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $codexSource)
            }
        }

        return @{
            FileName   = $env:ComSpec
            PrefixArgs = @('/d', '/c', $codexSource)
        }
    }

    return @{
        FileName   = $codexSource
        PrefixArgs = @()
    }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
try {
    [Console]::InputEncoding = $utf8NoBom
    [Console]::OutputEncoding = $utf8NoBom
}
catch {
}
$OutputEncoding = $utf8NoBom

$hasPrompt = -not [string]::IsNullOrWhiteSpace($Prompt)
$hasPromptFile = -not [string]::IsNullOrWhiteSpace($PromptFile)
if ($hasPrompt -and $hasPromptFile) {
    throw 'Specify either -Prompt or -PromptFile, not both.'
}
if (-not $hasPrompt -and -not $hasPromptFile) {
    throw 'Either -Prompt or -PromptFile is required.'
}

if ($HighDifficulty.IsPresent -and -not $PSBoundParameters.ContainsKey('Model')) {
    $Model = 'gpt-6.2-astra'
}
if ([string]::IsNullOrWhiteSpace($Model)) {
    throw 'Model cannot be empty.'
}

$workspaceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if ([string]::IsNullOrWhiteSpace($WorkingDir)) {
    $WorkingDir = $workspaceRoot
}
if (-not (Test-Path -LiteralPath $WorkingDir -PathType Container)) {
    throw "Working directory does not exist: $WorkingDir"
}
$resolvedWorkingDir = (Resolve-Path -LiteralPath $WorkingDir).Path

$promptText = $Prompt
if ($hasPromptFile) {
    $candidatePromptPath = Resolve-FullNormalizedPath -Path $PromptFile -BaseDir $resolvedWorkingDir
    if (-not (Test-Path -LiteralPath $candidatePromptPath -PathType Leaf)) {
        throw "Prompt file not found: $candidatePromptPath"
    }
    $promptText = [System.IO.File]::ReadAllText($candidatePromptPath, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($promptText)) {
        throw "Prompt file is empty: $candidatePromptPath"
    }
}

$allProtected = New-Object System.Collections.Generic.List[string]
foreach ($item in $ProtectedDirs) {
    if (-not [string]::IsNullOrWhiteSpace($item)) {
        $allProtected.Add($item)
    }
}
foreach ($item in (Get-ConfiguredProtectedDirs -WorkspaceRoot $workspaceRoot)) {
    if (-not [string]::IsNullOrWhiteSpace($item)) {
        $allProtected.Add($item)
    }
}

$resolvedOutputPath = $null
if (-not [string]::IsNullOrWhiteSpace($OutputLastMessagePath)) {
    $resolvedOutputPath = Resolve-FullNormalizedPath -Path $OutputLastMessagePath -BaseDir $resolvedWorkingDir
    if (Test-Path -LiteralPath $resolvedOutputPath -PathType Container) {
        throw "OutputLastMessagePath points to a directory: $resolvedOutputPath"
    }

    $rootsToCheck = @($workspaceRoot)
    if (-not $resolvedWorkingDir.Equals($workspaceRoot, [StringComparison]::OrdinalIgnoreCase)) {
        $rootsToCheck += $resolvedWorkingDir
    }

    foreach ($root in $rootsToCheck) {
        foreach ($pDir in $allProtected) {
            $fullProtected = Resolve-FullNormalizedPath -Path $pDir -BaseDir $root
            if (Test-IsPathUnderDirectory -TargetPath $resolvedOutputPath -DirectoryPath $fullProtected) {
                throw "Refusing to write output to protected path: $resolvedOutputPath"
            }
        }
    }

    $outputParent = [System.IO.Path]::GetDirectoryName($resolvedOutputPath)
    if (-not [string]::IsNullOrWhiteSpace($outputParent) -and -not (Test-Path -LiteralPath $outputParent -PathType Container)) {
        [void][System.IO.Directory]::CreateDirectory($outputParent)
    }
}

$launcher = Resolve-CodexLauncher

$cliArgs = New-Object System.Collections.Generic.List[string]
foreach ($prefixArg in $launcher.PrefixArgs) {
    $cliArgs.Add([string]$prefixArg)
}

$cliArgs.Add('exec')
$cliArgs.Add('--skip-git-repo-check')
$cliArgs.Add('-s')
$cliArgs.Add($Sandbox)
$cliArgs.Add('-m')
$cliArgs.Add($Model)
$cliArgs.Add('-C')
$cliArgs.Add($resolvedWorkingDir)
$cliArgs.Add('-c')
$cliArgs.Add(('model_reasoning_effort="{0}"' -f $ReasoningEffort))

if (-not $PersistSession.IsPresent) {
    $cliArgs.Add('--ephemeral')
}
if (-not $IncludeDesktopMcp.IsPresent) {
    $cliArgs.Add('-c')
    $cliArgs.Add('mcp_servers={}')
    $cliArgs.Add('-c')
    $cliArgs.Add('notify=[]')
}
if ($Json.IsPresent) {
    $cliArgs.Add('--json')
}
if (-not [string]::IsNullOrWhiteSpace($resolvedOutputPath)) {
    $cliArgs.Add('-o')
    $cliArgs.Add($resolvedOutputPath)
}
$cliArgs.Add('-')

$encodedArgs = ($cliArgs | ForEach-Object { Format-WindowsArgument -Value $_ }) -join ' '

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $launcher.FileName
$psi.Arguments = $encodedArgs
$psi.WorkingDirectory = $resolvedWorkingDir
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true
$psi.RedirectStandardInput = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.StandardOutputEncoding = $utf8NoBom
$psi.StandardErrorEncoding = $utf8NoBom

$process = New-Object System.Diagnostics.Process
$process.StartInfo = $psi

try {
    if (-not $process.Start()) {
        throw "Failed to start Codex CLI process: $($launcher.FileName)"
    }

    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    try {
        $promptBytes = $utf8NoBom.GetBytes($promptText)
        $process.StandardInput.BaseStream.Write($promptBytes, 0, $promptBytes.Length)
        $process.StandardInput.BaseStream.Flush()
    }
    catch [System.IO.IOException] {
    }
    finally {
        try {
            $process.StandardInput.Close()
        }
        catch {
        }
    }

    $process.WaitForExit()
    $rawStdout = $stdoutTask.GetAwaiter().GetResult()
    $rawStderr = $stderrTask.GetAwaiter().GetResult()
    $exitCode = $process.ExitCode
}
finally {
    if ($null -ne $process) {
        $process.Dispose()
    }
}

$filteredStderr = if ($IncludeDesktopMcp.IsPresent) { $rawStderr } else { Remove-DesktopMcpNoise -StderrText $rawStderr }
$cleanStderr = Protect-DiagnosticText -Text $filteredStderr
$cleanStdout = Protect-OutputText -Text $rawStdout

if ($exitCode -ne 0) {
    if (-not [string]::IsNullOrWhiteSpace($cleanStderr)) {
        [Console]::Error.WriteLine($cleanStderr)
    }
    else {
        [Console]::Error.WriteLine("Codex CLI failed with exit code $exitCode.")
    }
    if (-not [string]::IsNullOrWhiteSpace($cleanStdout)) {
        Write-Output ($cleanStdout.TrimEnd("`r", "`n"))
    }
    exit $exitCode
}

if (-not [string]::IsNullOrWhiteSpace($cleanStderr)) {
    Write-Verbose $cleanStderr
}
if (-not [string]::IsNullOrWhiteSpace($cleanStdout)) {
    Write-Output ($cleanStdout.TrimEnd("`r", "`n"))
}
exit 0
