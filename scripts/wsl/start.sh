#!/usr/bin/env bash
# Sobe o Cadê?: back-end (Docker Compose: PostgreSQL + Mailpit + API) e depois o front (ng serve).
#
# Uso:
#   bash start.sh              # back-end em segundo plano + front em primeiro plano (Ctrl+C para o front)
#   bash start.sh --back-only  # só o back-end
#   bash start.sh --rebuild    # força rebuild da imagem do back-end (use depois de dar git pull)
set -euo pipefail

CADE_DIR="${CADE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
BACK="$CADE_DIR/cade-backend"
FRONT="$CADE_DIR/cade-frontend"
back_only=0; rebuild=0

for a in "$@"; do
  case "$a" in
    --back-only) back_only=1 ;;
    --rebuild) rebuild=1 ;;
    -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
    *) echo "Opção desconhecida: $a"; exit 1 ;;
  esac
done

[ -d "$BACK" ] && [ -d "$FRONT" ] || { echo "Não achei cade-backend/cade-frontend em $CADE_DIR. Rode o setup-wsl.sh antes."; exit 1; }
[ -f "$BACK/.env" ] || { echo "Falta $BACK/.env. Rode o setup-wsl.sh antes."; exit 1; }
grep -qE '^JWT_SECRET=.+' "$BACK/.env" || { echo "JWT_SECRET está vazio em $BACK/.env (a API não sobe sem ele)."; exit 1; }
docker info >/dev/null 2>&1 || { echo "O Docker não está respondendo. Abra o Docker Desktop e tente de novo."; exit 1; }

echo "➜ Subindo o back-end (a 1ª vez baixa imagens e compila o Java: pode levar alguns minutos)"
cd "$BACK"
[ "$rebuild" = 1 ] && docker compose build --no-cache
docker compose up -d --build
cd "$CADE_DIR"

echo -n "➜ Esperando a API ficar saudável"
for i in $(seq 1 120); do
  if curl -fs http://localhost:8080/actuator/health 2>/dev/null | grep -q '"UP"'; then
    echo; echo "✔ API no ar: http://localhost:8080 (Swagger em /swagger-ui.html)"; break
  fi
  echo -n "."; sleep 3
  if [ "$i" = 120 ]; then
    echo; echo "✘ A API não ficou saudável em 6 min. Veja: cd $BACK && docker compose logs app --tail 80"; exit 1
  fi
done
echo "✔ Mailpit (e-mails/códigos de login): http://localhost:8025"

[ "$back_only" = 1 ] && exit 0

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" && nvm use 22 >/dev/null
case "$(command -v node || true)" in
  ""|/mnt/*) echo "✘ Node 22 do WSL não encontrado (rode o setup-wsl.sh)."; exit 1 ;;
esac

echo "➜ Iniciando o front em http://localhost:4200 (Ctrl+C para parar o front; o back-end continua rodando)"
cd "$FRONT" && exec npm start
