# 把 docs\sample-trip\ 放到連線中的手機／模擬器內部儲存空間最上層的 AAA_VaultTripE2E。
# e2e 測試用系統的資料夾選擇器選這個資料夾；它不是你平常的旅途資料夾，每次執行都會整個覆蓋。
# 用法：powershell -File scripts\e2e\seed.ps1 [-Device <adb 序號>]
param([string]$Device = '')

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..')
$dest = '/sdcard/AAA_VaultTripE2E'
$adbArgs = @()
if ($Device) { $adbArgs = @('-s', $Device) }

adb @adbArgs shell "rm -rf $dest; mkdir -p $dest"
# 整個資料夾一次推上去：檔名（含中文）由 adb 自己處理，不經過 PowerShell 的參數編碼
for ($attempt = 1; $attempt -le 5; $attempt++) {
    adb @adbArgs push 'docs\sample-trip\.' "$dest/"
    if ($LASTEXITCODE -eq 0) { break }
    if ($attempt -eq 5) { throw '放入範例資料夾失敗' }
    Start-Sleep -Seconds 2
}
adb @adbArgs shell "ls -la $dest"
