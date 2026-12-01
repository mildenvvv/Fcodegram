@echo off
chcp 65001 >nul
set "TARGET=%~dp0Fcodegram.exe"
set "SHORTCUT=%USERPROFILE%\Desktop\Fcodegram.lnk"
powershell -NoProfile -Command "$ws = New-Object -ComObject WScript.Shell; $sc = $ws.CreateShortcut('%SHORTCUT%'); $sc.TargetPath = '%TARGET%'; $sc.WorkingDirectory = '%~dp0'; $sc.Description = 'Fcodegram Desktop'; $sc.Save()"
echo Ярлык Fcodegram.lnk создан на Рабочем столе!
timeout /t 2 >nul
