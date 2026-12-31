# Handoff: app Meu drive

Escrito em 31/12/2026, quando a implementação parou para continuar em outra conta. Nada aqui depende da conversa anterior.

**Para começar em uma sessão nova:** "Leia `HANDOFF.md` e continue pela seção Próximos passos."

## Onde está
App para Windows em Flutter + Rust, na pasta `app/`, na branch `claude/project-thread-8jiopw` (ainda não está na `main`). As quatro seções existem e funcionam com dados locais: Arquivos, Anotações, Entretenimento e Calendário. **Nenhuma tela fala com o servidor ainda**, embora a parte Rust que faz isso esteja pronta e testada. O Android não foi começado.

| Documento | Para quê |
|---|---|
| [`docs/03-app-flutter/REQUISITOS.md`](docs/03-app-flutter/REQUISITOS.md) | O que o app precisa fazer, metas, usuários e compartilhamento |
| [`design/telas-aprovadas/README.md`](design/telas-aprovadas/README.md) | As 38 telas aprovadas em 31/12/2026 e o comportamento delas |
| [`app/CONVENCOES.md`](app/CONVENCOES.md) | Organização do código e regras |
| [`app/PENDENCIAS.md`](app/PENDENCIAS.md) | O que ainda falta desenhar |
| [`app/ferramentas/desenho/LEIA.md`](app/ferramentas/desenho/LEIA.md) | Como comparar o app com o design |

## O que não está no GitHub
O dono precisa levar para a outra conta:

1. **Servidor v0.6** (commit `ac34267`): notas v2, calendário, entretenimento v2 e sincronização v2. Só existe no PC do dono; o GitHub tem até `1fd2d52`. O núcleo do app foi escrito para a v0.6. Falta dar `git push` de lá, sem os arquivos `.env`.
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
- **Testes com servidor de verdade:** `nucleo/tests/sobe_servidor.sh` e a variável `SERVIDOR_TESTE`. Sem ela, são pulados.
- **Windows:** o workflow `App Windows` compila, abre o app, clica, tira fotos, monta o instalador, instala e desinstala. O instalador é o artefato `instalar-meu-drive` da execução; as fotos ficam em `prova-windows` e também em base64 no registro (linhas `FOTO`). `[skip ci]` na mensagem do commit evita a execução.

### Como o código se encaixa
Tela → loja em `lib/dados/` → `Nucleo` (`lib/nucleo/nucleo.dart`) → Rust em `nucleo/`, dono do SQLite, da fila e da rede. `NucleoFalso` substitui o Rust nos testes. Cada seção implementa `Secao` (`lib/casca/secao.dart`) e tudo é ligado em `lib/montagem.dart`. `lib/casca/paginas.dart` mantém as páginas vivas e paradas fora da tela, para ir e voltar sem recarregar.

### Aprendido no caminho
- Em `ImageFilter.compose`, a matriz de cor vai por dentro e o desfoque por fora. Ao contrário, o Impeller mostra quadrados de 8 px.
- `appflowy_editor` não compila nesta versão do Flutter; o editor de notas é próprio.
- Teste de tela precisa de `carregaFonte`, senão o texto mede errado e parece estourar.

## Estado medido
**Windows, com as quatro seções** ([execução 52994634110](https://github.com/AmorimBreno/private-cloud-server/actions/runs/52994634110), commit `1f4a86d`): compila, abre, troca entre as quatro seções, instala e desinstala sem erro. A máquina de teste não tem placa de vídeo.

| | Parado | Depois de passear | Processador parado |
|---|---|---|---|
| App vazio | 132 MB | 184 MB | 0,31% de um núcleo |
| Dados de exemplo | 194 MB | 370 MB (meta 350, não cumprida) | 0% |

O instalador `instalar-meu-drive` dessa execução fica disponível no GitHub até 14/01/2027. Depois, basta rodar o workflow de novo.

**Testes** (`app_test`, `mola`, `mergulho`, `paginas`, `arquivos`, `calendario`, `anotacoes`, `entretenimento`, `casca`, `pecas`, `icones` e `enfeites`): 204 passaram, 3 pulados e 1 falhou, em `calendario/perfil_test.dart`, por exigir uma opção de depuração. O teste foi corrigido e passou sozinho; o conjunto não foi repetido. Os de `estante`, de `nucleo` e os do Rust passaram antes e não foram repetidos no final.

As conferências abaixo foram feitas durante a construção, em Linux e sem placa de vídeo:

| Parte | Resultado |
|---|---|
| Núcleo, com cópia real do servidor v0.6 | 312 mudanças offline aplicadas em 1,2 s; envio de 300 MB retomado depois de matar o processo; envio de 5 GB com pico de 28 MB de memória; conflito guarda as duas versões |
| Estante com 10 mil obras | média de 0,6 a 0,8 ms por quadro, mas o pior 1% em 3,3 a 3,8 ms (meta 3 ms, não cumprida); a tela inteira rolando, 6,5 e 10 ms |
| Diferença de imagem para o design, de 0 a 255 | moldura 0,1 a 1,9; mês 1,4; semana 1,5; dia 6,4; agenda 9,1; anotações 1,4 a 5,8, menu Colunas 11 e nota rápida 8,9; enfeites 0,1 a 0,7 (meta 1,5) |

**Nunca medido:** o notebook do dono (Galaxy Book3 360). Fluidez, placa de vídeo, toque, touchpad, arrastar e maximizar a janela ainda não foram vistos em aparelho real.

## Próximos passos
Ordem sugerida.

1. **Ver no notebook.** Instalar a última versão, medir memória e quadros, anotar o que destoa do design.
2. **Ligar ao servidor.** Construir as telas aprovadas: entrar, envios, lixeira, sem conexão, conflito, aparelhos, ajustes e atualização. O núcleo já tem `conta.entra/cria/sai`, `sincronia` e `transferencias`.
3. **Terminar as seções** (lista abaixo).
4. **Revisões pedidas pelo dono e não feitas:** visual, tipografia, interação e animações, quadro a quadro contra o design e o vídeo.
5. **Vários usuários e compartilhamento.** Desenhar as telas e aprovar com o dono, depois servidor, núcleo e app. A mudança no banco é grande: decidir o modelo de dono antes de haver muitos dados reais evita uma migração pior.
6. **Android** no Galaxy S23, por cabo. O desenho do celular é outro, não uma adaptação.

### Geral
- Memória depois de passear com dados de exemplo: 370 MB, acima da meta de 350 MB.
- As fotos da prova do Windows saem com o nome trocado: os cliques foram marcados antes de Anotações entrar na barra. Ajustar em `.github/workflows/app-windows.yml`.
- Ícone do programa ainda é o padrão do Flutter; instalador sem assinatura; sem o menu de encaixe de janelas do Windows 11.

### Arquivos
- Sem miniatura de HEIC, vídeo e PDF locais. Vídeo real e muitas fotos reais não foram testados.
- Falta enviar, baixar e "sempre aqui" para pastas inteiras; Fixados, Recentes e atividade do servidor; galeria (`PcFotos`).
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
Além da lista em [`design/telas-aprovadas/README.md`](design/telas-aprovadas/README.md) (excluir de vez, conflito de conteúdo, dono, versão, lixeira paginada), na v0.6:
- **Risco de perder dados:** notas e reenvio de arquivo não conferem versão, então uma edição pode substituir outra.
- Copiar não aceita o identificador criado pelo app. Se a resposta da renovação de sessão se perder, é preciso entrar de novo.
- Não há como limpar cor nem ícone de um item; evento sem tabela não aparece na rota de calendário.
- Ficam só no aparelho: autoria, ano, gênero e data de término das obras, temporadas, onde assistir, elenco, nota, cor, capa e próximo lançamento.

## Como o dono quer o trabalho
- Responder em português do Brasil, curto. Ele decide o design; o que falta é desenhado e aprovado antes de construir.
- Uma parte por vez, testada enquanto é feita, reaproveitando o que existe.
- Fidelidade extrema às animações, pouca memória, nenhum botão sem função, nenhuma instrução na tela.
- Ele autorizou vários agentes com modelos e esforços variados. De 5 a 10 juntos esgotaram o limite de uso três vezes; melhor de 3 a 5, com commits frequentes.
