# Handoff: app Meu drive

Atualizado em 31/12/2026, depois de ligar o app ao servidor v0.7. Nada aqui depende da conversa anterior.

**Para começar em uma sessão nova:** "Leia `HANDOFF.md` e continue pela seção Próximos passos."

## Onde está
App para Windows em Flutter + Rust, na pasta `app/`, na branch `claude/project-thread-8jiopw` (ainda não está na `main`). As quatro seções funcionam, e o app **já conversa com o servidor**: entrar e criar conta, envios, lixeira, sem conexão, conflito, aparelhos, ajustes e atualização. O Android não foi começado; o foco pedido pelo dono é a versão de PC, sem mexer no servidor.

| Documento | Para quê |
|---|---|
| [`docs/03-app-flutter/REQUISITOS.md`](docs/03-app-flutter/REQUISITOS.md) | O que o app precisa fazer, metas, usuários e compartilhamento |
| [`design/telas-aprovadas/README.md`](design/telas-aprovadas/README.md) | As 38 telas aprovadas em 31/12/2026 e o comportamento delas |
| [`app/CONVENCOES.md`](app/CONVENCOES.md) | Organização do código e regras |
| [`app/PENDENCIAS.md`](app/PENDENCIAS.md) | O que ainda falta desenhar |
| [`app/ferramentas/desenho/LEIA.md`](app/ferramentas/desenho/LEIA.md) | Como comparar o app com o design |

## O que não está no GitHub
O dono precisa levar para a outra conta:

1. **Servidor v0.7**: só existe no PC do dono; o GitHub tem até `1fd2d52`. O núcleo do app foi escrito para ele. O dono cuida do servidor: usar só como referência das rotas.
2. **Design original** (`meu-drive-codigo.zip`): na pasta do projeto no Google Drive do dono. É a referência de todas as medidas e animações. Dentro dele, ler `IMPLEMENTAR.md` e `CAL.md` primeiro; `base-pc.html` é o app de computador inteiro.
3. **Vídeo de referência** do design em uso, com a arte verdadeira, na mesma pasta.
4. **Arte que não veio no zip:** 126 das 135 imagens (capas, figurinhas, logos) e a tela `PcFotos`. O app usa arte provisória.

O repositório é público: não colocar nele nomes reais, e-mail, caminhos do PC nem fotos do dono.

## Como trabalhar
Flutter 3.50.4 e Rust 1.100.1. Manter a versão do Flutter fixa.

```sh
cd app
flutter pub get
flutter analyze
flutter test --enable-impeller test/arquivos      # uma pasta por vez
(cd nucleo && cargo test)
nucleo/gera.sh                                    # depois de mudar nucleo/src/api; flutter_rust_bridge 2.13.0
flutter run -d windows -a --mostra                # dados de exemplo, só na memória
```

O programa aceita `--mostra`, `--pasta=<caminho>` (qual pasta do PC aparece em Arquivos) e `--dados=<caminho>` (onde guarda tudo).

- **Dois `flutter test` ao mesmo tempo** na mesma pasta brigam: use `ferramentas/testes_em_copia.sh <pasta de trabalho> <testes>`.
- **`test/estante/carga_test.dart`** esgota a memória se rodar inteiro: rode um teste por vez com `--plain-name`.
- **Testes com servidor de verdade:** `nucleo/tests/sobe_servidor_docker.sh` (Windows, contêineres descartáveis) ou `sobe_servidor.sh`, e a variável `SERVIDOR_TESTE`. Sem ela, são pulados.
- **Versão do app:** `versaoDoApp`, em `lib/nucleo/nucleo_rust.dart`, é a do `pubspec.yaml`. Para distribuir, compile com `--dart-define=VERSAO=` igual à do instalador, senão a mesma versão é oferecida para sempre. O workflow já faz isso.
- **Windows:** o workflow `App Windows` compila, abre o app, clica, tira fotos, monta o instalador, instala e desinstala. O instalador é o artefato `instalar-meu-drive` da execução; as fotos ficam em `prova-windows` e também em base64 no registro (linhas `FOTO`). `[skip ci]` na mensagem do commit evita a execução.

### Como o código se encaixa
Tela → loja em `lib/dados/` → `Nucleo` (`lib/nucleo/nucleo.dart`) → Rust em `nucleo/`, dono do SQLite, da fila e da rede. `NucleoFalso` substitui o Rust nos testes. Cada seção implementa `Secao` (`lib/casca/secao.dart`) e tudo é ligado em `lib/montagem.dart`. `lib/casca/paginas.dart` mantém as páginas vivas e paradas fora da tela, para ir e voltar sem recarregar.

Moldura: cada aba guarda a própria seção e o próprio estado (`PorAba`). Lixeira e Ajustes são `extras` da `ControleCasca`; Envios e o cartão do servidor são painéis.

### Aprendido no caminho
- O Impeller guarda cada textura temporária por mais quatro quadros. Tela parada não tem quadros, e centenas de MB ficavam presos: `lib/movimento/assenta.dart` pede alguns quadros depois da última animação.
- Quem mede um cartão no meio de uma animação mede reduzido. Guarde o tamanho natural e aplique a escala ao pintar.
- O calendário monta os cartões aos poucos conforme o relógio (`cota.dart`): falha que vai e volta em teste pode ser defeito de verdade em PC lento.
- Em `ImageFilter.compose`, a matriz de cor vai por dentro e o desfoque por fora. Ao contrário, o Impeller mostra quadrados de 8 px.
- `appflowy_editor` não compila nesta versão do Flutter; o editor de notas é próprio.
- Teste de tela precisa de `carregaFonte`, senão o texto mede errado e parece estourar.

## Estado medido
**No PC do dono, compilado para uso** (janela de 1280 × 812, escala 125%), com um servidor v0.7 de teste em contêiner: criar conta, reabrir com a sessão mantida, receber pastas e fotos de outro aparelho com miniatura, excluir, restaurar, sem conexão, aparelhos, e voltar à tela de entrar quando o servidor não reconhece a sessão. Visto por fotos da janela.

| | Memória | Processador parado |
|---|---|---|
| Ao abrir, dados de exemplo | 285 MB | 0 a 1,6% de um núcleo |
| Depois de passear | 292 a 428 MB (meta 350) | 0% |
| Pico enquanto um painel de vidro abre | 600 a 700 MB, por alguns segundos | |

**Testes:** 327 do app passaram (sem `estante/carga_test` nem `calendario/perfil_test`), com a ponte ligada ao servidor de verdade. Rust: 27 sem servidor e os 14 com servidor passaram.

**Não provado no Windows:** abrir junto com o sistema, terminar os envios com a janela fechada e reabrir, avisos do sistema, instalar uma versão nova e reabrir. Têm teste, mas nunca foram vistos funcionando.

As conferências abaixo foram feitas durante a construção, em Linux e sem placa de vídeo:

| Parte | Resultado |
|---|---|
| Núcleo, com cópia real do servidor v0.6 | 312 mudanças offline aplicadas em 1,2 s; envio de 300 MB retomado depois de matar o processo; envio de 5 GB com pico de 28 MB de memória; conflito guarda as duas versões |
| Estante com 10 mil obras | média de 0,6 a 0,8 ms por quadro, mas o pior 1% em 3,3 a 3,8 ms (meta 3 ms, não cumprida); a tela inteira rolando, 6,5 e 10 ms |
| Diferença de imagem para o design, de 0 a 255 | moldura 0,1 a 1,9; mês 1,4; semana 1,5; dia 6,4; agenda 9,1; anotações 1,4 a 5,8, menu Colunas 11 e nota rápida 8,9; enfeites 0,1 a 0,7 (meta 1,5) |

**Nunca medido:** toque, touchpad, arrastar e maximizar a janela, e quadros por segundo.

## Próximos passos
Ordem sugerida.

1. **Dono usar no dia a dia** com o servidor de casa e anotar o que destoa do design.
2. **Provar no Windows** o que está em "Não provado", acima.
3. **Terminar as seções** (lista abaixo).
4. **Revisões pedidas pelo dono e não feitas:** visual, tipografia, interação e animações, quadro a quadro contra o design e o vídeo.
5. **Vários usuários e compartilhamento.** Desenhar as telas e aprovar com o dono, depois servidor, núcleo e app. A mudança no banco é grande: decidir o modelo de dono antes de haver muitos dados reais evita uma migração pior.
6. **Android** no Galaxy S23, por cabo. O desenho do celular é outro, não uma adaptação.

### Geral
- Memória: pico de 600 a 700 MB enquanto um painel de vidro abre, por causa do desfoque animado; assenta em até 428 MB.
- **Decisão do dono:** ao trocar de conta no mesmo PC, notas e obras da conta antiga sobem para a nova. Sugestão: cada conta ver só o que é dela.
- "Efeitos leves" ainda não alcança as pastas de vidro nem os desfoques de `calendario/vista/{casca,grade}.dart`, `anotacoes/cabecalho.dart` e `entretenimento/adicionar/janela.dart`.
- O limite real do cache começa em 5 GB; o design vai de 10 a 100.
- Conferir com o dono o que não estava no design: "Procurando" e a falha da atualização, "1 de 2" nos conflitos, nuvem e relógio na grade de Arquivos, e os dias que faltam na Lixeira (só na dica do ponteiro).
- Mudança que o servidor recusa não aparece em lugar nenhum: falta desenhar.
- Ícone do programa ainda é o padrão do Flutter; instalador sem assinatura; sem o menu de encaixe de janelas do Windows 11.

### Arquivos
- Sem miniatura de HEIC, vídeo e PDF locais. Vídeo real e muitas fotos reais não foram testados.
- Falta enviar pastas inteiras; Fixados, Recentes e atividade do servidor; galeria (`PcFotos`).
- Arquivo com mais de 256 MB não é copiado para a fila: o original precisa ficar no lugar até terminar o envio.
- Não testados: arquivos do Google Drive só na nuvem e a Lixeira do Windows.

### Anotações
- Animações não comparadas com o design. Redimensionar coluna com 10 mil linhas leva 73 ms por quadro.
- Falta arrastar por toque nas tabelas, soltar arquivos de fora e campos de evento na página da linha. Negrito se perde ao editar célula de tabela simples; código longo quebra linha.
- Anexos e importação de PDF foram ligados, mas sem teste próprio. Anexos (`anexo:`) ficam só no aparelho.
- O campo vazio mostra "Escreva, ou digite / para inserir um bloco": confirmar com o dono, pela regra de não ter instrução na tela.

### Entretenimento
- A busca no catálogo do servidor existe no núcleo (`Catalogo`), mas não está ligada. Falta o voo do livro novo até a estante e os logos das plataformas.
- A memória subiu de 337 para 410 MB em 50 idas e voltas no teste; investigar no app real.

### Calendário
A segunda passada parou no meio.
- Com 5 mil eventos, abrir a Agenda pela primeira vez trava cerca de 250 ms num quadro, a Semana 190 ms e o Dia 125 ms (`test/calendario/perfil_test.dart`, sem placa de vídeo).
- Falta o voo do número grande entre vistas, a entrada dos cartões, a máscara suave, foto no cartão, tarefas na prévia e inércia do touchpad.
- O contorno preto de foco aparece em "hoje" depois do clique do mouse.
- Lembretes do Windows (`AvisosDoWindows`) escritos, nunca vistos funcionando no Windows.

### Servidor
Na v0.7, visto do lado do app:
- **Risco de perder dados:** o envio de arquivo não confere `base_version`; o app já manda e já trata a recusa, mas hoje só ele confere, e resta uma janela curta em que dois aparelhos se sobrescrevem. Notas, cadernos e tabelas não têm conferência no envio.
- A lixeira não tem página seguinte: acima de 500 itens de um tipo, a contagem fica menor do que o Esvaziar apaga.
- Copiar não aceita o identificador criado pelo app. Se a resposta da renovação de sessão se perder, é preciso entrar de novo.
- Não há como limpar cor nem ícone de um item; evento sem tabela não aparece na rota de calendário.
- Ficam só no aparelho: autoria, ano, gênero e data de término das obras, temporadas, onde assistir, elenco, nota, cor, capa e próximo lançamento.

## Como o dono quer o trabalho
- Responder em português do Brasil, curto. Ele decide o design; o que falta é desenhado e aprovado antes de construir.
- Uma parte por vez, testada enquanto é feita, reaproveitando o que existe.
- Fidelidade extrema às animações, pouca memória, nenhum botão sem função, nenhuma instrução na tela.
- Ele autorizou vários agentes com modelos e esforços variados. De 5 a 10 juntos esgotaram o limite de uso três vezes; melhor de 3 a 5, com commits frequentes.
