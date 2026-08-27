# sb3link

## 說明

Scratch 官方不再提供獨立離線版本，只提供 App Store 安裝，安裝完畢後卻無法讓 sb3 檔案雙擊開啟

本 script 會偵測 scratch3 安裝位置，並補足官方遺漏的註冊表，讓使用者可以自行做關聯

## 注意

如果 app 更新版本，會失去關聯，必須重新執行一次即可

## 使用方法

### 方法 1 (使用 exe)

請下載 [sb3link.exe](https://github.com/AlexW867/sb3link/releases/latest/download/sb3link.exe) 直接執行(不需系統管理權限)

### 方法 2 (使用 powershell)

請下載 [sb3link.ps1](https://raw.githubusercontent.com/AlexW867/sb3link/refs/heads/main/sb3link.ps1) 使用 powershell 執行此檔按(不需系統管理權限)

### 執行完後

執行完畢會自動開啟 設定 / 應用程式 / 預設應用程式

兩種方法完成設定(任選一種)

* 在預設應用程式視窗 找到 "輸入檔案類型或連結類型" 輸入 .sb3 然後點擊"選擇預設" 選擇 Scratch 3 即可
* 在預設應用程式視窗 找到 下方 Scratch 3 點選 ">" 箭頭，點擊"選擇預設" 選擇 Scratch 3 即可