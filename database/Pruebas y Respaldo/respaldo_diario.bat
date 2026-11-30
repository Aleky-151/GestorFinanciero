@echo off

set FECHA=%date:~-4%%date:~3,2%%date:~0,2%
set DIR=C:\proyectoFinanzas\respaldo

expdp financista/financista@localhost:1521/XEPDB1 SCHEMAS=FINANCISTA DIRECTORY=DIR_RESPALDO DUMPFILE=financista_%FECHA%.dmp LOGFILE=expdp_%FECHA%.log REUSE_DUMPFILES=YES FLASHBACK_TIME=SYSTIMESTAMP

if errorlevel 1 (
  echo [%date% %time%] RESPALDO FALLIDO >> "%DIR%\respaldo_errores.log"
  exit /b 1
)

forfiles /p "%DIR%" /m financista_*.dmp /d -7 /c "cmd /c del @path" 2>nul
forfiles /p "%DIR%" /m expdp_*.log /d -7 /c "cmd /c del @path" 2>nul
echo [%date% %time%] Respaldo OK: financista_%FECHA%.dmp >> "%DIR%\respaldo_historial.log"
