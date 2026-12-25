# 流程 1（shopping_check_test.dart）之後執行：
# 把手機上的資料夾拉回來，和 repo 的範例比對。
# 預期：代購清單.md 只有一行不同，從 "- [ ] 名稱" 變成 "- [x] 名稱"，其他檔案完全一樣。
# 比對時不需要在參數或腳本裡寫中文，避免 Windows PowerShell 5.1 的編碼問題。
param([string]$Device = '')

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..')
$adbArgs = @()
if ($Device) { $adbArgs = @('-s', $Device) }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vt-e2e-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
# Windows 版 adb 拉資料夾時建不出中文名稱的子資料夾（Not a directory），先照範例建好
$sample = (Resolve-Path 'docs\sample-trip').Path
foreach ($dir in Get-ChildItem $sample -Directory -Recurse) {
    $rel = $dir.FullName.Substring($sample.Length + 1)
    New-Item -ItemType Directory -Force -Path (Join-Path (Join-Path $tmp 'AAA_VaultTripE2E') $rel) | Out-Null
}
adb @adbArgs pull /sdcard/AAA_VaultTripE2E $tmp | Out-Null
if ($LASTEXITCODE -ne 0) { throw '從手機拉回資料夾失敗' }
$after = Join-Path $tmp 'AAA_VaultTripE2E'

$utf8 = New-Object System.Text.UTF8Encoding($false)
$changed = @()
foreach ($orig in Get-ChildItem 'docs\sample-trip' -File) {
    $copy = Join-Path $after $orig.Name
    if (-not (Test-Path -LiteralPath $copy)) { throw "手機上缺少檔案：$($orig.Name)" }
    $a = [IO.File]::ReadAllText($orig.FullName, $utf8) -split "`r?`n"
    $b = [IO.File]::ReadAllText($copy, $utf8) -split "`r?`n"
    if ($a.Count -ne $b.Count) { throw "行數不同：$($orig.Name)" }
    for ($i = 0; $i -lt $a.Count; $i++) {
        if ($a[$i] -ne $b[$i]) { $changed += , @($a[$i], $b[$i]) }
    }
}

if ($changed.Count -ne 1) { throw "預期只有 1 行不同，實際 $($changed.Count) 行" }
$before, $afterLine = $changed[0]
if (-not ($before -match '^- \[ \] (.+)$')) { throw "不是未勾選的項目：$before" }
if ($afterLine -ne ('- [x] ' + $Matches[1])) { throw "改動不是只把 [ ] 變成 [x]：$afterLine" }
Remove-Item -Recurse -Force $tmp
Write-Host "OK：只有一個項目被勾選（$($Matches[1])）"
