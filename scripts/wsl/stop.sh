#!/usr/bin/env bash
# Para o Cadê?: derruba os contêineres do back-end e qualquer 'ng serve' que tenha ficado vivo.
#
# Uso:
#   bash stop.sh           # para tudo, mantém o banco e as fotos
#   bash stop.sh --reset   # para tudo e APAGA o banco e as fotos (docker compose down -v)
set -euo pipefail

CADE_DIR="${CADE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
flag=""
[ "${1:-}" = "--reset" ] && flag="-v"

pkill -f "ng serve" 2>/dev/null && echo "✔ Front parado" || true
( cd "$CADE_DIR/cade-backend" && docker compose down $flag )
[ -n "$flag" ] && echo "✔ Banco e fotos apagados: a próxima subida começa do zero" || echo "✔ Back-end parado (dados mantidos)"
