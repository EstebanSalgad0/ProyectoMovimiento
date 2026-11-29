# Levanta Proyecto Movimiento con Docker (Windows).
#
#   .\levantar.ps1            compila (si hace falta) y levanta app + servidor
#   .\levantar.ps1 -Pruebas   corre las pruebas de la app y del servidor
#   .\levantar.ps1 -Apagar    detiene todo
#   .\levantar.ps1 -Validar [--demo | --modelo lite | --codigos]
#                             mide el modelo con los videos de validacion/
#
# Si PowerShell no permite ejecutar scripts:
#   powershell -ExecutionPolicy Bypass -File .\levantar.ps1

param([switch]$Pruebas, [switch]$Apagar, [switch]$Validar,
      [Parameter(ValueFromRemainingArguments = $true)][string[]]$Opciones)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

try { docker info --format '{{.ServerVersion}}' | Out-Null } catch {}
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Docker no está corriendo. Abre Docker Desktop y vuelve a intentarlo.' -ForegroundColor Red
    exit 1
}

if ($Apagar) { docker compose down; exit $LASTEXITCODE }

if ($Validar) {
    docker compose --profile validacion build validacion
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    docker compose --profile validacion run --rm validacion @Opciones
    exit $LASTEXITCODE
}

if ($Pruebas) {
    docker compose --profile pruebas build web servidor pruebas-app pruebas-servidor e2e
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "`n== Pruebas de la app ==" -ForegroundColor Cyan
    docker compose --profile pruebas run --rm pruebas-app
    $app = $LASTEXITCODE
    Write-Host "`n== Pruebas del servidor ==" -ForegroundColor Cyan
    docker compose --profile pruebas run --rm pruebas-servidor
    $servidor = $LASTEXITCODE
    Write-Host "`n== Pruebas de punta a punta (Chromium + cámara simulada) ==" -ForegroundColor Cyan
    docker compose --profile pruebas run --rm e2e
    $e2e = $LASTEXITCODE
    if ($app -eq 0 -and $servidor -eq 0 -and $e2e -eq 0) { Write-Host "`nTodo bien." -ForegroundColor Green; exit 0 }
    Write-Host "`nFallaron pruebas (app: $app, servidor: $servidor, punta a punta: $e2e). Capturas en e2e
esultados." -ForegroundColor Red
    exit 1
}

# IP de la red Wi-Fi/cable: la interfaz activa con puerta de enlace.
$ip = (Get-NetIPConfiguration |
        Where-Object { $_.IPv4DefaultGateway -ne $null -and $_.NetAdapter.Status -eq 'Up' } |
        Select-Object -First 1).IPv4Address.IPAddress
if (-not $ip) { $ip = '127.0.0.1' }

# .env: se conserva lo que haya y se actualiza la IP.
# @(...) asegura una lista aunque quede una sola línea (si no, += la concatena).
$lineas = @()
if (Test-Path .env) { $lineas = @(Get-Content .env | Where-Object { $_ -notmatch '^IP_LAN=' }) }
elseif (Test-Path .env.example) { $lineas = @(Get-Content .env.example | Where-Object { $_ -notmatch '^IP_LAN=' }) }
$lineas += "IP_LAN=$ip"
Set-Content -Path .env -Value $lineas -Encoding utf8

$puerto = (Get-Content .env | Where-Object { $_ -match '^PUERTO_HTTPS=' }) -replace 'PUERTO_HTTPS=', ''
if (-not $puerto) { $puerto = '8443' }

docker compose up -d --build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ''
Write-Host 'Proyecto Movimiento está corriendo:' -ForegroundColor Green
Write-Host "  En este computador:  https://localhost:$puerto"
Write-Host "  Desde el celular:    https://${ip}:$puerto   (misma red Wi-Fi)"
Write-Host '  API Python:          http://localhost:8000/docs'
Write-Host ''
Write-Host 'La primera vez el navegador avisa que la conexión no es privada: toca'
Write-Host '"Configuración avanzada" → "Continuar". Es el certificado local de Caddy.'
Write-Host 'Para apagar: .\levantar.ps1 -Apagar'
