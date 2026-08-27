<#
.SYNOPSIS
  自動偵測 Microsoft Store 版 Scratch 3 (ScratchFoundation.ScratchDesktop) 的安裝位置，
  並設定 .sb3 檔案的開啟關聯。

.DESCRIPTION
  這個 Store 版 App 是用 Desktop Bridge (MSIX) 封裝的一般 Electron 程式，
  安裝時完全沒有向系統宣告 .sb3 的 FileTypeAssociation，
  因此「開啟檔案的方式」清單裡找不到它。
  本腳本會：
    1. 透過 Get-AppxPackage 找到套件安裝路徑
    2. 定位內部的 "Scratch 3.exe"
    3. 在目前使用者 (HKCU) 底下註冊一個 ProgId，並讓 .sb3 認得這個 ProgId
    4. 自動跳出「開啟檔案的方式」視窗，讓你手動選一次、
       勾選「一律使用此應用程式開啟 .sb3 檔案」

  最後這一步是必要的：Windows 10/11 對「預設應用程式」有雜湊保護機制 (UserChoice Hash)，
  無法純粹用腳本/登錄檔直接覆寫，只能透過系統對話框讓使用者親自確認一次。
  之後雙擊 .sb3 就會固定用 Scratch 3 開啟。

.NOTES
  不需要系統管理員權限也能執行（全部寫在 HKCU，屬於目前使用者範圍）。
  但如果你之前是用系統管理員權限的 PowerShell 讀取過 WindowsApps 資料夾，
  用同一個視窗執行也沒問題。
#>

$ErrorActionPreference = "Stop"

Write-Host "正在尋找 Scratch Desktop 套件..." -ForegroundColor Cyan

$package = Get-AppxPackage -Name "ScratchFoundation.ScratchDesktop" -ErrorAction SilentlyContinue

if (-not $package) {
    Write-Host "找不到已安裝的 Scratch Desktop 套件，請確認已從 Microsoft Store 安裝。" -ForegroundColor Red
    exit 1
}

$exePath = Join-Path $package.InstallLocation "app\Scratch 3.exe"

if (-not (Test-Path $exePath)) {
    Write-Host "找不到執行檔：$exePath" -ForegroundColor Red
    Write-Host "套件版本可能更新過導致內部結構改變，請手動確認安裝路徑。" -ForegroundColor Yellow
    exit 1
}

Write-Host "找到執行檔：$exePath" -ForegroundColor Green

$progId = "Scratch3.sb3"

# 建立 ProgId，描述這個檔案類型
New-Item -Path "HKCU:\Software\Classes\$progId" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId" -Name "(Default)" -Value "Scratch 3 Project"

New-Item -Path "HKCU:\Software\Classes\$progId\DefaultIcon" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId\DefaultIcon" -Name "(Default)" -Value "`"$exePath`",0"

New-Item -Path "HKCU:\Software\Classes\$progId\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\$progId\shell\open\command" -Name "(Default)" -Value "`"$exePath`" `"%1`""

# 讓 .sb3 知道有這個 ProgId 可以選（會出現在「開啟檔案的方式」清單中）
New-Item -Path "HKCU:\Software\Classes\.sb3\OpenWithProgids" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Classes\.sb3\OpenWithProgids" -Name $progId -Value ([byte[]]@())

# 讓 Scratch 3 以「App」身分出現在「設定 > 應用程式 > 預設應用程式」清單中
# (單純的副檔名關聯不會讓 App 本身出現在清單，必須額外註冊 Capabilities)

$capabilitiesKey = "HKCU:\Software\Scratch3\Capabilities"

New-Item -Path $capabilitiesKey -Force | Out-Null
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationName" -Value "Scratch 3"
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationDescription" -Value "Scratch 3.0 desktop application"
Set-ItemProperty -Path $capabilitiesKey -Name "ApplicationIcon" -Value "`"$exePath`",0"

New-Item -Path "$capabilitiesKey\FileAssociations" -Force | Out-Null
Set-ItemProperty -Path "$capabilitiesKey\FileAssociations" -Name ".sb3" -Value $progId

New-Item -Path "HKCU:\Software\RegisteredApplications" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\RegisteredApplications" -Name "Scratch3" -Value "Software\Scratch3\Capabilities"

Write-Host ""
Write-Host "已完成完整登錄設定。" -ForegroundColor Green
Write-Host "即將自動開啟「設定 > 應用程式 > 預設應用程式」頁面..." -ForegroundColor Yellow
Write-Host "請在裡面搜尋「Scratch」，點進去把 .sb3 設為預設。" -ForegroundColor Cyan
Write-Host "或是關閉這些視窗 直接對 .sb3 檔案點兩下 選一率使用 Scratch 開啟即可" -ForegroundColor DarkGray

Start-Sleep -Seconds 1

Start-Process "ms-settings:defaultapps"

Write-Host ""
Write-Host "按任意鍵結束..." -ForegroundColor DarkGray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")