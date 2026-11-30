@echo off
title SimRELAY DEMO1
rem Runs every DEMO1 preset that is not stored yet (MATLAB R2024b, 2 workers). Usage: "Jalankan DEMO.bat" or "Jalankan DEMO.bat --workers 1"
cd /d "%~dp0"
set OPENBLAS_NUM_THREADS=1
set PY=python
if exist "%~dp0.venv\Scripts\python.exe" set PY="%~dp0.venv\Scripts\python.exe"
%PY% demo_run.py %*
pause
