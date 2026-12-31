# Requisitos do app

O que o app precisa fazer, tirado do design e das conversas com o dono. O estado de cada parte está em [`HANDOFF.md`](../../HANDOFF.md).

Este documento vale mais que o [`CLIENT_PLAN.md`](CLIENT_PLAN.md), que é anterior ao design. Mudou: o banco local é do Rust, não do Dart; o editor de notas é próprio, não `appflowy_editor`; não há escrita à mão dentro do app.

## Aparelhos e prioridades
1. Eficiência: pouca memória, muitos arquivos sem travar.
2. Compatibilidade com Windows e Android, com o mesmo código.
3. Animações e efeitos extremamente fiéis ao design nos dois aparelhos.

Aparelhos de referência: Samsung Galaxy Book3 360 (i5-1335U, 16 GB, Intel Iris Xe, tela de toque) e Galaxy S23. Primeiro o Windows completo; depois o celular, ligado por cabo.

| Medida | Windows | Android |
|---|---|---|
| Memória parado, na tela inicial | até 200 MB | até 180 MB |
| Memória na estante ou na galeria | até 350 MB | até 300 MB |
| Processador com o app parado | perto de 0% | perto de 0% |
| Quadros nas animações | 99% dentro do tempo da tela | igual |
| Abrir o app até ver os dados locais | até 1 s | até 1,5 s |
| Pasta com 10 mil itens | até 100 ms | até 150 ms |

## Em todo o app
- Funciona inteiro sem conexão: enviar, alterar, mover e apagar. Os arquivos mais vistos ficam em cache. Ao reconectar, uma fila aplica tudo em ordem.
- Nenhum botão que não leve a nada. O que falta no design é desenhado e aprovado antes de ser construído.
- Nenhuma instrução escrita na tela.
- Toda animação pode ser interrompida e continua de onde está.
- Ir e voltar entre seções sem recarregar nem perder a posição.
- Fonte Figtree, contraste de 4,5:1, toque de pelo menos 44 px no celular, tudo alcançável pelo teclado no computador.
- Escrita à mão só pelo Samsung Notes, importando o PDF. Dentro do app, talvez no futuro.

## Estrutura
- Computador: janela sem borda, abas com histórico próprio, barra lateral que recolhe, Fixados e Recentes.
- Celular: barra inferior de vidro, botão Novo, folhas que sobem, toque longo, voltar pela borda.
- Menu Novo: pasta, arquivo, nota, nota rápida, caderno, evento, viagem, lembrete, livro, mangá, filme, série, anime e decoração.
- Cartão do servidor: conexão, espaço e divisão por seção.
- Telas aprovadas à parte do design principal: entrar na conta, lixeira, fila de envios, sem conexão, dispositivos conectados, configurações e atualização do app.

## Arquivos
Pastas com cor e até três figurinhas; grade e lista; recortar, copiar, colar, renomear e excluir; classificar e filtrar; propriedades; visualização rápida com `Espaço`, da versão reduzida à original; galeria com data, mapa e detalhes; enviar e baixar com progresso e retomada.

## Anotações
Notas rápidas coloridas; cadernos com capa, divisórias e abertura animada; editor em blocos (texto, títulos, tarefas, listas, citação, código, imagem, tabela, divisória, quadro branco e PDF); tabela de páginas, em que cada linha é uma nota, com as vistas Tabela, Galeria e Quadro e 14 tipos de coluna além do Nome.

## Entretenimento
Estante 3D de livros e mangás em Lendo, Na fila e Terminados; mergulho até a prateleira, com régua de páginas e volumes; 10 enfeites vivos e arrastáveis; Assistir; ficha da obra; busca no catálogo e adicionar; calendário de lançamentos.

## Calendário
Mês, Semana, Dia e Agenda no computador; Agenda, Dia e Mês no celular. Um evento é uma linha de tabela das Anotações com coluna de data. Tipos: evento, lembrete, compras, reunião, viagem, filme, show, restaurante, aniversário, treino, prazo, conta, consulta e encomenda. Lançamentos e feriados nacionais aparecem sozinhos. Criar escrevendo "sexta 20h30 jantar" ou arrastando; mover, esticar, repetir, concluir e desfazer; vários calendários; o que ficou para trás.

## Vários usuários e pastas compartilhadas
Pedido em 31/12/2026. Ainda não há nada disso no app nem no servidor.

- Pode haver vários usuários. Cada um tem a própria pasta, e só ele tem acesso a ela.
- Como no Google Drive, a pessoa compartilha uma pasta com outras. Quem recebe vê tudo dessa pasta e das pastas dentro dela.
- Quem compartilha escolhe se a outra pessoa pode **ver** ou **editar**.

O que isso pede (análise técnica, não pedido do dono):

- **Servidor:** hoje é de um dono só. `auth.rs` cria um único usuário (`setup_owner`), e `nodes` e as demais tabelas não dizem de quem são. Precisa de dono em cada item, uma tabela de compartilhamentos (pasta, pessoa, `ver` ou `editar`) e a mesma conferência de acesso em todas as rotas: listagem, busca, sincronização, miniaturas, envio e download.
- **Sincronização:** `sync_events` precisa mandar a cada pessoa só o que ela pode ver, e avisar quando um acesso começa, muda ou acaba.
- **App:** o cache e a fila offline separados por usuário; mudança feita sem conexão numa pasta em que o acesso acabou vira conflito visível, sem perder o arquivo.
- **Design:** faltam as telas de compartilhar, de "compartilhados comigo" e de gerir usuários. Desenhar e aprovar antes.

Ainda sem resposta do dono: quem pode criar usuários; se notas, calendário e entretenimento também são compartilháveis; se quem edita pode compartilhar de novo.
