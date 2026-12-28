# Etapa 01 — Guia de Infraestrutura do Servidor Debian

Este guia prepara o seu notebook **Debian** para atuar como servidor 24/7 com suporte a múltiplos HDs externos (**MergerFS**), containers (**Docker Compose**), acesso criptografado (**Tailscale + HTTPS**) e backups automatizados via **`systemd timer`**.

## Regras de Ouro desta Arquitetura

1. **SSD interno = Banco de Dados (`PostgreSQL 16 Bookworm`) e Estado (`Caddy`):** nunca coloque o banco em HD externo USB (uma oscilação USB pode corromper o PostgreSQL).
2. **HDs externos (`MergerFS` em `/mnt/storage`) = Arquivos, Uploads, Previews, Releases e Backups.**
3. **2 ou mais HDs externos:** use um **hub USB com fonte de alimentação externa**.
4. **Proteção anti-gravação no SSD:** todos os diretórios de mount (`/mnt/disks/hd*` e `/mnt/storage`) recebem `chattr +i` enquanto desmontados, impedindo que um HD desconectado faça o servidor encher o SSD raiz silenciosamente.

---

## Passo 1 — Preparar o Sistema Base

Clone o repositório no notebook Debian e execute o script de preparação inicial:

```bash
git clone https://github.com/AmorimBreno/private-cloud-server.git
cd private-cloud-server
sudo bash infra/scripts/setup-debian-host.sh
```

Esse script faz automaticamente (de forma idempotente):
- Instala `mergerfs`, `ufw`, `tlp`, `restic`, `smartmontools`, `util-linux`, `Docker` e `Tailscale`;
- Configura o notebook para **não suspender** com a tampa fechada (`/etc/systemd/logind.conf.d/99-cloud-storage-lid.conf`);
- Desativa o **USB Autosuspend** no TLP (`/etc/tlp.d/99-cloud-storage.conf`) — evita desconexões aleatórias de HDs USB 24/7;
- Habilita `smartd` para monitorar saúde S.M.A.R.T. dos discos;
- Configura `/etc/docker/daemon.json` com `{"ip": "127.0.0.1"}` para impedir que o Docker fure o `ufw` caso alguma porta seja publicada sem bind explícito;
- Ativa o `ufw` liberando apenas **SSH (`22/tcp`)** e a interface **`tailscale0`**.

> **Segurança SSH recomendada:** após configurar acesso por chave SSH (`ssh-copy-id`), desative login por senha em `/etc/ssh/sshd_config.d/99-hardening.conf`:
> ```text
> PasswordAuthentication no
> PermitRootLogin no
> ```
> Aplique com `sudo systemctl reload ssh`.

> **Limite de carga da bateria (opcional, conforme suporte do notebook):** edite `/etc/tlp.d/99-cloud-storage.conf` para descomentar `START_CHARGE_THRESH_BAT0=70` e `STOP_CHARGE_THRESH_BAT0=80`, depois rode `sudo tlp start`.

Reinicie uma vez para aplicar o grupo `docker`, `daemon.json` e `logind`:

```bash
sudo reboot
```

---

## Passo 2 — Configurar HDs Externos + MergerFS

> **Ainda vai testar sem HDs externos?** Crie apenas as subpastas e o arquivo sentinela local temporário:
> ```bash
> sudo mkdir -p /mnt/storage/{files,uploads,thumbnails/catalog,releases,backups/postgres}
> sudo touch /mnt/storage/.storage-ready
> sudo chown -R "$(id -u):$(id -g)" /mnt/storage
> ```
> Quando conectar os HDs externos, remova os dados temporários e siga os passos abaixo.

### 2.1. Identificar os HDs e formatar em `ext4` (se novos)

```bash
lsblk -f
```

> Use **`ext4`** nos HDs do servidor (evite NTFS/exFAT). Se o HD for novo/vazio (**atenção: apaga tudo no dispositivo escolhido**):
> ```bash
> sudo mkfs.ext4 -L hd_externo_1 /dev/sdb1
> ```

### 2.2. Criar mountpoints e travar escrita acidental no SSD (`chattr +i`)

```bash
sudo mkdir -p /mnt/disks/hd1 /mnt/disks/hd2 /mnt/storage
sudo chattr +i /mnt/disks/hd1 /mnt/disks/hd2 /mnt/storage
```

> Com `+i` (imutável), se algum HD não montar, o kernel bloqueia qualquer escrita naquele diretório vazio em vez de lotar o SSD interno.

### 2.3. Configurar `/etc/fstab`

Edite `sudo nano /etc/fstab` e adicione ao final (substituindo pelos **UUIDs reais** de `lsblk -f`):

```fstab
# HDs externos individuais (nofail impede travamento no boot se um disco estiver fora)
UUID=COLE-O-UUID-DO-HD1  /mnt/disks/hd1  ext4  defaults,noatime,nofail,x-systemd.device-timeout=10  0  2
UUID=COLE-O-UUID-DO-HD2  /mnt/disks/hd2  ext4  defaults,noatime,nofail,x-systemd.device-timeout=10  0  2

# Pool unificado via MergerFS (cache.files=partial preserva suporte a mmap; depende de hd1 e hd2 sem travar se 1 faltar)
/mnt/disks/hd1:/mnt/disks/hd2  /mnt/storage  fuse.mergerfs  allow_other,use_ino,cache.files=partial,dropcacheonclose=true,func.getattr=newest,category.create=mfs,minfreespace=20G,moveonenospc=true,nofail,fsname=mergerfs,x-systemd.after=mnt-disks-hd1.mount,x-systemd.after=mnt-disks-hd2.mount  0  0
```

### 2.4. Garantir que o Docker só suba depois de `/mnt/storage` montar

Crie um drop-in do `systemd` para o `docker.service`:

```bash
sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/10-wait-storage.conf <<'EOF'
[Unit]
After=mnt-storage.mount
Wants=mnt-storage.mount
EOF
sudo systemctl daemon-reload
```

### 2.5. Montar, ajustar permissões e criar arquivo sentinela

```bash
sudo mount -a
df -h /mnt/storage

# Garante que TODOS os discos individuais pertençam ao seu usuário (evita EACCES no tusd/api)
sudo chown -R "$(id -u):$(id -g)" /mnt/disks/hd1 /mnt/disks/hd2
mkdir -p /mnt/storage/{files,uploads,thumbnails/catalog,releases,backups/postgres}
touch /mnt/storage/.storage-ready
```

---

## Passo 3 — Conectar ao Tailscale com HTTPS Automático

1. Autentique o Debian na sua tailnet:
   ```bash
   sudo tailscale up
   ```
2. No **Tailscale Admin Console → DNS**, ative:
   - **MagicDNS**
   - **HTTPS Certificates**
3. Exponha o Caddy local (`127.0.0.1:8080`) com HTTPS automático dentro da sua VPN privada:
   ```bash
   sudo tailscale serve --bg 8080
   tailscale serve status
   ```

---

## Passo 4 — Subir a Stack Docker (Caddy + Postgres 16 + tusd + API Rust)

1. Crie o `.env` e proteja as permissões:
   ```bash
   cd ~/private-cloud-server/infra
   cp .env.example .env
   chmod 600 .env
   nano .env
   ```
   Defina senhas fortes para `POSTGRES_PASSWORD`, `JWT_SECRET` e `TUS_HOOK_SECRET` (pode gerar com `openssl rand -hex 32`) e confira `PUID`/`PGID` com `id`.

2. Suba todos os serviços:
   ```bash
   docker compose up -d --build
   docker compose ps
   ```

---

## Passo 5 — Validar Saúde Real de Ponta a Ponta

1. **Gateway (Caddy):**
   ```bash
   curl -s http://127.0.0.1:8080/healthz
   ```
2. **Saúde real da API (valida PostgreSQL + escrita/sentinela em `/mnt/storage`):**
   ```bash
   curl -s http://127.0.0.1:8080/api/v1/health
   # Esperado: {"status":"ok","database":"ok","storage":"ok",...}
   ```
3. **Do PC Windows e do celular Android (com Tailscale ativo):**
   Abra `https://<nome-do-debian>.<sua-tailnet>.ts.net/api/v1/health`.

---

## Passo 6 — Ativar Backup Automático via `systemd timer`

Em vez de `crontab` de usuário (que falha ao tentar escrever em `/var/log/`), instale o par `service` + `timer` do `systemd`:

```bash
chmod +x ~/private-cloud-server/infra/scripts/backup-postgres.sh

# Ajuste o caminho do repositório dentro do arquivo .service se não estiver em /home/<seu-user>/private-cloud-server
sudo cp ~/private-cloud-server/infra/systemd/cloud-storage-backup.service /etc/systemd/system/
sudo cp ~/private-cloud-server/infra/systemd/cloud-storage-backup.timer /etc/systemd/system/
sudo sed -i "s|__REPO_DIR__|${HOME}/private-cloud-server|g" /etc/systemd/system/cloud-storage-backup.service
sudo sed -i "s|__RUN_USER__|$(id -un)|g" /etc/systemd/system/cloud-storage-backup.service

sudo systemctl daemon-reload
sudo systemctl enable --now cloud-storage-backup.timer
```

Teste manualmente e acompanhe no `journalctl`:

```bash
sudo systemctl start cloud-storage-backup.service
journalctl -u cloud-storage-backup.service -n 30 --no-pager
```

> **Backup 3-2-1 recomendado (próximo passo):** como o MergerFS não tem RAID, configure `restic` para replicar `/mnt/storage/backups/postgres` e pastas críticas de `/mnt/storage/files` para um destino externo (Cloudflare R2, Backblaze B2 ou segundo HD offline).

---

## Como Adicionar um Novo HD Externo no Futuro (`hd3`)

1. Crie o ponto de montagem e trave com `chattr +i`:
   ```bash
   sudo mkdir -p /mnt/disks/hd3
   sudo chattr +i /mnt/disks/hd3
   ```
2. Formate em `ext4` (se novo), pegue o UUID com `lsblk -f` e adicione a linha ao `/etc/fstab`.
3. Pare os containers, monte o disco novo, **ajuste o dono com `chown`** e remonte o MergerFS:
   ```bash
   cd ~/private-cloud-server/infra
   docker compose down
   sudo systemctl daemon-reload
   sudo mount /mnt/disks/hd3
   sudo chown -R "$(id -u):$(id -g)" /mnt/disks/hd3
   sudo umount /mnt/storage && sudo mount /mnt/storage
   docker compose up -d
   ```
