<# :
@echo off
chcp 65001 >nul
title Reno Z Toolkit
set "RZ_ROOT=%~dp0"
set "RZ_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:RZ_SELF,[Text.Encoding]::UTF8); & ([ScriptBlock]::Create($s))"
if errorlevel 1 pause
exit /b
#>
# =====================================================================
#  RENO Z TOOLKIT — root + Burp cho Oppo Reno Z (CPH1979 · MediaTek MT6779)
#  https://github.com/hau2212/theMythOf-rootPhone
#  Một file duy nhất: bấm đúp RenoZ_Toolkit.bat là có menu.
#  Công cụ, bản sao lưu, log... được tạo trong thư mục cạnh file này.
# =====================================================================
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

# ------------------------------------------------------------------ đường dẫn
$Root = "$env:RZ_ROOT".TrimEnd('\')
if (-not $Root) { $Root = (Get-Location).Path }
$Tools     = Join-Path $Root 'tools'
$Backup    = Join-Path $Root 'backup'
$LogDir    = Join-Path $Root 'logs'
$Log       = Join-Path $LogDir 'toolkit.log'
$LastMtk   = Join-Path $LogDir 'last_mtk.txt'
$StateFile = Join-Path $Root 'progress.txt'
$GptFile   = Join-Path $Root 'gpt.txt'
$BootFile  = Join-Path $Root 'bootpart.txt'
$ErasedFlag = Join-Path $Root 'erased.txt'
$Patched   = Join-Path $Root 'magisk_patched.img'
$Runner    = Join-Path $Tools 'run_mtk.py'
$CaDir     = Join-Path $Tools 'burp_ca'
$PortFile  = Join-Path $Tools 'burp_port.txt'

$PyVer     = '3.12.10'
$PyUrl     = "https://www.python.org/ftp/python/$PyVer/python-$PyVer-amd64.exe"
$PyDir     = Join-Path $Tools 'python312'
$Venv      = Join-Path $Tools 'venv'
$VPy       = Join-Path $Venv 'Scripts\python.exe'
$MtkZipUrl = 'https://github.com/bkerler/mtkclient/archive/refs/heads/main.zip'
$MtkDir    = Join-Path $Tools 'mtkclient-main'
$MtkPy     = Join-Path $MtkDir 'mtk.py'
$PtUrl     = 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip'
$UsbDkUrl  = 'https://github.com/daynix/UsbDk/releases/download/v1.00-22/UsbDk_1.0.22_x64.msi'
$MagiskVer = 'v30.7'
$MagiskUrl = "https://github.com/topjohnwu/Magisk/releases/download/$MagiskVer/Magisk-$MagiskVer.apk"
$MagiskApk = Join-Path $Tools "Magisk-$MagiskVer.apk"
$ModId     = 'burp_ca_system'

$ExpectModel = 'CPH1979'
$ExpectPlat  = 'mt6779'
$CritRe = '^(boot(_a|_b)?|recovery|vbmeta.*|lk.*|seccfg|nvram|nvdata|nvcfg|protect1|protect2|persist|proinfo|dtbo.*|logo|para|frp|tee1|tee2|opporeserve.*)$'
$Spin = @('|', '/', '-', '\')

$Version = '1.0.0'
$RepoUrl = 'https://github.com/hau2212/theMythOf-rootPhone'

# Trạng thái dùng chung (hashtable để mọi hàm cùng sửa được)
$G = @{ Adb = $null; Cur = 0; Parts = @(); PartLen = @{}; MtkText = ''; UsbDkFresh = $false; Quit = $false }

# ------------------------------------------------------------------ in ra màn hình
function Write-Log([string]$m) {
    try { Add-Content -Path $Log -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) -Encoding UTF8 -ErrorAction Stop } catch {}
}
function Step([string]$n, [string]$t) {
    $G.Cur = $n
    Write-Host ''
    Write-Host ("  ── BƯỚC {0}: {1} ──" -f $n, $t) -ForegroundColor Cyan
    Write-Log "== BƯỚC ${n}: $t"
}
function Info([string]$m) { Write-Host "  [i] $m" -ForegroundColor Gray }
function Ok([string]$m)   { Write-Host "  [OK] $m" -ForegroundColor Green; Write-Log "[OK] $m" }
function Warn([string]$m) { Write-Host "  [!] $m" -ForegroundColor Yellow; Write-Log "[WARN] $m" }
function Fail([string]$m) {
    Write-Host "  [LỖI] $m" -ForegroundColor Red
    Write-Log "[FAIL] $m"
    Write-Host "        Log: $Log" -ForegroundColor DarkGray
    throw 'STOP'
}
function You([string]$m) {
    try { [Console]::Beep(880, 200) } catch {}
    Write-Host ''
    Write-Host '  >> BẠN LÀM:' -ForegroundColor Black -BackgroundColor Yellow -NoNewline
    Write-Host " $m" -ForegroundColor Yellow
}
function Pause-Enter { [void](Read-Host '     -> Xong thì nhấn Enter để tiếp tục') }
function Ask-Yes([string]$q) { $a = Read-Host "     -> $q [Y/n]"; return -not ($a -match '^\s*[nN]') }
function Clear-Line { Write-Host ("`r" + (' ' * 100) + "`r") -NoNewline }

function Wait-Proc($p, [string]$label) {
    $i = 0; $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not $p.HasExited) {
        Write-Host ("`r  {0} {1}... {2}s   " -f $Spin[$i++ % 4], $label, [int]$sw.Elapsed.TotalSeconds) -NoNewline
        Start-Sleep -Milliseconds 250
    }
    Clear-Line
    return $p.ExitCode
}

function Download([string]$url, [string]$out, [string]$label) {
    if ((Test-Path $out) -and ((Get-Item $out).Length -gt 0)) { Ok "Đã có sẵn $label"; return }
    Info "Đang tải $label"
    Info "   nguồn: $url"
    New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
    $tmp = "$out.part"
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    $rc = 1
    if (Test-Path $curl) { & $curl -fL --progress-bar -o $tmp $url; $rc = $LASTEXITCODE }
    else { try { Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing; $rc = 0 } catch { $rc = 1 } }
    if ($rc -ne 0 -or -not (Test-Path $tmp)) { Fail "Tải $label lỗi (mã $rc). Kiểm tra mạng rồi thử lại." }
    Move-Item -Force $tmp $out
    Ok ("Đã tải {0} ({1:N1} MB)" -f $label, ((Get-Item $out).Length / 1MB))
}

# ------------------------------------------------------------------ ADB
function Find-Adb {
    foreach ($p in @((Join-Path $Tools 'platform-tools\adb.exe'), (Join-Path $Root 'platform-tools\adb.exe'))) {
        if (Test-Path $p) { $G.Adb = $p; return $true }
    }
    $c = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($c) { $G.Adb = $c.Source; return $true }
    return $false
}
function Ensure-Adb {
    if (Find-Adb) { return }
    Warn 'Máy tính này chưa có adb (công cụ nói chuyện với điện thoại).'
    if (-not (Ask-Yes 'Tải Android platform-tools (adb) từ dl.google.com, khoảng 8 MB?')) { Fail 'Cần adb để làm việc với điện thoại.' }
    $zip = Join-Path $Tools 'platform-tools.zip'
    Download $PtUrl $zip 'Android platform-tools (adb)'
    Info 'Đang giải nén platform-tools...'
    Expand-Archive -Path $zip -DestinationPath $Tools -Force
    if (-not (Find-Adb)) { Fail 'Không thấy adb.exe sau khi giải nén.' }
    Ok "adb: $($G.Adb)"
}
function Adb-State {
    if (-not $G.Adb) { return '' }
    $s = & $G.Adb get-state 2>$null
    if ($LASTEXITCODE -eq 0 -and $s) { return ("$s").Trim() }
    return ''
}
function Adb-Text([string]$cmd) {
    $o = & $G.Adb shell $cmd 2>$null
    if ($null -eq $o) { return '' }
    return (($o | Out-String).Trim())
}
function Wait-Adb {
    $i = 0; $hinted = $false; $sw = [Diagnostics.Stopwatch]::StartNew()
    & $G.Adb start-server *> $null
    while ((Adb-State) -ne 'device') {
        $devs = (& $G.Adb devices 2>$null | Out-String)
        if ($devs -match 'unauthorized') { $msg = "Trên điện thoại bấm 'Cho phép' gỡ lỗi USB" }
        else { $msg = 'Đang chờ điện thoại (cắm cáp + bật Gỡ lỗi USB)' }
        Write-Host ("`r  {0} {1}... {2}s   " -f $Spin[$i++ % 4], $msg, [int]$sw.Elapsed.TotalSeconds) -NoNewline
        if (-not $hinted -and $sw.Elapsed.TotalSeconds -gt 60 -and $devs -notmatch 'unauthorized') {
            $hinted = $true; Write-Host ''
            Warn 'Chưa thấy máy sau 60 giây: kéo thanh thông báo → chọn USB "Truyền tệp"; đổi cáp/cổng; tắt-bật lại Gỡ lỗi USB.'
        }
        Start-Sleep -Seconds 1
    }
    Clear-Line; Ok 'Đã thấy điện thoại qua ADB'
}
function Wait-Boot {
    $i = 0; $sw = [Diagnostics.Stopwatch]::StartNew()
    while (((Adb-State) -ne 'device') -or ((Adb-Text 'getprop sys.boot_completed') -ne '1')) {
        Write-Host ("`r  {0} Đang chờ điện thoại khởi động xong... {1}s   " -f $Spin[$i++ % 4], [int]$sw.Elapsed.TotalSeconds) -NoNewline
        Start-Sleep -Seconds 2
    }
    Clear-Line; Ok "Điện thoại đã khởi động xong ($([int]$sw.Elapsed.TotalSeconds)s)"
}
function PowerOff-ViaAdb {
    if ((Adb-State) -eq 'device') {
        Info 'Đang tắt điện thoại qua ADB...'
        & $G.Adb shell reboot -p *> $null
        Start-Sleep -Seconds 5
    }
}
function Test-Root {
    $id = (& $G.Adb shell 'su -c id' 2>&1 | Out-String).Trim()
    return ($id -match 'uid=0')
}

# ================================================================== PHẦN ROOT
$RunnerCode = @'
# run_mtk.py - chay mtk.py cua mtkclient, hien output truc tiep len console (giu thanh tien do)
# va dong thoi luu toan bo output vao file log. Dung: python run_mtk.py <log> <mtk.py> <tham so...>
import os, subprocess, sys
def main():
    log_path, mtk_py = sys.argv[1], sys.argv[2]
    args = sys.argv[3:]
    con = None
    if os.name == "nt":
        try:
            con = open("CONOUT$", "wb", buffering=0)
        except OSError:
            con = None
    if con is None:
        con = sys.stdout.buffer
    env = dict(os.environ, PYTHONUNBUFFERED="1", PYTHONIOENCODING="utf-8")
    with open(log_path, "wb") as log:
        log.write(("$ mtk " + " ".join(args) + "\n").encode("utf-8"))
        p = subprocess.Popen([sys.executable, "-u", mtk_py] + args, cwd=os.path.dirname(os.path.abspath(mtk_py)),
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
        try:
            while True:
                b = p.stdout.read1(4096)
                if not b:
                    break
                con.write(b)
                if con is sys.stdout.buffer:
                    con.flush()
                log.write(b); log.flush()
            rc = p.wait()
        except KeyboardInterrupt:
            p.terminate(); rc = 130
    return rc
if __name__ == "__main__":
    sys.exit(main())
'@

function Write-Runner {
    New-Item -ItemType Directory -Force -Path $Tools | Out-Null
    $want = $RunnerCode -replace "`r`n", "`n"
    $have = ''
    if (Test-Path $Runner) { $have = ([IO.File]::ReadAllText($Runner)) -replace "`r`n", "`n" }
    if ($have -ne $want) { [IO.File]::WriteAllText($Runner, $want, (New-Object System.Text.UTF8Encoding($false))) }
}
function Test-RootTools {
    foreach ($f in @($VPy, $MtkPy)) { if (-not (Test-Path $f)) { Fail "Thiếu $f — chạy lại từ bước 2." } }
    Ensure-Adb
    Write-Runner
}

function Run-Mtk([string]$Desc, [string[]]$MtkArgs, [string]$Expect) {
    Test-RootTools
    while ($true) {
        You ("Vào chế độ BROM để: $Desc`n" +
             "       1) Rút cáp khỏi điện thoại. Máy phải TẮT HẲN (màn hình tối hoàn toàn).`n" +
             "       2) Nhấn Enter ở đây. Khi thấy 'Port - Hint' / dấu chấm '.....':`n" +
             "          GIỮ ĐỒNG THỜI Vol+ và Vol-, rồi cắm cáp. Thấy 'Device detected' thì thả tay.`n" +
             "       3) Trong lúc chạy: KHÔNG chạm/di chuyển điện thoại và cáp.`n" +
             "          (Chữ đứng yên quá 30 giây: đóng cửa sổ, rút cáp, giữ nút nguồn 10 giây, chạy lại.)")
        Pause-Enter
        Write-Log ("---- mtk " + ($MtkArgs -join ' '))
        if (Test-Path $LastMtk) { Remove-Item -Force $LastMtk }
        & $VPy $Runner $LastMtk $MtkPy @MtkArgs
        $rc = $LASTEXITCODE
        $text = ''
        if (Test-Path $LastMtk) {
            $text = [IO.File]::ReadAllText($LastMtk)
            Add-Content -Path $Log -Value $text -Encoding UTF8 -ErrorAction SilentlyContinue
        }
        $G.MtkText = $text
        $seen = (-not $Expect) -or ($text -match $Expect)
        if ($rc -eq 0 -and $seen) { Ok $Desc; return }
        if (-not $seen) { Warn "$Desc chưa thành công (mã $rc): không thấy dòng xác nhận mong đợi." }
        else { Warn "$Desc chưa thành công (mã $rc)." }
        if ($text -match 'USBError|Input/Output Error|Handshake failed') {
            Warn 'Kết nối USB chập chờn: rút cáp, giữ nút nguồn 10 giây, đổi cổng USB (ưu tiên USB 2.0) rồi thử lại.'
        }
        if ($G.UsbDkFresh) { Warn 'Driver UsbDk vừa cài: nếu không nhận máy, hãy khởi động lại Windows rồi chạy lại.' }
        if (-not (Ask-Yes 'Thử lại bước này?')) { Fail "Dừng ở: $Desc" }
    }
}

function Load-Parts {
    if (-not (Test-Path $GptFile)) { Fail 'Chưa có bảng phân vùng — chạy lại từ bước 4.' }
    $esc = [char]27
    $names = New-Object System.Collections.Generic.List[string]
    $G.PartLen = @{}
    foreach ($line in [IO.File]::ReadAllLines($GptFile)) {
        $clean = $line -replace "$esc\[[0-9;]*[A-Za-z]", ''
        if ($clean -match '^\s*([A-Za-z0-9_.\-]+):\s+Offset 0x[0-9a-fA-F]+, Length 0x([0-9a-fA-F]+)') {
            if (-not $names.Contains($Matches[1])) {
                $names.Add($Matches[1])
                $G.PartLen[$Matches[1]] = [Convert]::ToInt64($Matches[2], 16)
            }
        }
    }
    if ($names.Count -eq 0) { Fail "Không đọc được tên phân vùng. Mở Issue trên GitHub kèm file $GptFile." }
    $G.Parts = @($names)
}
function Get-Incomplete([string[]]$list) {
    foreach ($n in $list) {
        $f = Join-Path $Backup "$n.img"
        $want = $G.PartLen[$n]
        if (-not (Test-Path $f)) { $n; continue }
        $have = (Get-Item $f).Length
        if ($have -eq 0 -or ($want -and $have -ne $want)) { $n }
    }
}
function Get-BootPart {
    if (-not (Test-Path $BootFile)) { Fail 'Chưa biết tên phân vùng boot — chạy lại từ bước 4.' }
    return ((Get-Content $BootFile -Raw).Trim())
}

function S1 {
    Step 1 'Kiểm tra máy tính + xin phép tải công cụ'
    if (-not [Environment]::Is64BitOperatingSystem) { Fail 'Cần Windows 64-bit.' }
    Info 'Sẽ tải về thư mục tools\ (tất cả từ nguồn chính thức):'
    Write-Host '       - mtkclient ............................. github.com/bkerler/mtkclient'
    Write-Host '       - Python 3.12 (nếu máy chưa có) ......... python.org (~26 MB)'
    Write-Host '       - Thư viện Python cho mtkclient ......... pypi.org (~30-50 MB)'
    Write-Host '       - Android platform-tools (adb) .......... dl.google.com (~8 MB)'
    Write-Host '       - Driver UsbDk 1.0.22 ................... github.com/daynix/UsbDk'
    Write-Host '       - Magisk v30.7 .......................... github.com/topjohnwu/Magisk (~11 MB)'
    Info 'Và cài driver UsbDk (Windows sẽ hỏi quyền Admin, bấm Yes).'
    if (-not (Ask-Yes 'Đồng ý tải và cài những thứ trên?')) { Fail 'Bạn chọn không tải. Chưa có gì thay đổi.' }
    Ok 'Đã đồng ý'
}
function Find-Python {
    $own = Join-Path $PyDir 'python.exe'
    if (Test-Path $own) { return $own }
    if (Get-Command py.exe -ErrorAction SilentlyContinue) {
        foreach ($v in @('3.12', '3.11', '3.13', '3.10')) {
            $exe = & py.exe "-$v" -c "import sys;print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $exe) { return ("$exe").Trim() }
        }
    }
    foreach ($c in @(Get-Command python.exe -All -ErrorAction SilentlyContinue)) {
        if ($c.Source -like '*WindowsApps*') { continue }
        $ver = & $c.Source -c "import sys;print('%d.%d' % sys.version_info[:2])" 2>$null
        if ($LASTEXITCODE -eq 0 -and ("$ver").Trim() -match '^3\.(10|11|12|13)$') { return $c.Source }
    }
    return $null
}
function S2 {
    Step 2 'Tải + cài công cụ'
    New-Item -ItemType Directory -Force -Path $Tools, $Backup, $LogDir | Out-Null
    $base = Find-Python
    if (-not $base) {
        $exe = Join-Path $Tools "python-$PyVer-amd64.exe"
        Download $PyUrl $exe "Python $PyVer"
        $pyArgs = "/quiet InstallAllUsers=0 TargetDir=`"$PyDir`" Include_launcher=0 InstallLauncherAllUsers=0 PrependPath=0 Shortcuts=0 Include_test=0 Include_doc=0 AssociateFiles=0"
        $p = Start-Process -FilePath $exe -ArgumentList $pyArgs -PassThru
        try { $null = $p.Handle } catch {}
        $rc = Wait-Proc $p 'Đang cài Python riêng vào tools\python312'
        $base = Join-Path $PyDir 'python.exe'
        if (-not (Test-Path $base)) { Fail "Cài Python lỗi (mã $rc)." }
    }
    Ok "Python: $base"
    if (-not (Test-Path $MtkPy)) {
        $zip = Join-Path $Tools 'mtkclient-main.zip'
        Download $MtkZipUrl $zip 'mtkclient'
        Info 'Đang giải nén mtkclient...'
        Expand-Archive -Path $zip -DestinationPath $Tools -Force
        if (-not (Test-Path $MtkPy)) { Fail 'Không thấy mtk.py sau khi giải nén.' }
    }
    Ok "mtkclient: $MtkDir"
    if (-not (Test-Path $VPy)) {
        Info 'Đang tạo môi trường Python riêng (venv)...'
        & $base -m venv $Venv
        if (-not (Test-Path $VPy)) { Fail 'Tạo venv lỗi.' }
    }
    $req = Join-Path $Tools 'requirements-cli.txt'
    Get-Content (Join-Path $MtkDir 'requirements.txt') |
        Where-Object { $_.Trim() -and ($_ -notmatch '^\s*(pyside6|shiboken6|flake8|mfusepy)\b') } |
        Set-Content -Path $req -Encoding ASCII
    Info 'Đang cài thư viện cho mtkclient (pip hiện tiến độ bên dưới)...'
    & $VPy -m pip install --disable-pip-version-check -r $req
    if ($LASTEXITCODE -ne 0) { Fail 'Cài thư viện Python lỗi — xem các dòng đỏ phía trên.' }
    Ok 'Đã cài thư viện cho mtkclient'
    Ensure-Adb
    if (Get-Service -Name UsbDk -ErrorAction SilentlyContinue) { Ok 'Driver UsbDk đã có sẵn' }
    else {
        $msi = Join-Path $Tools 'UsbDk_1.0.22_x64.msi'
        Download $UsbDkUrl $msi 'driver UsbDk 1.0.22'
        You 'Windows sắp hỏi "Do you want to allow this app to make changes...?" → bấm YES để cài driver UsbDk.'
        Info 'Đang cài driver UsbDk (Windows hiện cửa sổ tiến độ riêng, đợi nó tự đóng)...'
        $rc = -1
        try {
            $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList "/i `"$msi`" /qb /norestart" -Verb RunAs -Wait -PassThru -ErrorAction Stop
            $rc = $p.ExitCode
        } catch { Fail 'Bạn đã bấm No (hoặc Windows chặn) ở hộp thoại quyền Admin. Chạy lại và bấm Yes.' }
        if (-not (Get-Service -Name UsbDk -ErrorAction SilentlyContinue)) { Fail "Cài UsbDk chưa thành công (mã $rc)." }
        $G.UsbDkFresh = $true
        Ok 'Đã cài driver UsbDk'
        Warn 'Nên khởi động lại Windows trước khi sang bước 4 (UsbDk cần restart mới chạy ổn định).'
    }
    Write-Runner
}
function S3 {
    Step 3 'Nhận diện điện thoại qua ADB'
    Ensure-Adb
    You ("Trên điện thoại:`n" +
         "       - Cài đặt → Giới thiệu về điện thoại → Phiên bản → bấm 'Số bản dựng' 7 lần.`n" +
         "       - Cài đặt → Cài đặt bổ sung → Tùy chọn nhà phát triển → bật 'Gỡ lỗi USB'.`n" +
         "       - Cắm cáp, bấm 'Cho phép'. Nhớ đã đăng xuất tài khoản Google + OPPO.")
    Pause-Enter
    Wait-Adb
    $model = Adb-Text 'getprop ro.product.model'
    $plat  = Adb-Text 'getprop ro.board.platform'
    if (-not $plat) { $plat = Adb-Text 'getprop ro.hardware' }
    Info "Model: $model | Chip: $plat | Build: $(Adb-Text 'getprop ro.build.display.id')"
    if (($model -notlike "*$ExpectModel*") -or ($plat -notlike "$ExpectPlat*")) {
        Fail "Đây không phải Reno Z CPH1979 / $ExpectPlat — dừng để tránh làm hỏng máy."
    }
    $dump = Adb-Text 'dumpsys account'
    $types = @([regex]::Matches($dump, 'Account \{name=[^,}]+, type=([^,}\s]+)\}') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $bad = @($types | Where-Object { $_ -eq 'com.google' -or $_ -match 'oppo|heytap|coloros' })
    if ($bad.Count -gt 0) {
        Warn ("Máy đang đăng nhập tài khoản ({0}). Sau khi xoá máy có thể bị khoá, đòi đúng tài khoản cũ." -f ($bad -join ', '))
        if (-not (Ask-Yes 'Bạn chắc chắn nhớ mật khẩu và muốn đi tiếp? (khuyên: chọn n, đăng xuất rồi chạy lại)')) {
            Fail 'Hãy đăng xuất tài khoản trên điện thoại (Cài đặt → Người dùng & tài khoản) rồi chạy lại.'
        }
    } else { Ok 'Không có tài khoản Google/OPPO nào đang đăng nhập' }
    Ok 'Đúng máy Oppo Reno Z (CPH1979, MT6779)'
}
function S4 {
    Step 4 'Đọc bảng phân vùng (BROM lần 1)'
    PowerOff-ViaAdb
    Run-Mtk 'đọc bảng phân vùng (printgpt)' @('printgpt') 'Offset 0x'
    Copy-Item -Force $LastMtk $GptFile
    Load-Parts
    Ok "Máy có $($G.Parts.Count) phân vùng"
    $bp = $null
    foreach ($p in @('boot', 'boot_a')) { if ($G.Parts -contains $p) { $bp = $p; break } }
    if (-not $bp) { Fail "Không thấy phân vùng boot. Mở Issue trên GitHub kèm file $GptFile." }
    Set-Content -Path $BootFile -Value $bp -Encoding ASCII
    Ok "Phân vùng boot: $bp"
}
function S5 {
    Step 5 'Sao lưu phân vùng quan trọng (BROM lần 2)'
    Load-Parts
    $sel = @($G.Parts | Where-Object { $_ -match $CritRe })
    if ($sel.Count -eq 0) { Fail 'Không chọn được phân vùng nào để sao lưu.' }
    New-Item -ItemType Directory -Force -Path $Backup | Out-Null
    $need = @(Get-Incomplete $sel)
    if ($need.Count -eq 0) { Ok 'Các phân vùng đã được sao lưu đủ từ trước' }
    else {
        if ($need.Count -lt $sel.Count) { Ok ("Đã có {0} phân vùng từ lần trước, chỉ đọc thêm {1}." -f ($sel.Count - $need.Count), $need.Count) }
        Info ("Sẽ sao lưu: {0}" -f ($need -join ', '))
        $files = ($need | ForEach-Object { Join-Path $Backup "$_.img" }) -join ','
        Run-Mtk "sao lưu $($need.Count) phân vùng" @('r', ($need -join ','), $files) 'Dumped'
    }
    $missing = @(Get-Incomplete $sel)
    if ($missing.Count -gt 0) { Fail ("Sao lưu còn thiếu/chưa đủ: {0}. Chạy lại bước 5 — chỉ đọc lại phần thiếu." -f ($missing -join ', ')) }
    Get-ChildItem -Path $Backup -Filter *.img | Get-FileHash -Algorithm SHA256 |
        ForEach-Object { "{0}  {1}" -f $_.Hash.ToLower(), (Split-Path $_.Path -Leaf) } |
        Set-Content -Path (Join-Path $Backup 'SHA256SUMS.txt') -Encoding ASCII
    Ok ("Sao lưu xong: {0}" -f $Backup)
    You 'Chép thêm thư mục backup sang chỗ khác (USB, Google Drive...). Trong đó có IMEI.'
    Pause-Enter
}
function S6 {
    Step 6 'XOÁ dữ liệu + MỞ KHOÁ bootloader'
    Load-Parts
    $bp = Get-BootPart
    if (-not (Test-Path (Join-Path $Backup "$bp.img"))) { Fail "Chưa có bản sao lưu $bp — chạy lại bước 5." }
    if (Test-Path $ErasedFlag) { Ok 'Đã xoá dữ liệu ở lần chạy trước — chỉ làm phần mở khoá.' }
    else {
        Warn 'Bước này XOÁ VĨNH VIỄN toàn bộ dữ liệu trên điện thoại. Không hoàn tác được.'
        $ans = Read-Host '     -> Gõ chính xác XOA (chữ in hoa) để đồng ý, gõ khác = dừng'
        if ($ans -cne 'XOA') { Fail 'Đã dừng theo lựa chọn của bạn. Chưa có gì bị xoá.' }
        $list = (@(@('metadata', 'userdata', 'md_udc') | Where-Object { $G.Parts -contains $_ })) -join ','
        Run-Mtk "xoá $list" @('e', $list) 'Formatted'
        Set-Content -Path $ErasedFlag -Value (Get-Date -Format s) -Encoding ASCII
    }
    Run-Mtk 'mở khoá bootloader (seccfg unlock)' @('da', 'seccfg', 'unlock') 'Successfully wrote seccfg|already unlocked'
    if ($G.MtkText -match 'already unlocked') { Info 'mtkclient báo máy đã mở khoá từ trước.' }
    You ("Rút cáp, giữ nút nguồn để bật máy. Cảnh báo 'Orange state' vài giây là bình thường;`n" +
         "       nếu hiện 'dm-verity corruption' thì bấm nút nguồn để đi tiếp. Lần đầu có thể mất 3-10 phút.")
    Pause-Enter
}
function Wait-Patched {
    $i = 0; $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $f = Adb-Text 'ls -t /sdcard/Download/magisk_patched-*.img 2>/dev/null | head -n 1'
        if ($f) {
            $s1 = Adb-Text "stat -c %s '$f'"; Start-Sleep -Seconds 2; $s2 = Adb-Text "stat -c %s '$f'"
            if ($s1 -and ($s1 -eq $s2) -and ($s1 -ne '0')) { Clear-Line; Ok "Thấy file đã vá: $f"; return $f }
        }
        Write-Host ("`r  {0} Đang chờ bạn vá boot trong app Magisk... {1}s   " -f $Spin[$i++ % 4], [int]$sw.Elapsed.TotalSeconds) -NoNewline
        Start-Sleep -Seconds 1
    }
}
function S7 {
    Step 7 'Cài Magisk + vá boot trên điện thoại'
    Ensure-Adb
    $src = Join-Path $Backup "$(Get-BootPart).img"
    if (-not (Test-Path $src)) { Fail "Không thấy $src" }
    You "Vào màn hình chính của điện thoại, bật Gỡ lỗi USB, cắm cáp, bấm 'Cho phép'."
    Pause-Enter
    Wait-Adb
    $vbs = Adb-Text 'getprop ro.boot.verifiedbootstate'; $fl = Adb-Text 'getprop ro.boot.flash.locked'; $vds = Adb-Text 'getprop ro.boot.vbmeta.device_state'
    Info "Trạng thái khoá theo Android: verifiedbootstate=$vbs | flash.locked=$fl | device_state=$vds"
    if ($vbs -eq 'orange' -or $fl -eq '0' -or $vds -eq 'unlocked') { Ok 'Android xác nhận bootloader ĐANG MỞ KHOÁ' }
    elseif ($vbs -eq 'green' -or $vbs -eq 'yellow' -or $fl -eq '1' -or $vds -eq 'locked') { Fail 'Android báo bootloader vẫn KHOÁ — dừng lại an toàn, chưa ghi gì.' }
    elseif (-not (Ask-Yes 'Không đọc được trạng thái khoá. Vẫn đi tiếp?')) { Fail 'Đã dừng theo lựa chọn của bạn.' }
    Download $MagiskUrl $MagiskApk "Magisk $MagiskVer"
    Info 'Đang cài app Magisk lên điện thoại...'
    $o = (& $G.Adb install -r $MagiskApk 2>&1 | Out-String)
    if ($o -notmatch 'Success') { Write-Host $o; Fail 'Cài Magisk lỗi.' }
    Ok 'Đã cài app Magisk'
    & $G.Adb push $src /sdcard/Download/boot.img
    if ($LASTEXITCODE -ne 0) { Fail 'Đẩy file lỗi.' }
    Ok 'Đã đẩy boot.img lên Download/'
    You ("Mở app Magisk: ô Magisk phải ghi 'Ramdisk: Có'. Bấm 'Cài đặt' → bỏ chọn 'Recovery Mode' nếu có →`n" +
         "       'Chọn và vá một tệp' → chọn Download/boot.img → 'Bắt đầu' → đợi '- All done!'. Script tự phát hiện.")
    $remote = Wait-Patched
    & $G.Adb pull $remote $Patched
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Patched)) { Fail 'Kéo file đã vá về máy tính lỗi.' }
    Ok 'Đã có magisk_patched.img'
}
function S8 {
    Step 8 'Ghi boot đã vá vào máy (BROM)'
    $bp = Get-BootPart
    if (-not (Test-Path $Patched)) { Fail 'Chưa có magisk_patched.img — chạy lại bước 7.' }
    PowerOff-ViaAdb
    Run-Mtk "ghi magisk_patched.img vào $bp" @('w', $bp, $Patched) 'Wrote'
    You "Rút cáp, bật máy, đợi vào màn hình chính rồi cắm cáp lại. (Kẹt logo quá 5 phút → menu 'Cứu máy'.)"
    Pause-Enter
}
function S9 {
    Step 9 'Kiểm tra quyền root'
    Ensure-Adb
    Wait-Adb
    You "Nếu điện thoại hỏi quyền Superuser cho 'Shell' → bấm Cho phép."
    if (Test-Root) { Ok 'ROOT THÀNH CÔNG!' }
    else { Fail "Chưa thấy uid=0. Mở Magisk xem dòng 'Đã cài đặt' có số phiên bản không, rồi chụp màn hình mở Issue trên GitHub." }
}

function Action-RootWizard {
    Write-Host '  TRÌNH HƯỚNG DẪN ROOT (9 bước)' -ForegroundColor White
    Write-Host '   1 Kiểm tra + xin phép   2 Cài công cụ   3 Nhận diện   4 Bảng phân vùng   5 Sao lưu' -ForegroundColor Gray
    Write-Host '   6 Xoá + mở khoá         7 Magisk vá boot  8 Ghi boot   9 Kiểm tra root' -ForegroundColor Gray
    $done = 0
    if (Test-Path $StateFile) { $done = [int]((Get-Content $StateFile -Raw).Trim()) }
    if ($done -ge 9) {
        Info 'Máy này đã root xong trước đó.'
        $a = Read-Host '     -> Enter = chỉ kiểm tra root (bước 9); gõ 7 = root lại sau khi cập nhật ColorOS; gõ số khác = chạy từ bước đó'
        if ($a -match '^\s*[1-9]\s*$') { $from = [int]$a } else { $from = 9 }
    } elseif ($done -gt 0) {
        $a = Read-Host ("     -> Lần trước xong tới bước {0}. Enter = chạy tiếp bước {1}, hoặc gõ số bước" -f $done, ($done + 1))
        if ($a -match '^\s*[1-9]\s*$') { $from = [int]$a } else { $from = $done + 1 }
    } else { $from = 1 }
    for ($n = $from; $n -le 9; $n++) {
        & ("S$n")
        Set-Content -Path $StateFile -Value $n -Encoding ASCII
    }
    Ok 'Hoàn tất trình hướng dẫn root.'
}
function Action-RestoreBoot {
    Write-Host '  CỨU MÁY: ghi lại boot gốc (máy về trạng thái chưa root, bootloader vẫn mở)' -ForegroundColor White
    $src = Join-Path $Backup "$(Get-BootPart).img"
    if (-not (Test-Path $src)) { Fail "Không thấy bản sao lưu $src" }
    if (-not (Ask-Yes 'Ghi lại boot gốc từ bản sao lưu?')) { return }
    $G.Cur = 'cứu máy'
    Run-Mtk 'ghi lại boot gốc' @('w', (Get-BootPart), $src) 'Wrote'
    Ok 'Xong. Rút cáp và bật máy.'
}

# ================================================================== PHẦN BURP
function Get-Port { if (Test-Path $PortFile) { $p = (Get-Content $PortFile -Raw).Trim(); if ($p -match '^\d+$') { return [int]$p } }; return 8080 }
function Set-Port([int]$p) { New-Item -ItemType Directory -Force -Path $Tools | Out-Null; Set-Content -Path $PortFile -Value $p -Encoding ASCII }
function Test-TcpPort([int]$port) {
    $c = New-Object System.Net.Sockets.TcpClient
    try { $ar = $c.BeginConnect('127.0.0.1', $port, $null, $null); return ($ar.AsyncWaitHandle.WaitOne(400) -and $c.Connected) }
    catch { return $false } finally { $c.Close() }
}
function Set-GlobalProxy([string]$val) {
    $o1 = (& $G.Adb shell settings put global http_proxy $val 2>&1 | Out-String).Trim()
    if ((Adb-Text 'settings get global http_proxy') -eq $val) { return $true }
    Write-Log "settings put (shell) -> $o1"
    $o2 = (& $G.Adb shell "su -c 'settings put global http_proxy $val'" 2>&1 | Out-String).Trim()
    Write-Log "settings put (su) -> $o2"
    if ((Adb-Text 'settings get global http_proxy') -eq $val) { return $true }
    if ($o1) { Write-Host "        shell: $o1" -ForegroundColor DarkGray }
    if ($o2) { Write-Host "        su   : $o2" -ForegroundColor DarkGray }
    return $false
}
function Test-CaModule { return ((Adb-Text "su -c 'ls /data/adb/modules/$ModId/system/etc/security/cacerts/ 2>/dev/null'") -match '\.0') }

function Get-BurpCa([int]$port) {
    New-Item -ItemType Directory -Force -Path $CaDir | Out-Null
    $der = Join-Path $CaDir 'burp_ca.der'
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    while ($true) {
        if (Test-Path $der) { Remove-Item -Force $der }
        Info "Đang lấy chứng chỉ CA từ Burp (http://burp/cert qua 127.0.0.1:$port)..."
        if (Test-Path $curl) { & $curl -s --max-time 10 --noproxy '' -x "http://127.0.0.1:$port" -o $der 'http://burp/cert' }
        else { try { Invoke-WebRequest -Uri 'http://burp/cert' -Proxy "http://127.0.0.1:$port" -OutFile $der -UseBasicParsing -TimeoutSec 10 } catch {} }
        if ((Test-Path $der) -and (Get-Item $der).Length -gt 300) {
            $b = [IO.File]::ReadAllBytes($der)
            if ($b[0] -eq 0x30) { Ok ("Đã lấy CA của Burp ({0} byte)" -f $b.Length); return $der }
        }
        Warn "Chưa kết nối được tới Burp ở 127.0.0.1:$port."
        You ("Mở Burp → Proxy → Proxy settings: listener 127.0.0.1:$port phải đang Running.`n" +
             "       Hoặc export tay: 'Import / export CA certificate' → 'Certificate in DER format', rồi kéo thả file vào đây.")
        $p = (Read-Host "     -> Cổng Burp, đường dẫn file CA, hoặc Enter để thử lại").Trim().Trim('"')
        if ($p -match '^\d{2,5}$') { $port = [int]$p; Set-Port $port }
        elseif ($p -and (Test-Path $p)) {
            $b = [IO.File]::ReadAllBytes($p)
            if ($b[0] -eq 0x30) { Copy-Item -Force $p $der; Ok 'Đã dùng file CA bạn export'; return $der }
            Warn 'File đó không phải chứng chỉ dạng DER.'
        }
    }
}
function Convert-Ca([string]$der) {
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new([IO.File]::ReadAllBytes($der))
    $hashName = $null
    try {
        $md5 = [System.Security.Cryptography.MD5]::Create().ComputeHash($cert.SubjectName.RawData)
        $hashName = '{0:x8}.0' -f [BitConverter]::ToUInt32($md5, 0)
    } catch {
        if ($cert.Subject -match 'PortSwigger') { $hashName = '9a5ba575.0' } else { Fail 'Máy này chặn MD5 (FIPS) — không tính được tên file CA.' }
    }
    $b64 = [Convert]::ToBase64String($cert.RawData)
    $lines = for ($k = 0; $k -lt $b64.Length; $k += 64) { $b64.Substring($k, [Math]::Min(64, $b64.Length - $k)) }
    $pem = "-----BEGIN CERTIFICATE-----`n" + ($lines -join "`n") + "`n-----END CERTIFICATE-----`n"
    [IO.File]::WriteAllText((Join-Path $CaDir $hashName), $pem, (New-Object System.Text.UTF8Encoding($false)))
    Info ("CA: {0}" -f $cert.Subject)
    return $hashName
}
function Need-RootedPhone {
    Ensure-Adb
    Wait-Adb
    if (-not (Test-Root)) {
        You "Nếu điện thoại hỏi quyền Superuser cho 'Shell' → bấm Cho phép, rồi nhấn Enter."
        Pause-Enter
        if (-not (Test-Root)) { Fail 'Chưa có quyền root qua adb. Mở Magisk → Superuser → bật cho Shell.' }
    }
}

function Action-InstallCa {
    $G.Cur = 'cài CA'
    Write-Host '  CÀI CA CỦA BURP (máy tính này) VÀO SYSTEM STORE + BẬT PROXY' -ForegroundColor White
    Step '1/4' 'Kiểm tra điện thoại + quyền root'
    Need-RootedPhone
    Ok 'Có quyền root'
    Step '2/4' 'Lấy chứng chỉ CA của Burp'
    $port = Get-Port
    $p = Read-Host "     -> Burp đang mở với listener 127.0.0.1:${port}? Enter = đúng, hoặc gõ cổng khác"
    if ($p -match '^\s*\d{2,5}\s*$') { $port = [int]$p }
    Set-Port $port
    $der = Get-BurpCa $port
    $port = Get-Port
    Step '3/4' 'Đưa CA vào system store (module Magisk) + khởi động lại'
    $name = Convert-Ca $der
    Ok "Tên file CA trên Android: $name"
    & $G.Adb push (Join-Path $CaDir $name) "/data/local/tmp/$name" *> $null
    if ($LASTEXITCODE -ne 0) { Fail 'Đẩy file CA lên điện thoại lỗi.' }
    $mod = "/data/adb/modules/$ModId"; $dst = "$mod/system/etc/security/cacerts"
    $sh = @(
        '#!/system/bin/sh',
        "mkdir -p $dst",
        "rm -f $dst/*.0",
        "cp /data/local/tmp/$name $dst/$name",
        "chown -R 0:0 $mod",
        "chmod 755 $mod $mod/system $mod/system/etc $mod/system/etc/security $dst",
        "chmod 644 $dst/$name",
        "chcon -R u:object_r:system_file:s0 $mod/system",
        "printf 'id=$ModId\nname=Burp CA vao system store\nversion=1\nversionCode=1\nauthor=G\ndescription=Dua CA cua Burp vao /system/etc/security/cacerts\n' > $mod/module.prop",
        "rm -f $mod/disable $mod/remove",
        "ls -lZ $dst/$name"
    ) -join "`n"
    $shLocal = Join-Path $CaDir 'install_ca.sh'
    [IO.File]::WriteAllText($shLocal, $sh + "`n", (New-Object System.Text.UTF8Encoding($false)))
    & $G.Adb push $shLocal /data/local/tmp/install_ca.sh *> $null
    & $G.Adb shell chmod 755 /data/local/tmp/install_ca.sh *> $null
    $out = (& $G.Adb shell 'su -c /data/local/tmp/install_ca.sh' 2>&1 | Out-String).Trim()
    Write-Log $out
    if ($out -notmatch [regex]::Escape($name)) { Write-Host $out; Fail 'Tạo module Magisk chưa được.' }
    Ok "Đã tạo module Magisk '$ModId'"
    Info 'Đang khởi động lại điện thoại để Magisk nạp CA (đừng rút cáp)...'
    & $G.Adb reboot *> $null
    Start-Sleep -Seconds 8
    Wait-Boot
    if ((Adb-Text "ls /system/etc/security/cacerts/$name") -notmatch [regex]::Escape($name)) {
        Fail "Chưa thấy CA trong /system sau khi khởi động lại. Mở Magisk → Modules xem '$ModId' có bật không."
    }
    Ok 'CA của Burp đã nằm trong system store'
    Step '4/4' 'Bật proxy qua cáp USB'
    Proxy-On $port
    Test-Hint
}
function Proxy-On([int]$port) {
    & $G.Adb reverse "tcp:$port" "tcp:$port" *> $null
    if ($LASTEXITCODE -ne 0) { Fail 'Không tạo được đường adb reverse.' }
    if (-not (Set-GlobalProxy "127.0.0.1:$port")) {
        Fail "Đặt proxy chưa được. Thử: Tùy chọn nhà phát triển → bật 'Tắt giám sát quyền', và cho Shell quyền Superuser trong Magisk."
    }
    Ok "Điện thoại → proxy 127.0.0.1:$port → (cáp USB) → Burp trên máy tính này"
    if (-not (Test-TcpPort $port)) { Warn "Burp CHƯA chạy ở cổng $port trên máy này → điện thoại sẽ không vào mạng được tới khi mở Burp." }
}
function Test-Hint {
    Write-Host ''
    Info "Thử: chọn 'Mở thử example.com' ở menu, rồi xem Burp → Proxy → HTTP history (để Intercept off)."
    Info 'Trước khi rút cáp: chọn "Tắt proxy" — không thì điện thoại mất mạng.'
}
function Action-ProxyOn {
    Write-Host '  BẬT PROXY QUA CÁP USB' -ForegroundColor White
    Ensure-Adb; Wait-Adb
    if (-not (Test-CaModule)) { Warn 'Điện thoại CHƯA có CA của Burp → HTTPS sẽ lỗi chứng chỉ. Chọn "Cài CA của Burp" ở menu (làm 1 lần).' }
    Proxy-On (Get-Port)
    Test-Hint
}
function Action-ProxyOff {
    Write-Host '  TẮT PROXY' -ForegroundColor White
    Ensure-Adb; Wait-Adb
    $okOff = Set-GlobalProxy ':0'
    & $G.Adb reverse --remove-all *> $null
    if ($okOff) { Ok 'Đã tắt proxy. Giờ rút cáp được, điện thoại vào mạng bình thường.' }
    else { Warn ("Chưa tắt được (đang là: {0}). Kiểm tra Cài đặt Wi-Fi của điện thoại: Proxy = Không." -f (Adb-Text 'settings get global http_proxy')) }
}
function Action-OpenTest {
    Write-Host '  MỞ THỬ https://example.com TRÊN ĐIỆN THOẠI' -ForegroundColor White
    Ensure-Adb; Wait-Adb
    & $G.Adb shell am start -a android.intent.action.VIEW -d https://example.com *> $null
    Ok 'Đã mở trình duyệt trên điện thoại.'
    Info 'Nhìn Burp → Proxy → HTTP history: thấy example.com là bắt được request.'
}
function Action-ChangePort {
    $cur = Get-Port
    $p = Read-Host "     -> Cổng listener của Burp (đang là $cur)"
    if ($p -match '^\s*\d{2,5}\s*$') { Set-Port ([int]$p); Ok "Đã đổi sang cổng $([int]$p). Chọn 'Bật proxy' để áp dụng." }
    else { Info 'Giữ nguyên.' }
}
function Action-OpenFolder { Start-Process explorer.exe $Root; Ok "Đã mở thư mục: $Root" }

# ================================================================== MENU
function Get-Status {
    $st = @{ AdbOk = $false; Phone = ''; Unauth = $false; Root = $false; Ca = $false; Proxy = ''; Rev = $false; Port = (Get-Port); Burp = $false }
    $st.Burp = Test-TcpPort $st.Port
    if (Find-Adb) {
        $st.AdbOk = $true
        & $G.Adb start-server *> $null
        if ((Adb-State) -eq 'device') {
            $st.Phone = "{0} · {1} · Android {2}" -f (Adb-Text 'getprop ro.product.model'), (Adb-Text 'getprop ro.board.platform'), (Adb-Text 'getprop ro.build.version.release')
            $st.Root = Test-Root
            if ($st.Root) { $st.Ca = Test-CaModule }
            $st.Proxy = Adb-Text 'settings get global http_proxy'
            $st.Rev = ((& $G.Adb reverse --list 2>$null | Out-String) -match "tcp:$($st.Port)")
        } elseif ((& $G.Adb devices 2>$null | Out-String) -match 'unauthorized') { $st.Unauth = $true }
    }
    return $st
}
function Show-Status([string]$label, $state, [string]$text) {
    switch ($state) { 'ok' { $c = 'Green'; $dot = '●' } 'warn' { $c = 'Yellow'; $dot = '●' } 'bad' { $c = 'Red'; $dot = '●' } default { $c = 'DarkGray'; $dot = '○' } }
    Write-Host ('   {0} ' -f $dot) -ForegroundColor $c -NoNewline
    Write-Host ('{0,-12}' -f $label) -ForegroundColor Gray -NoNewline
    Write-Host $text -ForegroundColor $c
}
function Center([string]$t, [int]$w) { $pad = [Math]::Max(0, $w - $t.Length); $l = [Math]::Floor($pad / 2); return (' ' * $l) + $t + (' ' * ($pad - $l)) }

$Menu = @(
    @{ G = 'HẰNG NGÀY'; K = '1'; T = 'Bật proxy qua cáp USB (cắm cáp vào để test)'; A = { Action-ProxyOn } },
    @{ G = 'HẰNG NGÀY'; K = '2'; T = 'Tắt proxy (trước khi rút cáp)'; A = { Action-ProxyOff } },
    @{ G = 'HẰNG NGÀY'; K = '3'; T = 'Mở thử https://example.com trên điện thoại'; A = { Action-OpenTest } },
    @{ G = 'CÀI ĐẶT'; K = '4'; T = 'Cài CA của Burp máy này (lần đầu / đổi máy Burp)'; A = { Action-InstallCa } },
    @{ G = 'CÀI ĐẶT'; K = '5'; T = 'Đổi cổng Burp'; A = { Action-ChangePort } },
    @{ G = 'ROOT'; K = '6'; T = 'Trình hướng dẫn root (9 bước, tự chạy tiếp chỗ dở)'; A = { Action-RootWizard } },
    @{ G = 'ROOT'; K = '7'; T = 'Cứu máy: ghi lại boot gốc'; A = { Action-RestoreBoot } },
    @{ G = 'KHÁC'; K = '8'; T = 'Mở thư mục làm việc (backup, logs, tools)'; A = { Action-OpenFolder } },
    @{ G = 'KHÁC'; K = 'R'; T = 'Làm mới trạng thái'; A = $null },
    @{ G = 'KHÁC'; K = 'Q'; T = 'Thoát'; A = $null }
)

function Draw-Screen($st, [int]$sel) {
    Clear-Host
    $w = 66
    Write-Host ''
    Write-Host ('  ╔' + ('═' * $w) + '╗') -ForegroundColor Cyan
    Write-Host ('  ║' + (Center "RENO Z TOOLKIT  v$Version" $w) + '║') -ForegroundColor White
    Write-Host ('  ║' + (Center 'root + Burp cho Oppo Reno Z (CPH1979)' $w) + '║') -ForegroundColor DarkCyan
    Write-Host ('  ╚' + ('═' * $w) + '╝') -ForegroundColor Cyan
    Write-Host ''
    if (-not $st.AdbOk) { Show-Status 'Điện thoại' 'none' 'chưa có adb (sẽ tự tải khi cần)' }
    elseif ($st.Phone) { Show-Status 'Điện thoại' 'ok' $st.Phone }
    elseif ($st.Unauth) { Show-Status 'Điện thoại' 'warn' "đã cắm — bấm 'Cho phép' gỡ lỗi USB trên điện thoại" }
    else { Show-Status 'Điện thoại' 'bad' 'chưa kết nối (cắm cáp + bật Gỡ lỗi USB)' }
    if ($st.Phone) {
        if ($st.Root) { Show-Status 'Root' 'ok' 'có (Magisk)' } else { Show-Status 'Root' 'bad' 'chưa có — chọn 6' }
        if ($st.Root) { if ($st.Ca) { Show-Status 'CA Burp' 'ok' 'đã nằm trong system store' } else { Show-Status 'CA Burp' 'bad' 'chưa cài — chọn 4' } }
        if ($st.Proxy -match '^127\.0\.0\.1:\d+$') {
            if ($st.Rev) { Show-Status 'Proxy' 'ok' "đang bật → $($st.Proxy) (qua cáp)" }
            else { Show-Status 'Proxy' 'warn' "đã đặt $($st.Proxy) nhưng mất đường cáp — chọn 1" }
        } elseif ($st.Proxy -and $st.Proxy -ne 'null' -and $st.Proxy -ne ':0') { Show-Status 'Proxy' 'warn' "đang trỏ tới $($st.Proxy)" }
        else { Show-Status 'Proxy' 'none' 'tắt' }
    }
    if ($st.Burp) { Show-Status 'Burp (PC)' 'ok' "đang nghe ở 127.0.0.1:$($st.Port)" }
    else { Show-Status 'Burp (PC)' 'bad' "không thấy ở cổng $($st.Port) — mở Burp hoặc chọn 5" }
    $grp = ''
    for ($i = 0; $i -lt $Menu.Count; $i++) {
        $it = $Menu[$i]
        if ($it.G -ne $grp) { $grp = $it.G; Write-Host ''; Write-Host ("   {0}" -f $grp) -ForegroundColor DarkCyan }
        $line = ('{0}  {1}' -f $it.K, $it.T)
        if ($i -eq $sel) { Write-Host ' ►' -ForegroundColor Cyan -NoNewline; Write-Host (('  ' + $line).PadRight($w - 1)) -ForegroundColor Black -BackgroundColor Cyan }
        else { Write-Host ('    ' + $line) }
    }
    Write-Host ''
    Write-Host '   ↑↓ chọn · Enter chạy · bấm số/chữ để chọn nhanh' -ForegroundColor DarkGray
    Write-Host "   $RepoUrl" -ForegroundColor DarkGray
}

function Invoke-MenuItem($it) {
    if ($it.K -eq 'Q') { $G.Quit = $true; return }
    if (-not $it.A) { return }
    Clear-Host
    Write-Host ''
    Write-Log ("== MENU {0}: {1}" -f $it.K, $it.T)
    try { & $it.A }
    catch {
        if ("$($_.Exception.Message)" -ne 'STOP') {
            Write-Host "  [LỖI] $($_.Exception.Message)" -ForegroundColor Red
            Write-Log ("[EXCEPTION] " + ($_ | Out-String))
        }
    }
    Write-Host ''
    [void](Read-Host '  Nhấn Enter để về menu')
}

# ------------------------------------------------------------------ chạy
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
Write-Log '===== mở toolkit ====='
try { $Host.UI.RawUI.WindowTitle = 'Reno Z Toolkit' } catch {}
$interactive = $true
try { if ([Console]::IsInputRedirected) { $interactive = $false } } catch { $interactive = $false }
$sel = 0
Clear-Host; Write-Host ''; Write-Host '  Đang kiểm tra điện thoại và Burp...' -ForegroundColor DarkGray
$st = Get-Status
while (-not $G.Quit) {
    Draw-Screen $st $sel
    if ($interactive) {
        $k = [Console]::ReadKey($true)
        $pick = $null
        if ($k.Key -eq 'UpArrow') { $sel = ($sel - 1 + $Menu.Count) % $Menu.Count; continue }
        if ($k.Key -eq 'DownArrow') { $sel = ($sel + 1) % $Menu.Count; continue }
        if ($k.Key -eq 'Escape') { break }
        if ($k.Key -eq 'Enter') { $pick = $sel }
        else {
            $ch = ("" + $k.KeyChar).ToUpper()
            for ($i = 0; $i -lt $Menu.Count; $i++) { if ($Menu[$i].K -eq $ch) { $pick = $i } }
        }
        if ($null -eq $pick) { continue }
    } else {
        $ch = (Read-Host '   Chọn').Trim().ToUpper()
        if (-not $ch) { break }
        $pick = $null
        for ($i = 0; $i -lt $Menu.Count; $i++) { if ($Menu[$i].K -eq $ch) { $pick = $i } }
        if ($null -eq $pick) { continue }
    }
    $sel = $pick
    Invoke-MenuItem $Menu[$pick]
    if (-not $G.Quit) {
        Clear-Host; Write-Host ''; Write-Host '  Đang làm mới trạng thái...' -ForegroundColor DarkGray
        $st = Get-Status
    }
}
Write-Log '===== đóng toolkit ====='
