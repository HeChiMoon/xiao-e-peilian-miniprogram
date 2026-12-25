# Docs: https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes#grok-search
[CmdletBinding()]
param(
    [string]$Query,

    [string]$QueryFile,

    [string]$Model = 'grok-4.7',

    [ValidateSet('plain', 'json')]
    [string]$OutputFormat = 'plain',

    [ValidateRange(1, 30)]
    [int]$MaxTurns = 6,

    [string]$OutputPath,

    [string]$WorkingDir,

    [string[]]$ProtectedDirs = @(),

    [string]$DomainFocus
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

function Get-ProjectAgentMeta {
    param(
        [Parameter(Mandatory = $true)]
        [string]$WorkspaceRoot
    )

    $meta = @{
        ProtectedDirs = New-Object System.Collections.Generic.List[string]
        DomainFocus   = ''
    }
    foreach ($rel in @('multi-agent\config\agents.json', '04-多智能体\config\agents.json')) {
        $cfgPath = Join-Path $WorkspaceRoot $rel
        if (Test-Path -LiteralPath $cfgPath -PathType Leaf) {
            try {
                $cfg = [System.IO.File]::ReadAllText($cfgPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                $pProp = $cfg.PSObject.Properties['protected_dirs']
                if ($null -ne $pProp -and $null -ne $pProp.Value) {
                    foreach ($item in @($pProp.Value)) {
                        if (-not [string]::IsNullOrWhiteSpace([string]$item)) {
                            $meta.ProtectedDirs.Add([string]$item)
                        }
                    }
                }
                $dProp = $cfg.PSObject.Properties['domain_focus']
                if ($null -ne $dProp -and -not [string]::IsNullOrWhiteSpace([string]$dProp.Value) -and [string]::IsNullOrWhiteSpace($meta.DomainFocus)) {
                    $meta.DomainFocus = [string]$dProp.Value
                }
            }
            catch {
            }
        }
    }
    return $meta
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

function Resolve-GrokExecutable {
    $cmdInfo = Get-Command grok -ErrorAction SilentlyContinue
    if ($null -ne $cmdInfo -and -not [string]::IsNullOrWhiteSpace($cmdInfo.Source)) {
        return $cmdInfo.Source
    }

    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        $fallbackExe = Join-Path $env:USERPROFILE '.grok\bin\grok.exe'
        if (Test-Path -LiteralPath $fallbackExe -PathType Leaf) {
            return $fallbackExe
        }
    }

    throw 'Grok CLI could not be located via PATH or %USERPROFILE%\.grok\bin\grok.exe.'
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
try {
    [Console]::InputEncoding = $utf8NoBom
    [Console]::OutputEncoding = $utf8NoBom
}
catch {
}
$OutputEncoding = $utf8NoBom

$hasQuery = -not [string]::IsNullOrWhiteSpace($Query)
$hasQueryFile = -not [string]::IsNullOrWhiteSpace($QueryFile)
if ($hasQuery -and $hasQueryFile) {
    throw 'Specify either -Query or -QueryFile, not both.'
}
if (-not $hasQuery -and -not $hasQueryFile) {
    throw 'Either -Query or -QueryFile is required.'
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

$projectMeta = Get-ProjectAgentMeta -WorkspaceRoot $workspaceRoot
$allProtected = New-Object System.Collections.Generic.List[string]
foreach ($item in $ProtectedDirs) {
    if (-not [string]::IsNullOrWhiteSpace($item)) {
        $allProtected.Add($item)
    }
}
foreach ($item in $projectMeta.ProtectedDirs) {
    if (-not [string]::IsNullOrWhiteSpace($item)) {
        $allProtected.Add($item)
    }
}

if ([string]::IsNullOrWhiteSpace($DomainFocus)) {
    $DomainFocus = if (-not [string]::IsNullOrWhiteSpace($projectMeta.DomainFocus)) {
        $projectMeta.DomainFocus
    }
    else {
        '通用软件工程、官方技术文档、行业标准与合规资料检索'
    }
}

$queryText = $Query
if ($hasQueryFile) {
    $candidateQueryPath = Resolve-FullNormalizedPath -Path $QueryFile -BaseDir $resolvedWorkingDir
    if (-not (Test-Path -LiteralPath $candidateQueryPath -PathType Leaf)) {
        throw "Query file not found: $candidateQueryPath"
    }
    $queryText = [System.IO.File]::ReadAllText($candidateQueryPath, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($queryText)) {
        throw "Query file is empty: $candidateQueryPath"
    }
}

$resolvedOutputPath = $null
if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
    $resolvedOutputPath = Resolve-FullNormalizedPath -Path $OutputPath -BaseDir $resolvedWorkingDir
    if (Test-Path -LiteralPath $resolvedOutputPath -PathType Container) {
        throw "OutputPath points to a directory: $resolvedOutputPath"
    }

    $rootsToCheck = @($workspaceRoot)
    if (-not $resolvedWorkingDir.Equals($workspaceRoot, [StringComparison]::OrdinalIgnoreCase)) {
        $rootsToCheck += $resolvedWorkingDir
    }

    foreach ($root in $rootsToCheck) {
        foreach ($relDir in $allProtected) {
            $protectedDir = Resolve-FullNormalizedPath -Path $relDir -BaseDir $root
            if (Test-IsPathUnderDirectory -TargetPath $resolvedOutputPath -DirectoryPath $protectedDir) {
                throw "Refusing to write Grok search output to protected path: $resolvedOutputPath"
            }
        }
    }
}

$grokExe = Resolve-GrokExecutable

$searchRules = @(
    "你是本项目的只读搜索与专精辅助代理（Grok 4.7），专精领域：$DomainFocus。",
    '必须严格遵守以下规范：',
    '1. 所有检索结论必须附可追溯来源（标题、机构或官方链接）；无法核实的内容必须标为“待补”，严禁编造参考文献、接口字段、法规条文或数据；',
    '2. 严禁修改、新建或删除工作区内的任何文件，不得运行会改变工作区状态的命令；',
    '3. 不得输出或传输任何 API Key、Token 或可识别真实用户/患者隐私数据；',
    '4. 除非检索需求明确要求核查本地文件，否则直接执行外部检索并在轮次上限内输出完整最终结论与出处；',
    '5. 如任务触及以下 5 类需用户审核事项（登录/付费/发邮件或消息/外部写入/对外发布/git push或线上部署；发送敏感隐私或密钥；改写项目基线或将未确认检索结论写成已确认要求；删除正式交付物/只读原件/唯一审查证据；用户明确要求先审后搜），立即停止并向主控汇报审批需求。'
) -join ''

$tempPromptFile = $null
try {
    $cliArgs = New-Object System.Collections.Generic.List[string]
    $cliArgs.Add('--model')
    $cliArgs.Add($Model)
    $cliArgs.Add('--permission-mode')
    $cliArgs.Add('plan')
    $cliArgs.Add('--no-memory')
    $cliArgs.Add('--no-subagents')
    $cliArgs.Add('--max-turns')
    $cliArgs.Add($MaxTurns.ToString())
    $cliArgs.Add('--output-format')
    $cliArgs.Add($OutputFormat)
    $cliArgs.Add('--cwd')
    $cliArgs.Add($resolvedWorkingDir)
    $cliArgs.Add('--rules')
    $cliArgs.Add($searchRules)

    if ($queryText.Length -gt 24000) {
        $tempPromptFile = Join-Path ([System.IO.Path]::GetTempPath()) ("grok-query-{0}.txt" -f [Guid]::NewGuid().ToString('N'))
        [System.IO.File]::WriteAllText($tempPromptFile, $queryText, $utf8NoBom)
        $cliArgs.Add('--prompt-file')
        $cliArgs.Add($tempPromptFile)
    }
    else {
        $cliArgs.Add('-p')
        $cliArgs.Add($queryText)
    }

    $encodedArgs = ($cliArgs | ForEach-Object { Format-WindowsArgument -Value $_ }) -join ' '

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $grokExe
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
            throw "Failed to start Grok CLI process: $grokExe"
        }

        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()

        try {
            $process.StandardInput.Close()
        }
        catch {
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
}
finally {
    if (-not [string]::IsNullOrWhiteSpace($tempPromptFile) -and (Test-Path -LiteralPath $tempPromptFile -PathType Leaf)) {
        Remove-Item -LiteralPath $tempPromptFile -Force -ErrorAction SilentlyContinue
    }
}

$cleanStderr = Protect-DiagnosticText -Text $rawStderr
$cleanStdout = Protect-OutputText -Text $rawStdout

if ($exitCode -ne 0) {
    if (-not [string]::IsNullOrWhiteSpace($cleanStderr)) {
        [Console]::Error.WriteLine($cleanStderr)
    }
    else {
        [Console]::Error.WriteLine("Grok CLI failed with exit code $exitCode.")
    }
    if (-not [string]::IsNullOrWhiteSpace($cleanStdout)) {
        Write-Output ($cleanStdout.TrimEnd("`r", "`n"))
    }
    exit $exitCode
}

if (-not [string]::IsNullOrWhiteSpace($cleanStderr)) {
    Write-Verbose $cleanStderr
}

$finalOutput = $cleanStdout.TrimEnd("`r", "`n")
if (-not [string]::IsNullOrWhiteSpace($resolvedOutputPath)) {
    $outputParent = [System.IO.Path]::GetDirectoryName($resolvedOutputPath)
    if (-not [string]::IsNullOrWhiteSpace($outputParent) -and -not (Test-Path -LiteralPath $outputParent -PathType Container)) {
        [void][System.IO.Directory]::CreateDirectory($outputParent)
    }
    [System.IO.File]::WriteAllText($resolvedOutputPath, $finalOutput + [Environment]::NewLine, $utf8NoBom)
}

if (-not [string]::IsNullOrWhiteSpace($finalOutput)) {
    Write-Output $finalOutput
}
exit 0
