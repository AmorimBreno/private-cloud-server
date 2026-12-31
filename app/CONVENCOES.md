# App: como o código se organiza

Flutter desenha tudo; Rust (`nucleo/`) guarda dados, lê pastas, faz miniaturas e envia arquivos. Primeiro Windows, depois Android com o mesmo código.

## Pastas
| Pasta | O que mora ali |
|---|---|
| `lib/movimento/` | Molas (`mola.dart`), transições de CSS (`transicao.dart`) e as peças prontas: `Toque`, `Pilula`, `Rola`, `Altura`, `Flip`, `Viaja` |
| `lib/comum/` | Cores, `figtree()`, ícones, botões, menu de vidro: o que duas telas usam |
| `lib/vidro/` | Pastas de vidro e desfoques prontos |
| `lib/cena/` | Estante 3D: a conta (`estante.dart`), o pintor (`tela3d.dart`) e os enfeites |
| `lib/casca/` | Janela, abas, barra lateral, comandos, troca de seção e páginas guardadas |
| `lib/secoes/<nome>/` | Uma pasta por seção: `arquivos`, `entretenimento`, `anotacoes`, `calendario` |
| `lib/dados/` | Modelos e lojas. Tela nunca mexe em dado direto: chama a loja |
| `nucleo/` | O núcleo em Rust |

## Regras
1. O design manda. Medida, cor, curva e duração saem do protótipo, nunca de memória ou aproximação.
2. Movimento com mola usa `Mola`/`MolaSolta` com os números de `Molas`. Transição de CSS usa `Transicao`, que encurta ao voltar no meio como o navegador.
3. Relógio só anda enquanto algo se mexe. Tela parada gasta zero quadros.
4. Um quadro não aloca imagem, não calcula texto e não reconstrói a árvore: mude `Transform`, `Opacity` e pintores com `repaint`.
5. Desfoque que olha para cena parada vira imagem uma vez. Desfoque vivo só em barra, menu e janela por cima, com `BackdropGroup` quando houver mais de um.
6. Lista longa é sempre preguiçosa (`Sliver*`). Imagem sempre decodificada no tamanho em que aparece.
7. Fora da vista, a página fica com `TickerMode` desligado (`casca/paginas.dart`). Não use `Timer` nem relógio próprio que ignore isso.
8. Nenhuma instrução escrita na tela. Nenhum botão que não faça nada.
9. O que falta no design não se inventa: anote em `PENDENCIAS.md` e deixe o controle fora da tela.
10. Todo controle tem rótulo de acessibilidade, foco de teclado visível e respeita `MediaQuery.disableAnimations`.
11. `package:flutter/widgets.dart`, não Material. Nomes e comentários em português, comentário só para o que o código não diz.
12. Sombra: `box-shadow` do CSS tem sigma = desfoque / 2; `filter: drop-shadow` e `blur` têm sigma = o próprio número.

## Conferência
- Conta: gere valores rodando o código original e compare em `test/` (veja `test/dados/gera_molas.js`).
- Imagem: o mesmo instante no navegador e no app, diferença média até 1,5 em 255 fora de texto e bordas.
