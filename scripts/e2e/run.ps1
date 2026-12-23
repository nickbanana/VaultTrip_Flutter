# 在接著手機的 Windows 電腦上跑 e2e：放範例資料夾 → patrol test → 檢查檔案。
# 手機要開「開發人員選項」的 USB 偵錯；有些廠牌還要另開「USB 安裝」。
# 測試版是 debug 的 .e2e App，與 Play 安裝的正式版並存，不會動到正式版的資料。
# 用法：powershell -File scripts\e2e\run.ps1 [-Device <adb 序號>]
param(
    [string]$Device = '',
    # 保留 .e2e App 的資料：先在測試版 App 手動選好 AAA_VaultTripE2E 資料夾，測試就不用再操作系統選擇器
    [switch]$KeepData
)

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..')

if (-not $Device) {
    $devices = @(adb devices | Select-Object -Skip 1 | Where-Object { $_ -match '\sdevice$' } | ForEach-Object { ($_ -split '\s+')[0] })
    if ($devices.Count -eq 0) { throw '找不到連線中的裝置（adb devices 是空的）' }
    if ($devices.Count -gt 1) { throw "有多個裝置：$($devices -join ', ')，請用 -Device 指定" }
    $Device = $devices[0]
}
Write-Host "裝置：$Device"
if ($KeepData) { $env:E2E_KEEP_DATA = '1' }

& "$PSScriptRoot\seed.ps1" -Device $Device
patrol test -d $Device --verbose
if ($LASTEXITCODE -ne 0) { throw 'patrol test 失敗' }
& "$PSScriptRoot\verify_shopping.ps1" -Device $Device
