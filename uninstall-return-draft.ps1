[CmdletBinding(SupportsShouldProcess = $true)]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$menuKeys = @(
    'HKCU:\Software\Classes\Directory\Background\shell\返回稿',
    'HKCU:\Software\Classes\Directory\shell\返回稿'
)
$removed = $false

if (-not ($menuKeys | Where-Object { Test-Path -LiteralPath $_ })) {
    Write-Host '未检测到“返回稿”右键菜单，无需卸载。'
    return
}

foreach ($menuKey in $menuKeys) {
    if (-not (Test-Path -LiteralPath $menuKey)) {
        continue
    }

    if ($PSCmdlet.ShouldProcess($menuKey, '卸载“返回稿”右键菜单')) {
        Remove-Item -LiteralPath $menuKey -Recurse -Force
        $removed = $true
    }
}

if ($removed) {
    Write-Host '已移除“返回稿”右键菜单。'
}
else {
    Write-Host '已预演卸载“返回稿”右键菜单，未实际删除注册表项。'
}
