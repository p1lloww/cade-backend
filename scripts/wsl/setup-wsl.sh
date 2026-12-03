#!/usr/bin/env bash
# Prepara o ambiente do Cadê? (back-end + front-end) dentro do WSL (Ubuntu/Debian).
# Seguro para rodar de novo: não sobrescreve o .env nem apaga nada.
#
# Uso:
#   bash setup-wsl.sh                              # pergunta o e-mail do administrador
#   bash setup-wsl.sh --admin seu.nome@ucsal.edu.br
#   CADE_DIR=~/projetos/cade bash setup-wsl.sh     # muda a pasta de instalação (padrão: ~/cade)
set -euo pipefail

CADE_DIR="${CADE_DIR:-$HOME/cade}"
CADE_ORG="${CADE_ORG:-p1lloww}"
NODE_MAJOR=22
NVM_VERSION="v0.40.3"
ADMIN_EMAIL="${ADMIN_EMAIL:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --admin) ADMIN_EMAIL="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Opção desconhecida: $1"; exit 1 ;;
  esac
done

ok()   { printf '\033[32m✔\033[0m %s\n' "$*"; }
info() { printf '\033[34m➜\033[0m %s\n' "$*"; }
warn() { printf '\033[33m!\033[0m %s\n' "$*"; }
die()  { printf '\033[31m✘ %s\033[0m\n' "$*" >&2; exit 1; }

# --- 0. Local de instalação -------------------------------------------------------------------
case "$CADE_DIR" in
  /mnt/*) die "Não instale em $CADE_DIR (disco do Windows): fica lento e quebra permissões. Use uma pasta dentro do WSL, como ~/cade." ;;
esac
grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null || warn "Isto não parece ser o WSL. Vou continuar, mas o guia foi pensado para WSL2."

# --- 1. Pacotes básicos -----------------------------------------------------------------------
need=()
for c in git curl openssl; do command -v "$c" >/dev/null 2>&1 || need+=("$c"); done
if [ ${#need[@]} -gt 0 ]; then
  info "Instalando pacotes que faltam: ${need[*]} (pede a senha do sudo)"
  sudo apt-get update -y
  sudo apt-get install -y "${need[@]}" ca-certificates
fi
ok "git, curl e openssl disponíveis"

# --- 2. Docker --------------------------------------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  die "Docker não encontrado no WSL. Instale o Docker Desktop no Windows e ative Settings > Resources > WSL integration para esta distro (veja o GUIA-EXECUCAO.md)."
fi
if ! docker info >/dev/null 2>&1; then
  die "O comando 'docker' existe, mas o daemon não responde. Abra o Docker Desktop (ou, sem ele, rode 'sudo service docker start') e tente de novo. Se der 'permission denied': sudo usermod -aG docker \$USER e reabra o terminal."
fi
docker compose version >/dev/null 2>&1 || die "O plugin 'docker compose' não está disponível."
ok "Docker pronto: $(docker version --format '{{.Server.Version}}' 2>/dev/null) / $(docker compose version --short 2>/dev/null)"

# --- 3. Node 22 via nvm (o front exige Node >= 22) --------------------------------------------
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  info "Instalando o nvm $NVM_VERSION"
  curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | PROFILE=/dev/null bash
  # shellcheck disable=SC2016
  if ! grep -q 'NVM_DIR' "$HOME/.bashrc" 2>/dev/null; then
    {
      echo ''
      echo '# nvm (adicionado pelo setup do Cadê?)'
      echo 'export NVM_DIR="$HOME/.nvm"'
      echo '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"'
    } >> "$HOME/.bashrc"
  fi
fi
# shellcheck disable=SC1091
. "$NVM_DIR/nvm.sh"
if ! nvm ls "$NODE_MAJOR" >/dev/null 2>&1; then
  info "Instalando o Node $NODE_MAJOR"
  nvm install "$NODE_MAJOR"
fi
nvm alias default "$NODE_MAJOR" >/dev/null
nvm use "$NODE_MAJOR" >/dev/null
case "$(command -v node)" in
  /mnt/*) die "O 'node' em uso é o do Windows ($(command -v node)). Reabra o terminal do WSL e rode de novo." ;;
esac
ok "Node $(node -v) / npm $(npm -v) (de $NVM_DIR)"

# --- 4. Clonar ou atualizar os repositórios ---------------------------------------------------
mkdir -p "$CADE_DIR"
for repo in cade-backend cade-frontend; do
  dir="$CADE_DIR/$repo"
  if [ -d "$dir/.git" ]; then
    info "Atualizando $repo"
    git -C "$dir" pull --ff-only || warn "Não consegui atualizar $repo (você tem mudanças locais?). Sigo com o que está aí."
  else
    info "Clonando $repo"
    git clone "https://github.com/$CADE_ORG/$repo.git" "$dir"
  fi
done
ok "Repositórios em $CADE_DIR"

# --- 5. .env do back-end ----------------------------------------------------------------------
ENV_FILE="$CADE_DIR/cade-backend/.env"

# Define KEY=valor: troca a linha existente (ou a comentada "# KEY=") e, se não houver, acrescenta no fim.
set_env() {
  local key="$1" value="$2"
  if grep -qE "^${key}=" "$ENV_FILE"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "$ENV_FILE"
  elif grep -qE "^# ?${key}=" "$ENV_FILE"; then
    sed -i "0,/^# \?${key}=.*/s||${key}=${value}|" "$ENV_FILE"
  else
    printf '%s=%s\n' "$key" "$value" >> "$ENV_FILE"
  fi
}

if [ ! -f "$ENV_FILE" ]; then
  cp "$CADE_DIR/cade-backend/.env.example" "$ENV_FILE"
  ok "Criado $ENV_FILE a partir do .env.example"
fi

if ! grep -qE '^JWT_SECRET=.+' "$ENV_FILE"; then
  set_env JWT_SECRET "$(openssl rand -base64 48 | tr -d '\n')"
  ok "JWT_SECRET gerado (só existe na sua máquina)"
else
  ok "JWT_SECRET já estava preenchido"
fi

if [ -z "$ADMIN_EMAIL" ] && ! grep -qE '^ADMIN_EMAIL=.+' "$ENV_FILE"; then
  if [ -t 0 ]; then
    read -r -p "E-mail do administrador (@ucsal.edu.br; o código de login chega no Mailpit, então pode ser fictício) [Enter = pular]: " ADMIN_EMAIL
  fi
fi
if [ -n "$ADMIN_EMAIL" ]; then
  case "$ADMIN_EMAIL" in
    *@ucsal.edu.br) set_env ADMIN_EMAIL "$ADMIN_EMAIL"; ok "ADMIN_EMAIL = $ADMIN_EMAIL" ;;
    *) die "O administrador precisa ser um e-mail @ucsal.edu.br." ;;
  esac
elif ! grep -qE '^ADMIN_EMAIL=.+' "$ENV_FILE"; then
  warn "Sem ADMIN_EMAIL: ninguém entrará como administrador. Edite $ENV_FILE depois, se precisar."
fi

# --- 6. Dependências do front -----------------------------------------------------------------
info "Instalando as dependências do front (npm ci)"
( cd "$CADE_DIR/cade-frontend" && npm ci --no-audit --no-fund )
ok "Dependências do front instaladas"

# --- 7. Copiar start/stop para a pasta de instalação ------------------------------------------
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for s in start.sh stop.sh; do
  [ -f "$here/$s" ] && install -m 0755 "$here/$s" "$CADE_DIR/$s"
done

cat <<EOF

$(printf '\033[32m')Ambiente pronto!$(printf '\033[0m')

  Para subir tudo:   bash $CADE_DIR/start.sh
  Para parar:        bash $CADE_DIR/stop.sh        (use --reset para apagar o banco)

  Front:    http://localhost:4200
  API:      http://localhost:8080/swagger-ui.html
  E-mails:  http://localhost:8025   (o código de login aparece aqui)
EOF
