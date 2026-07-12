[CmdletBinding(SupportsShouldProcess = $true)]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$menuName = '返回稿'
$backgroundMenuKey = 'HKCU:\Software\Classes\Directory\Background\shell\返回稿'
$backgroundCommandKey = Join-Path -Path $backgroundMenuKey -ChildPath 'command'
$directoryMenuKey = 'HKCU:\Software\Classes\Directory\shell\返回稿'
$directoryCommandKey = Join-Path -Path $directoryMenuKey -ChildPath 'command'
$projectDirectory = Join-Path -Path $PSScriptRoot -ChildPath 'ReturnDraft.App'
$projectFilePath = Join-Path -Path $projectDirectory -ChildPath 'ReturnDraft.App.csproj'
$publishDirectory = Join-Path -Path $PSScriptRoot -ChildPath 'publish\win-x64'
$exePath = Join-Path -Path $publishDirectory -ChildPath 'ReturnDraft.exe'
$applied = $false
$published = $false

if (-not (Test-Path -LiteralPath $projectFilePath -PathType Leaf)) {
    throw "未找到项目文件：$projectFilePath"
}

Get-Command dotnet -ErrorAction Stop | Out-Null

function Test-PublishRequired {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$PublishedExe
    )

    if (-not (Test-Path -LiteralPath $PublishedExe -PathType Leaf)) {
        return $true
    }

    $publishedTime = (Get-Item -LiteralPath $PublishedExe).LastWriteTimeUtc
    $sourceFiles = Get-ChildItem -LiteralPath $ProjectRoot -Recurse -File |
        Where-Object { $_.FullName -notmatch '\\(bin|obj)\\' }

    if (-not $sourceFiles) {
        return $true
    }

    $latestSourceTime = ($sourceFiles | Measure-Object -Property LastWriteTimeUtc -Maximum).Maximum
    return $latestSourceTime -gt $publishedTime
}

$publishRequired = Test-PublishRequired -ProjectRoot $projectDirectory -PublishedExe $exePath

if ($publishRequired -and $PSCmdlet.ShouldProcess($publishDirectory, '发布 ReturnDraft EXE')) {
    $null = New-Item -ItemType Directory -Path $publishDirectory -Force
    & dotnet publish $projectFilePath `
        -c Release `
        -r win-x64 `
        --self-contained false `
        -o $publishDirectory

    if ($LASTEXITCODE -ne 0) {
        throw "dotnet publish 执行失败，退出码：$LASTEXITCODE"
    }

    $published = $true
}

$publishPreviewOnly = $publishRequired -and $WhatIfPreference

if (-not (Test-Path -LiteralPath $exePath -PathType Leaf) -and -not $publishPreviewOnly) {
    throw "未找到已发布的 EXE：$exePath"
}

$backgroundCommandValue = '"{0}" "%V"' -f $exePath
$directoryCommandValue = '"{0}" "%1"' -f $exePath

if ($PSCmdlet.ShouldProcess($backgroundMenuKey, '安装 Explorer“返回稿”右键菜单')) {
    $null = New-Item -Path $backgroundMenuKey -Force
    $null = New-Item -Path $backgroundCommandKey -Force

    Set-Item -Path $backgroundMenuKey -Value $menuName
    New-ItemProperty -Path $backgroundMenuKey -Name 'MUIVerb' -PropertyType String -Value $menuName -Force | Out-Null
    Set-Item -Path $backgroundCommandKey -Value $backgroundCommandValue
    $applied = $true
}

if ($PSCmdlet.ShouldProcess($directoryMenuKey, '安装 Total Commander“返回稿”右键菜单')) {
    $null = New-Item -Path $directoryMenuKey -Force
    $null = New-Item -Path $directoryCommandKey -Force

    Set-Item -Path $directoryMenuKey -Value $menuName
    New-ItemProperty -Path $directoryMenuKey -Name 'MUIVerb' -PropertyType String -Value $menuName -Force | Out-Null
    Set-Item -Path $directoryCommandKey -Value $directoryCommandValue
    $applied = $true
}

if ($applied) {
    Write-Host "已配置右键菜单：$menuName"
    Write-Host "发布目录：$publishDirectory"
    Write-Host "Explorer 背景菜单：$backgroundMenuKey"
    Write-Host "Explorer 执行命令：$backgroundCommandValue"
    Write-Host "Total Commander 目录菜单：$directoryMenuKey"
    Write-Host "Total Commander 执行命令：$directoryCommandValue"
    Write-Host 'Windows 11 下如未直接显示，请在“显示更多选项”中查看。'
}
else {
    Write-Host "已预演安装“$menuName”右键菜单，未实际写入注册表。"
}
