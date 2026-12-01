@echo off
chcp 65001 >nul
REM ============================================================
REM Тема: Диагностика клиентского компьютера
REM Автор: Токмин
REM Дата: 01.12.2026
REM Примечание: утилита wmic в Windows 11 удалена. Название ОС и
REM процессор читаются из реестра, объём памяти и диска - через
REM PowerShell (Get-CimInstance), числа передаются через временный файл.
REM ============================================================

setlocal EnableExtensions
title Диагностика компьютера

REM Файл отчёта лежит рядом с pc_info.bat (%~dp0 = папка этого файла)
set "REPORT=%~dp0pc_report.txt"
set "TMPF=%TEMP%\pc_info_tmp.txt"

echo Идёт сбор сведений о компьютере, подождите...
echo.

REM ---------- Сбор данных об операционной системе (реестр) ----------
set "OS_NAME=неизвестно"
set "OS_BUILD=0"
set "OS_VER=неизвестно"
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v ProductName 2^>nul ^| findstr "ProductName"`) do set "OS_NAME=%%b"
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild 2^>nul ^| findstr "CurrentBuild"`) do set "OS_BUILD=%%b"
REM Версия берётся из команды ver: последнее слово внутри квадратных скобок
for /f "tokens=2 delims=[]" %%a in ('ver') do for %%v in (%%a) do set "OS_VER=%%v"
REM В реестре Windows 11 всё ещё подписана как Windows 10 - исправляем по номеру сборки
if %OS_BUILD% GEQ 22000 set "OS_NAME=%OS_NAME:Windows 10=Windows 11%"

REM ---------- Сбор данных о процессоре (реестр) ----------
set "CPU_NAME=неизвестно"
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\HARDWARE\DESCRIPTION\System\CentralProcessor\0" /v ProcessorNameString 2^>nul ^| findstr "ProcessorNameString"`) do set "CPU_NAME=%%b"

REM ---------- Сбор данных о памяти и диске C (PowerShell -> временный файл) ----------
set "RAM_TOTAL_KB=0"
set "RAM_FREE_KB=0"
set "DISK_SIZE_GB=0"
set "DISK_FREE_GB=0"
if exist "%TMPF%" del "%TMPF%"
powershell -NoProfile -Command "$o=Get-CimInstance Win32_OperatingSystem; $d=New-Object System.IO.DriveInfo 'C'; Set-Content -Path '%TMPF%' -Encoding ASCII -Value ('RAM_TOTAL_KB='+$o.TotalVisibleMemorySize),('RAM_FREE_KB='+$o.FreePhysicalMemory),('DISK_SIZE_GB='+[math]::Floor($d.TotalSize/1073741824)),('DISK_FREE_GB='+[math]::Floor($d.TotalFreeSpace/1073741824))"
if exist "%TMPF%" (
    for /f "usebackq tokens=1,* delims==" %%a in ("%TMPF%") do set "%%a=%%b"
    del "%TMPF%"
)

REM Перевод килобайт в гигабайты: делим на 1048576 (целочисленное деление)
set /a RAM_TOTAL_GB=RAM_TOTAL_KB/1048576
set /a RAM_FREE_GB=RAM_FREE_KB/1048576

REM ---------- Запись отчёта: заголовок (> создаёт файл заново) ----------
> "%REPORT%" echo ============================================
>> "%REPORT%" echo        Диагностика компьютера
>> "%REPORT%" echo ============================================
>> "%REPORT%" echo.

REM ---------- Блок: операционная система ----------
>> "%REPORT%" echo Операционная система
>> "%REPORT%" echo --------------------------------------------
>> "%REPORT%" echo Название: %OS_NAME%
>> "%REPORT%" echo Версия: %OS_VER%
>> "%REPORT%" echo.

REM ---------- Блок: процессор ----------
>> "%REPORT%" echo Процессор
>> "%REPORT%" echo --------------------------------------------
>> "%REPORT%" echo %CPU_NAME%
>> "%REPORT%" echo.

REM ---------- Блок: оперативная память ----------
>> "%REPORT%" echo Оперативная память
>> "%REPORT%" echo --------------------------------------------
>> "%REPORT%" echo Всего памяти: %RAM_TOTAL_GB% ГБ
>> "%REPORT%" echo Свободно памяти: %RAM_FREE_GB% ГБ
>> "%REPORT%" echo.

REM ---------- Блок: диск C ----------
>> "%REPORT%" echo Диск C
>> "%REPORT%" echo --------------------------------------------
>> "%REPORT%" echo Размер диска: %DISK_SIZE_GB% ГБ
>> "%REPORT%" echo Свободно на диске: %DISK_FREE_GB% ГБ
>> "%REPORT%" echo.

REM ---------- Блок: установленные программы (через реестр) ----------
>> "%REPORT%" echo Установленные программы
>> "%REPORT%" echo --------------------------------------------

REM 64-битные программы и программы, установленные для всех пользователей
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall" /s /v DisplayName 2^>nul ^| findstr /r /c:"DisplayName *REG_"`) do >> "%REPORT%" echo %%b

REM 32-битные программы на 64-битной системе
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall" /s /v DisplayName 2^>nul ^| findstr /r /c:"DisplayName *REG_"`) do >> "%REPORT%" echo %%b

REM ---------- Вывод отчёта в окно ----------
echo Просмотр отчёта: Пробел - следующая страница, Q - пропустить.
echo.
type "%REPORT%" | more

echo.
echo Отчёт сохранён: %REPORT%
echo.
pause
