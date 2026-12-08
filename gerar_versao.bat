@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Gerar versao - DS Connect
echo ============================================
echo   DS Connect - gerar versao
echo ============================================
echo.
rem Uso: gerar_versao.bat [versao]   (padrao = data de hoje)
rem Gera a imagem Docker dsconnect:<versao> (e dsconnect:latest) a partir de docker\Dockerfile.
rem Opcional: salva a imagem em tmp\versoes\dsconnect-<versao>.tar para levar ao servidor.

where docker >nul 2>nul || (echo Docker nao encontrado. Instale o Docker Desktop. & goto erro)
docker info >nul 2>nul || (echo O Docker Desktop nao esta rodando. Abra ele e tente de novo. & goto erro)

for /f "usebackq delims=" %%d in (`powershell -NoProfile -Command "Get-Date -Format yyyy.MM.dd"`) do set "PADRAO=%%d"
set "VERSAO=%~1"
if not defined VERSAO set /p "VERSAO=Numero da versao [%PADRAO%]: "
if not defined VERSAO set "VERSAO=%PADRAO%"
echo(%VERSAO%| findstr /R /X "[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*" >nul || (echo Versao invalida: "%VERSAO%". Use o formato 1.2.3 & goto erro)

echo.
echo [1/2] docker build dsconnect:%VERSAO% (demora na primeira vez)...
docker build -t dsconnect:%VERSAO% -t dsconnect:latest -f docker\Dockerfile .
if errorlevel 1 goto erro

echo.
set "SALVAR="
set /p "SALVAR=[2/2] Salvar a imagem em arquivo .tar? (s/N): "
if /I not "%SALVAR%"=="s" goto resumo
if not exist "tmp\versoes" mkdir "tmp\versoes"
docker save -o "tmp\versoes\dsconnect-%VERSAO%.tar" dsconnect:%VERSAO%
if errorlevel 1 goto erro
echo   Arquivo:  %CD%\tmp\versoes\dsconnect-%VERSAO%.tar
echo   No servidor:  docker load -i dsconnect-%VERSAO%.tar

:resumo
echo.
echo   Imagem:  dsconnect:%VERSAO%  (tambem marcada como dsconnect:latest)
goto fim

:fim
echo.
echo ============================================
echo   PRONTO
echo ============================================
pause
exit /b 0

:erro
echo.
echo ********************************************
echo   FALHOU - versao NAO gerada (veja acima)
echo ********************************************
pause
exit /b 1
