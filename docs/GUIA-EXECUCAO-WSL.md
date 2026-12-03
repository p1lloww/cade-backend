# Cadê? — Guia para rodar o projeto no WSL

Sistema de achados e perdidos da UCSal. São dois repositórios:

| Parte | Repositório | Tecnologia | Porta |
|---|---|---|---|
| Back-end | https://github.com/p1lloww/cade-backend | Java 25 + Spring Boot 4.1, PostgreSQL 17 | 8080 |
| Front-end | https://github.com/p1lloww/cade-frontend | Angular 22 + PrimeNG 22 (precisa de Node 22+) | 4200 |
| E-mails de teste | Mailpit (sobe junto com o back-end) | — | 8025 |

O back-end roda **inteiro no Docker** (banco, Mailpit e API), então você **não precisa instalar Java**. O front roda com Node 22 instalado pelo `nvm`.

---

## Caminho rápido (3 comandos)

Pré-requisito: WSL2 com Ubuntu e Docker funcionando dentro dele (veja a seção 1 se ainda não tiver).

No terminal do **Ubuntu (WSL)** (os scripts ficam em `scripts/wsl/` deste repositório):

```bash
mkdir -p ~/cade && cd ~/cade && git clone https://github.com/p1lloww/cade-backend.git
bash cade-backend/scripts/wsl/setup-wsl.sh --admin seu.nome@ucsal.edu.br   # 1x: instala Node 22, clona o front em ~/cade, gera o .env, npm ci
bash ~/cade/start.sh                              # sobe back-end (Docker) e depois o front
# Abra http://localhost:4200 no navegador do Windows
```

Para parar: `Ctrl+C` (para o front) e `bash ~/cade/stop.sh` (derruba o back-end).

> O e-mail do administrador precisa terminar em `@ucsal.edu.br`, mas **pode ser fictício**: o código de login nunca sai da sua máquina, ele aparece no Mailpit (http://localhost:8025).

---

## Passo a passo manual

### 1. Pré-requisitos (uma vez, no Windows)

1. **WSL2 com Ubuntu**. No PowerShell (como administrador): `wsl --install -d Ubuntu`, reinicie se pedir e crie seu usuário Linux.
   Confira com `wsl -l -v` (a coluna VERSION deve ser `2`).
2. **Docker** acessível de dentro do WSL, de um destes jeitos:
   - **Docker Desktop** (mais fácil): instale, abra e ative *Settings → Resources → WSL integration → Ubuntu*.
   - **Docker Engine direto no Ubuntu**: https://docs.docker.com/engine/install/ubuntu/ e depois `sudo usermod -aG docker $USER` (reabra o terminal).
   Teste no Ubuntu: `docker run --rm hello-world` e `docker compose version`.
3. Pelo menos ~4 GB de RAM livres e ~5 GB de disco (imagens do Docker + `node_modules`).

### 2. Clonar os repositórios (dentro do WSL!)

Use o disco do Linux (`~`), **nunca** `/mnt/c/...`: é muito mais rápido e evita problemas de permissão e fim de linha.

```bash
mkdir -p ~/cade && cd ~/cade
git clone https://github.com/p1lloww/cade-backend.git
git clone https://github.com/p1lloww/cade-frontend.git
```

### 3. Back-end

```bash
cd ~/cade/cade-backend
cp .env.example .env
```

Edite o `.env` (`nano .env`) e preencha:

```ini
JWT_SECRET=<saída de: openssl rand -base64 48>   # OBRIGATÓRIO: sem isso a API não sobe
ADMIN_EMAIL=seu.nome@ucsal.edu.br                # cria o administrador na subida
```

Suba tudo (a primeira vez demora, pois baixa imagens e compila o Java):

```bash
docker compose up -d --build
docker compose ps                       # postgres (healthy), mailpit, app: Up
curl http://localhost:8080/actuator/health   # {"status":"UP"}
```

| O quê | URL |
|---|---|
| API | http://localhost:8080 |
| Swagger (documentação/teste da API) | http://localhost:8080/swagger-ui.html |
| Mailpit (e-mails e códigos de login) | http://localhost:8025 |

### 4. Front-end

```bash
# Node 22 via nvm (uma vez)
curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
source ~/.bashrc
nvm install 22 && nvm use 22
node -v    # v22.x  | e `which node` deve ser ~/.nvm/..., NÃO /mnt/c/...

cd ~/cade/cade-frontend
npm ci
npm start       # http://localhost:4200
```

O front chama sempre `/api`; o `ng serve` repassa para `http://localhost:8080` (arquivo `proxy.conf.json`). Não precisa configurar CORS nem URL.

### 5. Entrar no sistema

O login **não tem senha**:

1. Em http://localhost:4200, informe um e-mail `@ucsal.edu.br` (o `ADMIN_EMAIL` entra como administrador; qualquer outro vira estudante).
2. Abra o **Mailpit** (http://localhost:8025) e copie o **código de 6 dígitos**.
3. Cole o código no front. Ele vale 10 min, é de uso único, e há 1 envio por minuto.

Perfis: **estudante** (registra perdas), **funcionário** (cadastra objetos, convoca, entrega no balcão) e **administrador** (também acessa a área do funcionário, histórico e desbloqueios).

---

## Modo demonstração (opcional)

Cria contas fictícias, login direto sem código e dados de exemplo (objetos, perdas e sugestões prontas). **Nunca use em ambiente real.**

```bash
cd ~/cade/cade-backend
echo "SPRING_PROFILES_ACTIVE=demo" >> .env
docker compose down -v && docker compose up -d --build   # banco do zero
```

Contas: `estudante.demo@ucsal.edu.br`, `funcionario.demo@ucsal.edu.br`, `admin.demo@ucsal.edu.br`.
O front **não** tem tela para esse login: use o Swagger (`POST /demo/login` com `{"role":"STAFF"}`), copie o `accessToken` e clique em **Authorize**. O roteiro completo está em `cade-backend/demo/README.md`.
Para desligar, apague a linha do `.env` e suba de novo.

---

## Comandos do dia a dia

```bash
# subir / parar (scripts deste kit, ficam em ~/cade)
bash ~/cade/start.sh                # back-end + front
bash ~/cade/start.sh --back-only    # só o back-end
bash ~/cade/start.sh --rebuild      # rebuild sem cache da imagem do back-end
bash ~/cade/stop.sh                 # para tudo (mantém os dados)
bash ~/cade/stop.sh --reset         # para tudo e APAGA banco e fotos

# logs e estado
cd ~/cade/cade-backend
docker compose ps
docker compose logs -f app
docker compose logs postgres --tail 50

# atualizar o código
git -C ~/cade/cade-backend pull && git -C ~/cade/cade-frontend pull
bash ~/cade/start.sh --rebuild
(cd ~/cade/cade-frontend && npm ci)     # se o package-lock.json mudou

# testes
cd ~/cade/cade-frontend && npm test     # Vitest
# Back-end (precisa de JDK 25 + Docker): cd ~/cade/cade-backend && ./mvnw verify
```

## Problemas comuns

| Sintoma | Causa / solução |
|---|---|
| API não sobe, log com `Could not resolve placeholder 'JWT_SECRET'` | `JWT_SECRET` vazio no `.env`. Gere com `openssl rand -base64 48` e recrie: `docker compose up -d`. |
| `docker: command not found` ou `Cannot connect to the Docker daemon` no WSL | Abra o Docker Desktop e ligue *WSL integration* para o Ubuntu; ou `sudo service docker start` se usa Docker Engine. |
| `permission denied ... docker.sock` | `sudo usermod -aG docker $USER`, feche e reabra o terminal do WSL. |
| `Bind for 0.0.0.0:5432 (ou 8080/8025) failed: port is already allocated` | Outro programa usa a porta (ex.: PostgreSQL local). Pare-o, ou veja quem usa: `sudo ss -ltnp \| grep 5432`. |
| Erro de banco estranho após `git pull` (ex.: `null value in column ...`) | O Hibernate só acrescenta colunas. Zere o banco: `bash ~/cade/stop.sh --reset` e suba de novo. |
| `npm start` reclama da versão do Node, ou `which node` mostra `/mnt/c/...` | Está usando o Node do Windows. Rode `source ~/.nvm/nvm.sh && nvm use 22` e confira de novo. |
| `npm ci` lento ou com erros de permissão/EACCES | Provavelmente clonou em `/mnt/c/...`. Refaça dentro do WSL em `~/cade`. |
| `bash\r: No such file` ou `$'\r': command not found` | Arquivo com fim de linha do Windows. `sed -i 's/\r$//' arquivo.sh` (e `git config --global core.autocrlf input`). |
| Front abre mas o login dá erro de rede | A API não está de pé: `curl localhost:8080/actuator/health`; veja `docker compose logs app`. |
| Não chega código de login | Ele não sai por e-mail real: abra http://localhost:8025. Espere 1 min para reenviar. |
| Aviso de licença do PrimeNG no canto da tela | A chave Community está em `src/environments/*.ts` e vence em 22/08/2027; atualize o repositório. |
| `localhost:4200` não abre no Windows | Reinicie o WSL (`wsl --shutdown` no PowerShell) e suba de novo. |

## Como o ambiente se encaixa

```
Navegador (Windows) ──► localhost:4200  ng serve (Node 22, no WSL)
                              │  /api/*  (proxy.conf.json, remove o prefixo /api)
                              ▼
                        localhost:8080  API Spring Boot ──► postgres:5432 (volume postgres-data)
                              │                         └─► fotos (volume photos-data)
                              └── SMTP ──► mailpit:1025 ──► interface em localhost:8025
```
