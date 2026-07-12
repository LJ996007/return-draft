[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$TargetDirectory,

    [string[]]$ClipboardPaths,

    [switch]$PassThru,

    [switch]$Silent
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:HasClipboardOverride = $PSBoundParameters.ContainsKey('ClipboardPaths')

Add-Type -AssemblyName System.Windows.Forms

$script:MenuTitle = '返回稿'
$script:Prefix = '（返回稿）'
$script:SupportedExtensions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($extension in @('.doc', '.docx', '.docm', '.wps')) {
    [void]$script:SupportedExtensions.Add($extension)
}

function Show-ResultDialog {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [System.Windows.Forms.MessageBoxIcon]$Icon = [System.Windows.Forms.MessageBoxIcon]::Information
    )

    if (-not $Silent) {
        [void][System.Windows.Forms.MessageBox]::Show(
            $Message,
            $script:MenuTitle,
            [System.Windows.Forms.MessageBoxButtons]::OK,
            $Icon
        )
    }
}

function Resolve-TargetDirectoryPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $targetItem = Get-Item -LiteralPath $resolvedPath -ErrorAction Stop

    if (-not $targetItem.PSIsContainer) {
        throw "目标路径不是文件夹：$resolvedPath"
    }

    return $targetItem.FullName
}

function Get-ClipboardFilePaths {
    if ($script:HasClipboardOverride) {
        return @($ClipboardPaths | Where-Object { $_ })
    }

    if (-not [System.Windows.Forms.Clipboard]::ContainsFileDropList()) {
        return @()
    }

    return @([System.Windows.Forms.Clipboard]::GetFileDropList() | ForEach-Object { [string]$_ })
}

function Get-UniqueDestinationPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Directory,

        [Parameter(Mandatory = $true)]
        [string]$BaseName,

        [Parameter(Mandatory = $true)]
        [string]$Extension
    )

    $candidatePath = Join-Path -Path $Directory -ChildPath ($BaseName + $Extension)
    if (-not (Test-Path -LiteralPath $candidatePath)) {
        return $candidatePath
    }

    $counter = 2
    do {
        $candidateName = '{0} ({1}){2}' -f $BaseName, $counter, $Extension
        $candidatePath = Join-Path -Path $Directory -ChildPath $candidateName
        $counter++
    } while (Test-Path -LiteralPath $candidatePath)

    return $candidatePath
}

function New-ResultObject {
    return [pscustomobject]@{
        TargetDirectory    = $null
        ClipboardItemCount = 0
        SupportedCount     = 0
        IgnoredCount       = 0
        SuccessCount       = 0
        FailureCount       = 0
        Cancelled          = $false
        ExitCode           = 0
        CreatedFiles       = [System.Collections.Generic.List[string]]::new()
        FailedFiles        = [System.Collections.Generic.List[object]]::new()
    }
}

$result = New-ResultObject

try {
    $result.TargetDirectory = Resolve-TargetDirectoryPath -Path $TargetDirectory
}
catch {
    $result.ExitCode = 1
    Show-ResultDialog -Message $_.Exception.Message -Icon ([System.Windows.Forms.MessageBoxIcon]::Error)
    if ($PassThru) {
        $result
    }
    exit $result.ExitCode
}

$clipboardItems = @(Get-ClipboardFilePaths)
$result.ClipboardItemCount = $clipboardItems.Count

$candidates = foreach ($item in $clipboardItems) {
    $extension = [System.IO.Path]::GetExtension($item)
    if (-not $script:SupportedExtensions.Contains($extension)) {
        continue
    }

    [pscustomobject]@{
        SourcePath = $item
        BaseName   = [System.IO.Path]::GetFileNameWithoutExtension($item)
        Extension  = $extension
        FileName   = [System.IO.Path]::GetFileName($item)
    }
}

$result.SupportedCount = @($candidates).Count
$result.IgnoredCount = $result.ClipboardItemCount - $result.SupportedCount

if ($result.SupportedCount -eq 0) {
    $result.Cancelled = $true
    $result.ExitCode = 1
    Show-ResultDialog -Message '剪贴板中没有可处理的文档。支持的格式：.doc、.docx、.docm、.wps。' -Icon ([System.Windows.Forms.MessageBoxIcon]::Information)
    if ($PassThru) {
        $result
    }
    exit $result.ExitCode
}

$prefixedFiles = @($candidates | Where-Object {
    $_.BaseName.StartsWith($script:Prefix, [System.StringComparison]::Ordinal)
})

if ($prefixedFiles.Count -gt 0) {
    $result.Cancelled = $true
    $result.ExitCode = 1

    $prefixedNames = $prefixedFiles | Select-Object -ExpandProperty FileName
    $messageLines = @(
        '检测到以下文档已经带有“（返回稿）”前缀，已取消整批操作：',
        ''
    ) + ($prefixedNames | ForEach-Object { " - $_" })

    Show-ResultDialog -Message ($messageLines -join [Environment]::NewLine) -Icon ([System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($PassThru) {
        $result
    }
    exit $result.ExitCode
}

foreach ($candidate in $candidates) {
    try {
        $destinationBaseName = $script:Prefix + $candidate.BaseName
        $destinationPath = Get-UniqueDestinationPath -Directory $result.TargetDirectory -BaseName $destinationBaseName -Extension $candidate.Extension

        Copy-Item -LiteralPath $candidate.SourcePath -Destination $destinationPath -ErrorAction Stop

        $result.SuccessCount++
        [void]$result.CreatedFiles.Add($destinationPath)
    }
    catch {
        $result.FailureCount++
        [void]$result.FailedFiles.Add([pscustomobject]@{
                SourcePath = $candidate.SourcePath
                Error      = $_.Exception.Message
            })
    }
}

if ($result.FailureCount -gt 0 -and $result.SuccessCount -eq 0) {
    $result.ExitCode = 1
}
elseif ($result.FailureCount -gt 0) {
    $result.ExitCode = 2
}

$summaryLines = @(
    "目标文件夹：$($result.TargetDirectory)",
    "成功：$($result.SuccessCount)",
    "忽略：$($result.IgnoredCount)",
    "失败：$($result.FailureCount)"
)

if ($result.FailedFiles.Count -gt 0) {
    $summaryLines += ''
    $summaryLines += '失败详情：'
    $summaryLines += @(
        $result.FailedFiles |
        Select-Object -First 10 |
        ForEach-Object { " - $($_.SourcePath)：$($_.Error)" }
    )
}

$summaryIcon = if ($result.FailureCount -gt 0) {
    [System.Windows.Forms.MessageBoxIcon]::Warning
}
else {
    [System.Windows.Forms.MessageBoxIcon]::Information
}

Show-ResultDialog -Message ($summaryLines -join [Environment]::NewLine) -Icon $summaryIcon

if ($PassThru) {
    $result
}

exit $result.ExitCode
