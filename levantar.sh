#!/usr/bin/env sh
# Levanta Proyecto Movimiento con Docker (macOS / Linux).
#
#   ./levantar.sh            compila (si hace falta) y levanta app + servidor
#   ./levantar.sh pruebas    corre las pruebas de la app y del servidor
#   ./levantar.sh apagar     detiene todo
#   ./levantar.sh validar [--demo | --modelo lite | --codigos]
#                            mide el modelo con los videos de validacion/
set -e
cd "$(dirname "$0")"

if ! docker info >/dev/null 2>&1; then
  echo "Docker no está corriendo. Ábrelo y vuelve a intentarlo." >&2
  exit 1
fi

case "${1:-}" in
  apagar) exec docker compose down ;;
  validar)
    shift
    docker compose --profile validacion build validacion
    exec docker compose --profile validacion run --rm validacion "$@" ;;
  pruebas)
    docker compose --profile pruebas build pruebas-app pruebas-servidor
    echo "\n== Pruebas de la app =="
    app=0; docker compose --profile pruebas run --rm pruebas-app || app=$?
    echo "\n== Pruebas del servidor =="
    servidor=0; docker compose --profile pruebas run --rm pruebas-servidor || servidor=$?
    if [ "$app" -eq 0 ] && [ "$servidor" -eq 0 ]; then echo "\nTodo bien."; exit 0; fi
    echo "\nFallaron pruebas (app: $app, servidor: $servidor)." >&2
    exit 1 ;;
esac

# IP de la red local.
ip=""
if command -v ipconfig >/dev/null 2>&1; then ip=$(ipconfig getifaddr en0 2>/dev/null || true); fi
if [ -z "$ip" ] && command -v hostname >/dev/null 2>&1; then ip=$(hostname -I 2>/dev/null | awk '{print $1}'); fi
[ -z "$ip" ] && ip=127.0.0.1

if [ -f .env ]; then grep -v '^IP_LAN=' .env > .env.tmp || true
elif [ -f .env.example ]; then grep -v '^IP_LAN=' .env.example > .env.tmp || true
else : > .env.tmp; fi
echo "IP_LAN=$ip" >> .env.tmp
mv .env.tmp .env

puerto=$(grep '^PUERTO_HTTPS=' .env | cut -d= -f2)
[ -z "$puerto" ] && puerto=8443

docker compose up -d --build

echo ""
echo "Proyecto Movimiento está corriendo:"
echo "  En este computador:  https://localhost:$puerto"
echo "  Desde el celular:    https://$ip:$puerto   (misma red Wi-Fi)"
echo "  API Python:          http://localhost:8000/docs"
echo ""
echo "La primera vez el navegador avisa que la conexión no es privada: elige"
echo "\"Configuración avanzada\" → \"Continuar\". Es el certificado local de Caddy."
echo "Para apagar: ./levantar.sh apagar"
