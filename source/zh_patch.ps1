# Path of Achra 繁體中文化：安裝／還原
#   安裝：powershell -ExecutionPolicy Bypass -File zh_patch.ps1
#   還原：powershell -ExecutionPolicy Bypass -File zh_patch.ps1 -Restore
param([switch]$Restore)
$ErrorActionPreference = 'Stop'
trap { Write-Host ''; Write-Host "錯誤：$($_.Exception.Message)" -ForegroundColor Red; exit 1 }

$PckName = 'PathofAchra.pck'
$BakName = 'PathofAchra.pck.english_backup'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$PatchFile = Join-Path $Here 'zh_patch.bin'

function Get-Md5([string]$Path) {
    (Get-FileHash -Algorithm MD5 -LiteralPath $Path).Hash.ToLower()
}

function Find-GameDir {
    foreach ($d in @($Here, (Split-Path -Parent $Here))) {
        if (Test-Path -LiteralPath (Join-Path $d $PckName)) { return $d }
    }
    Write-Host '找不到 PathofAchra.pck。請把這個資料夾的所有檔案解壓到遊戲資料夾（有 PathofAchra.exe 的地方），'
    Write-Host '或在下面貼上遊戲資料夾路徑（Steam：在遊戲上按右鍵 → 管理 → 瀏覽本機檔案）。'
    $d = (Read-Host '遊戲資料夾').Trim('"', ' ')
    if (-not (Test-Path -LiteralPath (Join-Path $d $PckName))) { throw "這個資料夾裡沒有 $PckName：$d" }
    return $d
}

# 讀差異檔標頭
$fs = [System.IO.File]::OpenRead($PatchFile)
$br = New-Object System.IO.BinaryReader($fs)
if ([System.Text.Encoding]::ASCII.GetString($br.ReadBytes(8)) -ne 'ACHRAZH1') { throw 'zh_patch.bin 格式不對' }
$OrigMd5 = ([System.BitConverter]::ToString($br.ReadBytes(16)) -replace '-', '').ToLower()
$ZhMd5 = ([System.BitConverter]::ToString($br.ReadBytes(16)) -replace '-', '').ToLower()
$ZhSize = $br.ReadUInt64()

$Game = Find-GameDir
$Pck = Join-Path $Game $PckName
$Bak = Join-Path $Game $BakName
Write-Host "遊戲資料夾：$Game"
Write-Host '檢查遊戲檔案中……'
$Cur = Get-Md5 $Pck

if ($Restore) {
    $br.Close()
    if ($Cur -eq $OrigMd5) { Write-Host '目前已經是英文原版，不用還原。'; return }
    if (-not (Test-Path -LiteralPath $Bak)) { throw "找不到備份 $BakName。可改用 Steam「驗證遊戲檔案完整性」還原。" }
    if ((Get-Md5 $Bak) -ne $OrigMd5) { throw "備份 $BakName 不是對應的原版檔案。可改用 Steam「驗證遊戲檔案完整性」還原。" }
    Copy-Item -LiteralPath $Bak -Destination $Pck -Force
    Write-Host '已還原成英文原版。'
    return
}

if ($Cur -eq $ZhMd5) { $br.Close(); Write-Host '已經安裝過這一版中文化了。'; return }
if ($Cur -ne $OrigMd5) {
    $br.Close()
    throw "遊戲版本不符：這個中文化只適用 1.4.4 原版（PathofAchra.pck MD5 $OrigMd5），你的是 $Cur。可能遊戲已更新，或裝了其他修改。"
}

if (-not (Test-Path -LiteralPath $Bak)) {
    Write-Host "備份原版 → $BakName"
    Copy-Item -LiteralPath $Pck -Destination $Bak
}

$Tmp = "$Pck.zhtmp"
Write-Host '套用中文化中……'
$src = [System.IO.File]::OpenRead($Bak)
$dst = [System.IO.File]::Create($Tmp)
$buf = New-Object byte[] (1MB)
function Copy-Bytes($from, [UInt64]$len) {
    while ($len -gt 0) {
        $n = [int][Math]::Min([UInt64]$buf.Length, $len)
        $r = $from.Read($buf, 0, $n)
        if ($r -le 0) { throw '讀取中斷' }
        $dst.Write($buf, 0, $r)
        $len -= [UInt64]$r
    }
}
try {
    $count = $br.ReadUInt32()
    for ($i = 0; $i -lt $count; $i++) {
        $t = $br.ReadByte()
        if ($t -eq 0) {
            $off = $br.ReadUInt64(); $len = $br.ReadUInt64()
            [void]$src.Seek([Int64]$off, 'Begin')
            Copy-Bytes $src $len
        } else {
            $len = $br.ReadUInt64()
            Copy-Bytes $fs $len
        }
    }
} finally {
    $dst.Close(); $src.Close(); $br.Close()
}

if ((Get-Item -LiteralPath $Tmp).Length -ne $ZhSize -or (Get-Md5 $Tmp) -ne $ZhMd5) {
    Remove-Item -LiteralPath $Tmp -Force
    throw '產生的檔案驗證失敗，沒有修改遊戲。請重新下載中文化再試。'
}
Move-Item -LiteralPath $Tmp -Destination $Pck -Force
Write-Host ''
Write-Host '安裝完成！開啟遊戲即可。'
Write-Host 'Steam 更新或「驗證遊戲檔案完整性」會把遊戲換回英文，屆時再執行一次「安裝中文化.bat」。'
