@echo off
chcp 65001 >nul
REM ============================================================
REM Тема: Диагностика и аудит клиентского компьютера (часть 2)
REM Автор: Токмин
REM Дата: 01.12.2026
REM
REM Что делает скрипт:
REM  1. собирает сведения о системе (ОС, процессор, память, диск);
REM  2. собирает список установленных программ из реестра;
REM  3. сверяет его с эталонным списком базового офисного ПО
REM     и с перечнем признаков ПО, не относящегося к офисным задачам;
REM  4. формирует отчёт pc_report.txt с рекомендациями.
REM Скрипт не утверждает, что программу нужно удалить:
REM он лишь рекомендует администратору обратить на неё внимание.
REM
REM Примечание: wmic в Windows 11 удалён, поэтому ОС и процессор
REM читаются из реестра, память и диск - через PowerShell.
REM ============================================================

setlocal EnableExtensions EnableDelayedExpansion
title Диагностика и аудит компьютера

REM ---------- Пути к файлам ----------
set "REPORT=%~dp0pc_report.txt"
set "TMPF=%TEMP%\pc_info_tmp.txt"
set "APPS_RAW=%TEMP%\apps_raw.txt"
set "APPS_SORTED=%TEMP%\apps_sorted.txt"
set "APPS=%TEMP%\apps_list.txt"
set "SEP=--------------------------------------------"

REM ---------- Счётчики итога ----------
set "CAT_COUNT=0"
set "REC_COUNT=0"

REM Удаляем остатки прошлых запусков, чтобы данные не смешивались
for %%f in ("%TMPF%" "%APPS_RAW%" "%APPS_SORTED%" "%APPS%" "%REPORT%") do if exist %%f del %%f

echo.
echo Диагностика компьютера запущена. Не закрывайте окно.
echo.

REM ============================================================
REM ЭТАП 1. Сбор сведений о системе
REM Перед каждым блоком переменные очищаются, после - проверяются.
REM ============================================================
echo [1/4] Сбор сведений об операционной системе и процессоре...

REM ---------- Операционная система (реестр) ----------
set "OS_NAME="
set "OS_BUILD="
set "OS_VER="
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v ProductName 2^>nul ^| findstr "ProductName"`) do set "OS_NAME=%%b"
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild 2^>nul ^| findstr "CurrentBuild"`) do set "OS_BUILD=%%b"
REM Версия берётся из команды ver: последнее слово внутри квадратных скобок
for /f "tokens=2 delims=[]" %%a in ('ver') do for %%v in (%%a) do set "OS_VER=%%v"
REM Windows 11 в реестре подписана как Windows 10 - исправляем по номеру сборки
if defined OS_BUILD if defined OS_NAME if !OS_BUILD! GEQ 22000 set "OS_NAME=!OS_NAME:Windows 10=Windows 11!"
if not defined OS_NAME set "OS_NAME=данные получить не удалось"
if not defined OS_VER set "OS_VER=данные получить не удалось"

REM ---------- Процессор (реестр) ----------
set "CPU_NAME="
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\HARDWARE\DESCRIPTION\System\CentralProcessor\0" /v ProcessorNameString 2^>nul ^| findstr "ProcessorNameString"`) do set "CPU_NAME=%%b"
if not defined CPU_NAME set "CPU_NAME=данные получить не удалось"

echo [2/4] Сбор сведений о памяти и диске...

REM ---------- Память и диск C (PowerShell -> временный файл) ----------
REM Деление больших чисел выполняет PowerShell, в переменные попадает
REM готовый результат: память в килобайтах, диск сразу в гигабайтах.
set "RAM_TOTAL_KB="
set "RAM_FREE_KB="
set "DISK_SIZE_GB="
set "DISK_FREE_GB="
powershell -NoProfile -Command "$o=Get-CimInstance Win32_OperatingSystem; $d=New-Object System.IO.DriveInfo 'C'; Set-Content -Path '%TMPF%' -Encoding ASCII -Value ('RAM_TOTAL_KB='+$o.TotalVisibleMemorySize),('RAM_FREE_KB='+$o.FreePhysicalMemory),('DISK_SIZE_GB='+[math]::Floor($d.TotalSize/1073741824)),('DISK_FREE_GB='+[math]::Floor($d.TotalFreeSpace/1073741824))" >nul 2>&1
if exist "%TMPF%" (
    for /f "usebackq tokens=1,* delims==" %%a in ("%TMPF%") do set "%%a=%%b"
)

REM Текстовые значения для отчёта: по умолчанию - сообщение об ошибке
set "RAM_TOTAL_TXT=данные получить не удалось"
set "RAM_FREE_TXT=данные получить не удалось"
set "DISK_SIZE_TXT=данные получить не удалось"
set "DISK_FREE_TXT=данные получить не удалось"
if defined RAM_TOTAL_KB (
    set /a RAM_TOTAL_GB=RAM_TOTAL_KB/1048576
    set "RAM_TOTAL_TXT=!RAM_TOTAL_GB! ГБ"
)
if defined RAM_FREE_KB (
    set /a RAM_FREE_GB=RAM_FREE_KB/1048576
    set "RAM_FREE_TXT=!RAM_FREE_GB! ГБ"
)
if defined DISK_SIZE_GB set "DISK_SIZE_TXT=!DISK_SIZE_GB! ГБ"
if defined DISK_FREE_GB set "DISK_FREE_TXT=!DISK_FREE_GB! ГБ"

REM ============================================================
REM ЭТАП 2. Список установленных программ
REM Две ветки реестра: 64-битные и 32-битные программы.
REM В файл попадают только названия (третья часть строки reg query).
REM ============================================================
echo [3/4] Опрос реестра: список установленных программ (может занять время)...

REM 64-битные программы
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall" /s /v DisplayName 2^>nul ^| findstr /r /c:"DisplayName *REG_"`) do >> "%APPS_RAW%" echo %%b
REM 32-битные программы на 64-битной системе
for /f "usebackq tokens=2*" %%a in (`reg query "HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall" /s /v DisplayName 2^>nul ^| findstr /r /c:"DisplayName *REG_"`) do >> "%APPS_RAW%" echo %%b

REM Сортировка и удаление повторов: одинаковые соседние строки пропускаются
set "APPS_COUNT=0"
if exist "%APPS_RAW%" (
    sort "%APPS_RAW%" /o "%APPS_SORTED%"
    set "PREV="
    for /f "usebackq delims=" %%a in ("%APPS_SORTED%") do (
        set "CUR=%%a"
        if /i not "!CUR!"=="!PREV!" (
            >> "%APPS%" echo %%a
            set "PREV=!CUR!"
            set /a APPS_COUNT+=1
        )
    )
)
REM Пустой файл создаём, чтобы поиск по нему не давал ошибок
if not exist "%APPS%" type nul > "%APPS%"

REM ---------- Тестовые режимы (необязательные файлы рядом со скриптом) ----------
REM test_apps.txt    - строки будут добавлены в список программ;
REM test_exclude.txt - программы с этими словами будут убраны из списка.
set "TEST_MODE="
if exist "%~dp0test_apps.txt" (
    type "%~dp0test_apps.txt" >> "%APPS%"
    set "TEST_MODE=1"
)
if exist "%~dp0test_exclude.txt" (
    findstr /v /i /g:"%~dp0test_exclude.txt" "%APPS%" > "%APPS_SORTED%"
    move /y "%APPS_SORTED%" "%APPS%" >nul
    set "TEST_MODE=1"
)

REM ============================================================
REM ЭТАП 3. Формирование отчёта
REM ============================================================
echo [4/4] Анализ данных и формирование отчёта...
echo.

call :log "============================================"
call :log "       Диагностика и аудит компьютера"
call :log "============================================"
call :log "Дата и время формирования: %date% %time:~0,8%"
call :log ""

REM ---------- Блок: операционная система ----------
call :log "Операционная система"
call :log "%SEP%"
call :log "Название: !OS_NAME!"
call :log "Версия: !OS_VER!"
call :log ""

REM ---------- Блок: процессор ----------
call :log "Процессор"
call :log "%SEP%"
call :log "!CPU_NAME!"
call :log ""

REM ---------- Блок: оперативная память ----------
call :log "Оперативная память"
call :log "%SEP%"
call :log "Всего памяти: !RAM_TOTAL_TXT!"
call :log "Свободно памяти: !RAM_FREE_TXT!"
call :log ""

REM ---------- Блок: диск C ----------
call :log "Диск C"
call :log "%SEP%"
call :log "Размер диска: !DISK_SIZE_TXT!"
call :log "Свободно на диске: !DISK_FREE_TXT!"
call :log ""

REM ---------- Если список программ получить не удалось ----------
if !APPS_COUNT! EQU 0 (
    call :log "Анализ программ"
    call :log "%SEP%"
    call :log "Не удалось получить список установленных программ. Анализ невозможен."
    call :log ""
    goto :summary
)

if defined TEST_MODE (
    call :log "ВНИМАНИЕ: включён тестовый режим, список программ изменён вручную."
    call :log ""
)

REM ---------- Раздел: проверка базового ПО ----------
REM Эталонный набор для офисного рабочего места: офисный пакет, браузер,
REM чтение PDF, архиватор, антивирус. Для каждой категории ищется хотя бы
REM одно название из списка ключевых слов (поиск без учёта регистра).
call :log "Проверка базового ПО для офисной работы"
call :log "%SEP%"
call :check_base "Офисный пакет" "Office,LibreOffice,OpenOffice,МойОфис,WPS" "Не обнаружен офисный пакет. Для работы с документами рекомендуется установить LibreOffice или Microsoft Office."
call :check_base "Браузер" "Chrome,Firefox,Яндекс,Opera,Brave,Edge" "Не обнаружен браузер. Для работы с веб-сервисами рекомендуется установить Chrome, Firefox или Яндекс Браузер."
call :check_base "Чтение PDF" "Acrobat,Foxit,Sumatra,PDF-XChange,Nitro,Okular" "Не обнаружена программа для PDF. Для чтения документов рекомендуется установить Adobe Acrobat Reader или SumatraPDF."
call :check_base "Архиватор" "7-Zip,WinRAR,WinZip,PeaZip,Bandizip" "Не обнаружен архиватор. Для работы с вложениями в почте рекомендуется установить 7-Zip или WinRAR."
call :check_base "Антивирус" "Kaspersky,Касперск,ESET,Dr.Web,Avast,Norton,McAfee,Bitdefender,Malwarebytes,Defender" "Не обнаружен антивирус. Для защиты рабочего места рекомендуется включить Microsoft Defender или установить корпоративный антивирус." "defender"
call :log ""

REM ---------- Раздел: проверка излишнего ПО ----------
REM Программы сверяются с признаками ПО, не относящегося к базовым офисным
REM задачам. Результат - не приказ удалить, а повод проверить необходимость.
call :log "Проверка ПО, не относящегося к базовым офисным задачам"
call :log "%SEP%"
call :check_group "Игровое ПО и игровые платформы" "Steam,Epic,GOG,Origin,Ubisoft,Battle.net,Riot,Rockstar,game,gaming" "Не относится к базовым офисным задачам, рекомендуется проверить необходимость."
call :check_group "Торрент-клиенты и файлообменные программы" "torrent,Vuze" "Создают нагрузку на сеть и могут быть источником нежелательного ПО, рекомендуется проверить."
call :check_group "Мессенджеры личного общения" "Discord,Telegram,WhatsApp,Viber,Skype" "Если мессенджер не входит в корпоративный стандарт, рекомендуется проверить его необходимость."
call :check_group "Инструменты развлечения и оформления" "Wallpaper,OBS_Studio,Soundpad,VLC,AIMP,Winamp,PotPlayer" "Для работы обычно не требуются, рекомендуется проверить необходимость."
call :log ""

call :log "ВАЖНО: перечисленные выше результаты являются рекомендациями к"
call :log "проверке, а не указанием к удалению. Часть программ может быть"
call :log "установлена по согласованию с руководством или нужна для"
call :log "специфических задач. Решение принимает администратор."
call :log ""

:summary
REM ---------- Итог ----------
call :log "Итог проверки"
call :log "%SEP%"
call :log "Проверено категорий: !CAT_COUNT!"
call :log "Выдано рекомендаций: !REC_COUNT!"
call :log "Программ в списке: !APPS_COUNT!"
call :log "Отчёт сохранён: %REPORT%"

REM ---------- Приложение: полный список программ (только в файл отчёта) ----------
>> "%REPORT%" echo.
>> "%REPORT%" echo Приложение. Установленные программы
>> "%REPORT%" echo %SEP%
type "%APPS%" >> "%REPORT%"

REM ---------- Удаление временных файлов ----------
for %%f in ("%TMPF%" "%APPS_RAW%" "%APPS_SORTED%" "%APPS%" "%TEMP%\apps_group.txt" "%TEMP%\apps_group_sorted.txt") do if exist %%f del %%f

echo.
pause
exit /b 0

REM ============================================================
REM Подпрограммы
REM ============================================================

:log
REM Выводит текст на экран и дописывает его в файл отчёта.
REM %~1 - текст без кавычек. Текст сначала кладётся в переменную в кавычках,
REM а выводится через отложенное раскрытие: так символы & | < > в тексте
REM не воспринимаются как команды. echo( всегда печатает пустую строку.
set "LINE=%~1"
echo(!LINE!
>> "%REPORT%" echo(!LINE!
exit /b

:check_base
REM Проверка одной категории базового ПО.
REM %~1 - название категории, %~2 - ключевые слова через запятую,
REM %~3 - текст рекомендации, %~4 - "defender" (доп. проверка Microsoft Defender)
set "FOUND="
set "NOTE="
for %%k in (%~2) do if not defined FOUND (
    set "KW=%%k"
    for /f "usebackq delims=" %%n in (`findstr /i /c:"!KW!" "%APPS%" 2^>nul`) do if not defined FOUND set "FOUND=%%n"
)
REM Microsoft Defender - часть Windows и в списке программ не отображается,
REM поэтому для антивируса дополнительно проверяется служба WinDefend
if not defined FOUND if /i "%~4"=="defender" (
    sc query WinDefend 2>nul | find "RUNNING" >nul
    if not errorlevel 1 (
        set "FOUND=Microsoft Defender"
        set "NOTE= - встроенный компонент Windows, служба запущена"
    )
)
REM Edge есть в любой современной Windows - это не результат настройки рабочего места
if defined FOUND if not defined NOTE if not "!FOUND:Edge=!"=="!FOUND!" set "NOTE= - компонент системы Windows, а не результат настройки"
if defined FOUND (
    call :log "[OK] %~1: найдено - !FOUND!!NOTE!"
) else (
    call :log "[РЕКОМЕНДАЦИЯ] %~3"
    set /a REC_COUNT+=1
)
set /a CAT_COUNT+=1
exit /b

:check_group
REM Проверка одной группы излишнего ПО.
REM %~1 - название группы, %~2 - ключевые слова через запятую
REM (символ _ означает пробел), %~3 - примечание к рекомендации.
set "GM=%TEMP%\apps_group.txt"
set "GS=%TEMP%\apps_group_sorted.txt"
if exist "%GM%" del "%GM%"
if exist "%GS%" del "%GS%"
REM Собираем в один файл все строки, подходящие под любое ключевое слово
for %%k in (%~2) do (
    set "KW=%%k"
    set "KW=!KW:_= !"
    findstr /i /c:"!KW!" "%APPS%" >> "%GM%" 2>nul
)
REM Сортируем и убираем повторы (одна программа могла совпасть с несколькими словами)
set "GCOUNT=0"
if exist "%GM%" (
    sort "%GM%" /o "%GS%"
    set "PREV="
    for /f "usebackq delims=" %%a in ("%GS%") do (
        set "CUR=%%a"
        if /i not "!CUR!"=="!PREV!" (
            set /a GCOUNT+=1
            if !GCOUNT! EQU 1 call :log "[ПРОВЕРИТЬ] %~1:"
            call :log "      - !CUR!"
            set "PREV=!CUR!"
        )
    )
)
if !GCOUNT! EQU 0 (
    call :log "[OK] %~1: не найдено"
) else (
    call :log "      Примечание: %~3"
    set /a REC_COUNT+=1
)
set /a CAT_COUNT+=1
exit /b
