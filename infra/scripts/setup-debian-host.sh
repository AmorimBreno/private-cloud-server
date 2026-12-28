#!/usr/bin/env bash
# ==============================================================================
# Preparação inicial do notebook Debian para o Private Cloud Server
# Uso: sudo bash infra/scripts/setup-debian-host.sh
#
# O que este script faz (de forma idempotente e segura):
#   1. Instala utilitários essenciais (mergerfs, ufw, tlp, restic, smartmontools)
#   2. Impede o notebook de suspender ao fechar a tampa e desativa USB_AUTOSUSPEND
#   3. Cria diretórios base no SSD interno e pontos de montagem em /mnt
#   4. Instala Docker Engine + Compose e fixa loopback padrão em /etc/docker/daemon.json
#   5. Instala Tailscale e ativa monitoramento S.M.A.R.T. (smartd)
#   6. Configura firewall UFW permitindo apenas SSH e rede Tailscale
#
# Obs.: A montagem dos HDs externos no /etc/fstab (com chattr +i) é feita seguindo
#       docs/01-infra-debian/DEBIAN_SETUP.md para evitar risco com UUIDs incorretos.
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Erro: execute este script como root (ex.: sudo bash $0)" >&2
  exit 1
fi

TARGET_USER="${SUDO_USER:-$(id -nu 1000 2>/dev/null || echo root)}"
TARGET_UID="$(id -u "${TARGET_USER}")"
TARGET_GID="$(id -g "${TARGET_USER}")"

echo "==> Preparando host Debian para usuário: ${TARGET_USER} (${TARGET_UID}:${TARGET_GID})"

echo "==> [1/6] Atualizando índices e instalando pacotes base..."
apt-get update
apt-get install -y \
  ca-certificates \
  curl \
  gnupg \
  htop \
  jq \
  mergerfs \
  restic \
  smartmontools \
  tlp \
  ufw \
  util-linux

echo "==> [2/6] Configurando energia (sem suspensão na tampa e sem USB autosuspend)..."
mkdir -p /etc/systemd/logind.conf.d /etc/tlp.d

cat <<'EOF' > /etc/systemd/logind.conf.d/99-cloud-storage-lid.conf
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF

# CRÍTICO para HDs externos USB 24/7: desativa USB autosuspend para evitar
# desconexões aleatórias e remount read-only do ext4.
cat <<'EOF' > /etc/tlp.d/99-cloud-storage.conf
USB_AUTOSUSPEND=0
AHCI_RUNTIME_PM_ON_AC=on
# Descomente abaixo se o seu notebook suportar limite de carga de bateria:
# START_CHARGE_THRESH_BAT0=70
# STOP_CHARGE_THRESH_BAT0=80
EOF

systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
systemctl enable --now tlp
systemctl enable --now smartmontools 2>/dev/null || systemctl enable --now smartd 2>/dev/null || true

echo "==> [3/6] Criando diretórios base (SSD interno e pontos de montagem)..."
mkdir -p \
  /var/lib/cloud-storage/postgres \
  /var/lib/cloud-storage/caddy/data \
  /var/lib/cloud-storage/caddy/config \
  /mnt/disks \
  /mnt/storage

chown -R "${TARGET_UID}:${TARGET_GID}" /var/lib/cloud-storage/caddy
if ! mountpoint -q /mnt/storage && ! lsattr -d /mnt/storage 2>/dev/null | awk '{print $1}' | grep -q 'i'; then
  chown "${TARGET_UID}:${TARGET_GID}" /mnt/storage
fi

echo "==> [4/6] Verificando Docker Engine + Compose e blindando bind padrão..."
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc

  # shellcheck disable=SC1091
  . /etc/os-release
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list

  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
else
  echo "    Docker já instalado: $(docker --version)"
fi

# Impede que o Docker exponha portas em 0.0.0.0 furando o UFW por acidente.
mkdir -p /etc/docker
if [[ -f /etc/docker/daemon.json ]]; then
  tmp_json="$(mktemp)"
  jq '. + {"ip": "127.0.0.1"}' /etc/docker/daemon.json > "${tmp_json}"
  mv "${tmp_json}" /etc/docker/daemon.json
else
  cat <<'EOF' > /etc/docker/daemon.json
{
  "ip": "127.0.0.1"
}
EOF
fi
systemctl restart docker

if [[ "${TARGET_USER}" != "root" ]]; then
  usermod -aG docker "${TARGET_USER}"
fi

echo "==> [5/6] Verificando Tailscale..."
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
  systemctl enable --now tailscaled
else
  echo "    Tailscale já instalado: $(tailscale version | head -n 1)"
fi

echo "==> [6/6] Configurando firewall UFW (apenas SSH + Tailscale)..."
ufw default deny incoming
ufw default allow outgoing
ufw limit 22/tcp comment 'SSH rate-limited'
ufw allow in on tailscale0 comment 'Tailscale private network'
ufw --force enable

echo ""
echo "=============================================================================="
echo "Preparação inicial concluída!"
echo "Próximos passos (veja docs/01-infra-debian/DEBIAN_SETUP.md):"
echo "  1. Reinicie o notebook para aplicar grupo 'docker', TLP e logind."
echo "  2. Conecte ao Tailscale: sudo tailscale up && sudo tailscale serve --bg 8080"
echo "  3. Configure HDs externos + MergerFS com chattr +i nos mountpoints."
echo "  4. Após copiar sua chave SSH, desative senha no SSH (PasswordAuthentication no)."
echo "=============================================================================="
