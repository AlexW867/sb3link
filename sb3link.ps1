<#
.SYNOPSIS
  自動偵測 Microsoft Store 版 Scratch 3 (ScratchFoundation.ScratchDesktop)，
  並設定 .sb3 檔案的開啟關聯。

.DESCRIPTION
  Store 版 Scratch 是用 Desktop Bridge (MSIX) 封裝的 Electron 程式，
  沒有宣告 .sb3 的 FileTypeAssociation，也沒有 App Execution Alias。

  重要：WindowsApps 資料夾裡的 "Scratch 3.exe" 不能直接執行（會得到 Access is denied），
  Store App 必須透過套件身分 (AUMID) 啟動。所以關聯指令不能直接指向那個 exe。

  本腳本會：
    1. 透過 Get-AppxPackage 找到套件與它的 AUMID
    2. 在 %LOCALAPPDATA%\Scratch3Launcher 編譯一個小啟動器 (無主控台視窗)，
       它用 IApplicationActivationManager 以 AUMID 啟動 Scratch 並把 .sb3 路徑傳給它
       （AUMID 不含版本號，所以 Scratch 更新後關聯也不會失效）
    3. 在 HKCU 註冊 ProgId / Capabilities，指向這個啟動器
    4. 若 .sb3 的預設程式還不是它，就開啟「預設應用程式」設定頁讓你確認一次
       （UserChoice 有雜湊保護，無法用腳本直接寫入）

.NOTES
  不需要系統管理員權限（全部寫在 HKCU）。
#>

$ErrorActionPreference = "Stop"

Write-Host "正在尋找 Scratch Desktop 套件..." -ForegroundColor Cyan

$package = Get-AppxPackage -Name "ScratchFoundation.ScratchDesktop" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $package) {
    Write-Host "找不到已安裝的 Scratch Desktop 套件，請確認已從 Microsoft Store 安裝。" -ForegroundColor Red
    exit 1
}

$appId = ([xml](Get-Content -LiteralPath (Join-Path $package.InstallLocation "AppxManifest.xml") -Raw)).Package.Applications.Application |
    Select-Object -First 1 -ExpandProperty Id
$aumid = "$($package.PackageFamilyName)!$appId"
Write-Host "找到套件：$($package.Name) $($package.Version)" -ForegroundColor Green
Write-Host "AUMID：$aumid" -ForegroundColor Green

# ---- 1. 編譯啟動器 ----
$launcherDir = Join-Path $env:LOCALAPPDATA "Scratch3Launcher"
$launcher    = Join-Path $launcherDir "Scratch3Launcher.exe"
New-Item -ItemType Directory -Path $launcherDir -Force | Out-Null

$source = @"
using System;
using System.Runtime.InteropServices;

[ComImport, Guid("2e941141-7f97-4756-ba1d-9decde894a3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IApplicationActivationManager {
    int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
                            [MarshalAs(UnmanagedType.LPWStr)] string arguments,
                            int options, out uint processId);
    int ActivateForFile(IntPtr a, IntPtr b, IntPtr c, out uint d);
    int ActivateForProtocol(IntPtr a, IntPtr b, out uint c);
}

[ComImport, Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")]
class ApplicationActivationManager {}

public static class Scratch3Launcher {
    [STAThread]
    public static int Main(string[] args) {
        string arguments = "";
        if (args.Length > 0) arguments = "\"" + args[0] + "\"";
        uint pid;
        var manager = (IApplicationActivationManager)new ApplicationActivationManager();
        return manager.ActivateApplication("$aumid", arguments, 0, out pid);
    }
}
"@

if (Test-Path $launcher) { Remove-Item $launcher -Force }
Add-Type -TypeDefinition $source -OutputAssembly $launcher -OutputType WindowsApplication
Write-Host "已建立啟動器：$launcher" -ForegroundColor Green

# ---- 2. 註冊 ProgId ----
$progId  = "Scratch3.sb3"
$command = "`"$launcher`" `"%1`""
$icon    = "`"$(Join-Path $package.InstallLocation 'app\Scratch 3.exe')`",0"

New-Item -Path "HKCU:\Software\Classes\$progId" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId" -Name "(Default)" -Value "Scratch 3 Project"

New-Item -Path "HKCU:\Software\Classes\$progId\DefaultIcon" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId\DefaultIcon" -Name "(Default)" -Value $icon

New-Item -Path "HKCU:\Software\Classes\$progId\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId\shell\open\command" -Name "(Default)" -Value $command

New-Item -Path "HKCU:\Software\Classes\.sb3\OpenWithProgids" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\.sb3\OpenWithProgids" -Name $progId -Value ([byte[]]@())

# .sb3 的使用者層級預設 ProgId 也指向我們（UserChoice 雜湊無效時，系統會退回用這個）
Set-ItemProperty -Path "HKCU:\Software\Classes\.sb3" -Name "(Default)" -Value $progId

# 修正舊版 Scratch（C:\Program Files (x86)\Scratch 3）或「開啟檔案方式」留下、指向不存在 exe 的殘留設定
foreach ($stale in @("HKCU:\Software\Classes\sb3_auto_file\shell\open\command",
                     "HKCU:\Software\Classes\Applications\Scratch 3.exe\shell\open\command")) {
    if (Test-Path $stale) {
        Set-ItemProperty -Path $stale -Name "(Default)" -Value $command
        Write-Host "已修正殘留設定：$stale" -ForegroundColor Yellow
    }
}

# ---- 3. 註冊 Capabilities（讓 Scratch 3 出現在「預設應用程式」清單） ----
$capabilitiesKey = "HKCU:\Software\Scratch3\Capabilities"
New-Item -Path $capabilitiesKey -Force | Out-Null
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationName" -Value "Scratch 3"
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationDescription" -Value "Scratch 3.0 desktop application"
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationIcon" -Value $icon

New-Item -Path "$capabilitiesKey\FileAssociations" -Force | Out-Null
Set-ItemProperty -Path "$capabilitiesKey\FileAssociations" -Name ".sb3" -Value $progId

New-Item -Path "HKCU:\Software\RegisteredApplications" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\RegisteredApplications" -Name "Scratch3" -Value "Software\Scratch3\Capabilities"

# 通知檔案總管關聯已變更，避免它沿用快取的舊設定
Add-Type -Namespace Sb3Link -Name Shell -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);'
[Sb3Link.Shell]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)

Write-Host ""
Write-Host "已完成登錄設定。" -ForegroundColor Green

# ---- 4. 確認預設程式 ----
$userChoice = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.sb3\UserChoice" -ErrorAction SilentlyContinue
if ($userChoice -and $userChoice.ProgId -eq $progId) {
    Write-Host ".sb3 的預設程式已經是 Scratch 3，直接雙擊 .sb3 即可開啟。" -ForegroundColor Green
} else {
    Write-Host "即將開啟「設定 > 應用程式 > 預設應用程式」..." -ForegroundColor Yellow
    Write-Host "請搜尋「Scratch 3」，點進去把 .sb3 設為預設。" -ForegroundColor Cyan
    Start-Sleep -Seconds 1
    Start-Process "ms-settings:defaultapps?registeredAppUser=Scratch3"
}

# 已在執行中的檔案總管會快取舊的開啟指令，SHChangeNotify 不一定能清掉，重新啟動它才保證生效
Write-Host ""
Write-Host "檔案總管可能還記著舊的開啟方式，需要重新啟動檔案總管（桌面和工作列會閃一下，已開的資料夾視窗會關閉）。" -ForegroundColor Yellow
$answer = Read-Host "現在重新啟動檔案總管？(Y/n)"
if ($answer -notmatch '^[nN]') {
    Stop-Process -Name explorer -Force
    Start-Sleep -Seconds 2
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Write-Host "已重新啟動檔案總管。" -ForegroundColor Green
} else {
    Write-Host "請稍後自行登出再登入（或重新開機），雙擊 .sb3 才會生效。" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "按任意鍵結束..." -ForegroundColor DarkGray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
