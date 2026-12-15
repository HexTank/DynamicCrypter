@echo off
setlocal enabledelayedexpansion

:: Configuration
set "TARGET_DIR=Include"

:: Generate clean YYYYMMDD_HHMMSS timestamp via PowerShell
for /f "tokens=*" %%a in ('powershell -Command "Get-Date -Format 'yyyyMMdd_HHmmss'"') do set "TIMESTAMP=%%a"

echo Executing Open Code Review via Local LM Studio configuration...
echo Targets detected: Folder "%TARGET_DIR%"
echo Direct local link stream active...
echo -----------------------------------------------------------------

:: Run code review with the stored wizard credentials.
::
:: Write the report as UTF-8 and decode child output as UTF-8.
::
::  1. Tee-Object writes UTF-16LE under Windows PowerShell, which GitHub cannot
::     render. A StreamWriter with UTF8Encoding(false) writes UTF-8 instead while
::     keeping the live console echo.
::
::  2. PowerShell decodes a native command's stdout with
::     [Console]::OutputEncoding, which is the OEM code page in an ordinary
::     console. ocr writes UTF-8, so set the encoding before ocr runs to keep
::     the written file and the console echo free of mojibake.
powershell -NoProfile -Command "& { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false); $path = Join-Path (Get-Location) 'review_report_%TIMESTAMP%.md'; $sw = New-Object System.IO.StreamWriter($path, $false, (New-Object System.Text.UTF8Encoding($false))); try { ocr scan --path '%TARGET_DIR%' --concurrency 1 2>&1 | ForEach-Object { $l = $_.ToString(); Write-Host $l; $sw.WriteLine($l) } } finally { $sw.Dispose() } }"

echo -----------------------------------------------------------------
echo Code review pipeline run complete.
pause
