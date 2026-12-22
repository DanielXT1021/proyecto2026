@echo off
title AgroVision PWA Server (Puerto 5173)
echo Iniciando AgroVision PWA en http://localhost:5173 ...
start http://localhost:5173
node "%~dp0flutter_app\serve_pwa.js"
pause
