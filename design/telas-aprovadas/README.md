# Telas que faltavam no design

Aprovadas pelo dono do projeto em 31/12/2026. Nenhuma foi implementada ainda.
São 21 telas do computador (1280×880) e 17 do Galaxy S23 (360×780), estas com prefixo `Cel`.

- `imagens/`: uma foto de cada tela. Comece por aqui.
- `telas/`: o código de cada tela (`.dc.html`), com medidas, cores, estados e animações. `canvas.json` guarda a ordem e os títulos.
- `fotos/`: imagens provisórias. As fotos usadas na aprovação são do dono e ficaram fora, porque o repositório é público. O usuário também virou `usuario`.
- `gerador/`: os scripts Python que escreveram as telas, só como referência. Eles dependem de uma captura do protótipo original que não está aqui. Para mudar uma tela, edite o `.dc.html`.

Para clicar nas telas: `node ver.mjs <pasta do meu-drive-design>`, com o `meu-drive-codigo.zip` do design original descompactado. Só o `teste/support.js` dele é usado.

## Telas

| Assunto | Computador | S23 |
|---|---|---|
| Entrar | `Main` (endereço do servidor), `EntrarConta`, `EntrarErro`, `EntrarCriar` | `CelEntrar`, `CelEntrarConta` |
| Lixeira | `Lixeira`, `LixeiraEsvaziar`, `LixeiraVazia` | `CelLixeira` |
| Envios | `Envios`, `EnviosPronto` | `CelEnvios` |
| Sem conexão | `SemConexao`, `SemConexaoVoltando`, `SemConexaoFoto`, `Conflito` | `CelSemConexao`, `CelServidorSemConexao`, `CelSemConexaoFoto`, `CelConflito` |
| Aparelhos | `Dispositivos`, `DispositivosDesconectar` | `CelDispositivos` |
| Ajustes | `Ajustes` (Geral), `AjustesNestePC`, `AjustesAvisos`, `AjustesServidor` | `CelAjustes`, `CelGeral`, `CelNesteCelular`, `CelAvisos`, `CelCamera`, `CelContaServidor` |
| Atualização | `Atualizacao`, `AtualizacaoPronta` | `CelAtualizacao` |

`CelServidor` é o cartão do servidor já existente, agora com os quatro atalhos.

## Comportamento

- **Como se chega:** no computador, três botões (Envios, Lixeira, Ajustes) acima do cartão do servidor, na barra lateral. No celular, quatro atalhos (Envios, Lixeira, Aparelhos, Ajustes) dentro do cartão do servidor.
- **Entrar:** primeiro o endereço, depois usuário e senha. Servidor sem dono abre `EntrarCriar`. Senha errada: borda vermelha, tremida curta e "Senha incorreta".
- **Lixeira:** agrupada por dia. Restaurar mostra "De volta em <pasta>" com Desfazer. Excluir de vez e esvaziar pedem confirmação.
- **Envios:** três por vez, com pausar, continuar e cancelar cada um. A pasta de destino mostra o andamento.
- **Sem conexão:** nada trava. O que não está no aparelho fica apagado, com uma nuvem. O que mudou ganha um relógio e entra na fila. Ao voltar, a fila é aplicada em ordem.
- **Arquivo só no servidor:** aparece a miniatura desfocada, com a opção de baixar.
- **Conflito:** se o arquivo mudou nos dois aparelhos, a pessoa escolhe uma versão ou "Guardar as duas".
- **Neste PC / Neste celular:** limite do cache, limpar e pastas "sempre aqui". Limpar não apaga as pastas "sempre aqui" nem mudanças ainda não enviadas.
- **Efeitos:** Completos ou Leves (sem o fundo colorido e o vidro).
- **Regras gerais do dono:** nenhuma instrução escrita na tela, nenhum botão sem função, animações fiéis ao design e respeito a "reduzir movimento".

## O que falta no servidor

Conferido lendo o código do commit `ac34267` (v0.6), sem rodar.

1. **Excluir de vez e esvaziar a lixeira:** não há rota. `DELETE /nodes/{id}` só manda para a lixeira.
2. **Conflito no conteúdo do arquivo:** reenviar um arquivo pelo tus com o mesmo `node_id` substitui a versão anterior sem comparar versões (`routes/tus.rs`). O `base_version` só é conferido em `/sync/push` e `PATCH /nodes/{id}`. Sem isso, a tela `Conflito` não tem como aparecer para o conteúdo e uma edição pode se perder.
3. **Saber se o servidor já tem dono:** não há consulta. Hoje só se descobre pelo erro 409 de `POST /auth/setup`.
4. **Nome e versão do servidor:** `GET /health` não devolve nenhum dos dois, e `AjustesServidor` mostra ambos.
5. **Lixeira:** `GET /nodes/trash` devolve no máximo 200 itens, sem paginação, e traz `parent_id`, mas não o nome da pasta de origem.

Já existem: entrar, renovar e sair, listar e desconectar aparelhos, restaurar, espaço usado (`/system/storage`), fila com resultado de conflito e versão mais nova do app (`/app/releases/latest`).

## Ainda sem tela

O pedido de vários usuários com pastas compartilhadas veio depois da aprovação. Compartilhar uma pasta, ver o que foi compartilhado e criar outros usuários ainda precisam de desenho. No servidor, `POST /auth/setup` cria só um dono, e os arquivos (`nodes`) não têm dono.
