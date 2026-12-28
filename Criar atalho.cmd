@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0recursos\Criar-Atalho.ps1"
if errorlevel 1 (echo Nao consegui criar o atalho.) else (echo Atalho criado na area de trabalho.)
timeout /t 4 >nul
