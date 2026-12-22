@echo off
title AgroVision + FarmOS (Stack Completo)
echo ============================================================
echo   Iniciando AgroVision + FarmOS + PostgreSQL + IA MobileNetV3
echo ============================================================
echo.

where docker >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Docker Desktop no esta instalado o no esta en el PATH.
    echo Instala Docker Desktop, abrelo y vuelve a ejecutar este archivo.
    pause
    exit /b 1
)

echo [1/2] Levantando contenedores (FarmOS en :8080 y Backend IA en :8000)...
docker compose up -d --build
if %errorlevel% neq 0 (
    echo [ERROR] Asegurate de que Docker Desktop este abierto y corriendo.
    pause
    exit /b 1
)

echo.
echo [2/2] Levantando PWA en http://localhost:5173 ...
echo   - App Web (PWA): http://localhost:5173
echo   - Backend IA:    http://localhost:8000/docs
echo   - Panel FarmOS:  http://localhost:8080
echo.
start http://localhost:5173
node "%~dp0flutter_app\serve_pwa.js"
pause
