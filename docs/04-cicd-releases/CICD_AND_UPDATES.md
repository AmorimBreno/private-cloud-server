# Etapa 04 — CI/CD, Releases e Auto-Update

Estratégia 100% self-hosted (custo zero, sem Google Play nem Microsoft Store) usando **GitHub Actions**, **GHCR**, **Tailscale** e manifesto servido pelo próprio servidor Debian.

---

## 1. Workflows Configurados em `.github/workflows/`

1. **CI Contínuo (`ci-backend.yml`):**
   * Roda em todo push/PR alterando `backend/`: `cargo fmt --check`, `cargo clippy -- -D warnings` e `cargo test`.
2. **Release & Deploy (`release.yml`):**
   * Disparado ao publicar uma tag semântica (`git tag v0.1.0 && git push --tags`).
   * Compila e publica a imagem `linux/amd64` do backend Rust no **GHCR** com **tag imutável** (`ghcr.io/amorimbreno/private-cloud-server-api:v0.1.0`).
   * **Deploy seguro no Debian (opcional via Secrets configurados):**
     1. Conecta à tailnet usando `tailscale/github-action` com chave OAuth efêmera restrita à ACL `tag:ci` (acesso apenas SSH no notebook Debian).
     2. Executa `backup-postgres.sh` **antes** de subir a versão nova.
     3. Atualiza `API_IMAGE_TAG=v0.1.0` e executa `docker compose pull api && docker compose up -d api`.
     4. Valida `GET /api/v1/health` (até 30s). Se falhar, restaura automaticamente o `API_IMAGE_TAG` anterior (**rollback automático**).

---

## 2. Auto-Update dos Apps (Windows + Android)

* **Manifesto servido pelo Debian (`GET /api/v1/app/releases/latest?platform=windows|android`):**
  * Os instaladores ficam cacheados em `/mnt/storage/releases/` (funciona mesmo se o repositório GitHub for privado e baixa na velocidade da LAN/Tailscale).
  * **Trava de compatibilidade (`op_schema_version`):** o servidor **nunca anuncia** um release cujo `op_schema_version` seja maior que `SERVER_OP_SCHEMA_VERSION`, impedindo que o app atualize para `v2` caso o servidor ainda esteja em `v1`.
* **Windows (Inno Setup per-user + Certificado Pessoal):**
  * Instalador configurado com `PrivilegesRequired=lowest` (instala em `%LOCALAPPDATA%\Programs\PrivateCloud`, sem popup de UAC).
  * Assinado com um **certificado pessoal autoassinado (CA pessoal)** instalado 1 vez em `Trusted Root` + `Trusted People` no seu Windows — elimina avisos do **SmartScreen** e também assina o futuro **MSIX Sparse Package** do `CfApi`.
  * O app baixa o `.exe`, valida o `SHA-256` e executa `/SILENT /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS`.
* **Android (APK Assinado + 1 Toque):**
  * Compilado com uma keystore fixa guardada nos GitHub Secrets (**mantenha backup offline criptografado no seu gerenciador de senhas!**).
  * O app baixa o `.apk`, valida `SHA-256` e aciona o instalador do sistema (`REQUEST_INSTALL_PACKAGES`), preservando intactos o SQLite e a fila `outbox_ops`.
