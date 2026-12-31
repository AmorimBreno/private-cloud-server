import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/secoes/anotacoes/editor/blocos.dart';
import 'package:meu_drive/secoes/anotacoes/editor/controlador.dart';
import 'package:meu_drive/secoes/anotacoes/editor/rico.dart';

Editor de([String t = '']) => Editor([
  for (final l in t.split('|')) {'type': 'paragraph', if (l.isNotEmpty) 'content': [{'type': 'text', 'text': l}]},
])..seleciona(const Pos(0));
void digita(Editor e, String t) {
  for (final c in t.split('')) {
    c == '\n' ? e.enter() : e.escreve(c);
  }
}

String ve(Editor e) => [
  for (final b in e.blocos) '${b.t.name}${b.fundo > 0 ? b.fundo : ''}${b.cita ? '>' : ''}${b.feito ? 'x' : ''}:${b.r.t}',
].join('|');

void main() {
  test('o que se escreve vira formatação, e desfazer volta', () {
    final e = de();
    digita(e, '# Título\n- um\ndois\n\n[ ] fazer\n\n\n> citação\n\n1. a\nb\n\n---fim');
    expect(ve(e), 'h:Título|ul:um|ul:dois|tarefa:fazer|p:|p>:citação|ol:a|ol:b|risco:|p:fim');
    expect(e.numero(7), 2);
    while (e.podeDesfazer) {
      e.desfaz();
    }
    expect(ve(e), 'p:');
    while (e.podeRefazer) {
      e.refaz();
    }
    expect(ve(e), endsWith('risco:|p:fim'));
  });

  test('marcas dentro da linha', () {
    final e = de();
    digita(e, 'é **forte** e *leve* `x` ==m== ~~r~~ www.a.com.br ok');
    final r = e.blocos.first.r;
    expect(r.t, 'é forte e leve x m r www.a.com.br ok');
    expect([r.em(2), r.em(7), r.em(10), r.em(15), r.em(17), r.em(19)], [Rico.negrito, 0, Rico.italico, Rico.codigo, Rico.marca, Rico.riscado]);
    expect(Rico.linkDe(r.em(22)), 'https://www.a.com.br');
    expect(Rico.linkDe(r.em(r.n - 1)), isNull);
  });

  test('recuar, sair e juntar', () {
    final e = de();
    digita(e, '- a\nb\nc');
    e.recua(1);
    e.seleciona(const Pos(1));
    e.recua(1);
    expect(ve(e), 'ul:a|ul1:b|ul2:c');
    e.seleciona(const Pos(1));
    e.retrocede();
    expect(ve(e), 'ul:a|ul:b|ul1:c');
    e.retrocede();
    e.retrocede();
    expect(ve(e), 'ul:ab|ul:c');
    e.seleciona(const Pos(0, 1), const Pos(1, 1));
    e.escreve('Z');
    expect(ve(e), 'ul:aZ');
  });

  test('seleção por vários blocos: marca, tipo, copiar e colar', () {
    final e = de('um|dois|três');
    e.seleciona(const Pos(0, 1), const Pos(2, 2));
    e.alterna(Rico.negrito);
    expect(e.ativa(Rico.negrito), isTrue);
    e.poeTipo(Tb.tarefa);
    expect(ve(e), 'tarefa:um|tarefa:dois|tarefa:três');
    final t = e.copia();
    expect(t, '- [ ] m\n- [ ] dois\n- [ ] tr');
    e.seleciona(const Pos(2, 4));
    e.enter();
    e.poeTipo(Tb.p, alterna: false);
    e.cola(t);
    expect(ve(e), 'tarefa:um|tarefa:dois|tarefa:três|tarefa:m|tarefa:dois|tarefa:tr');
    expect(e.blocos[3].r.em(0), Rico.negrito);
    e.tudo();
    e.retrocede();
    expect(ve(e), 'tarefa:');
  });

  test('colar texto de fora', () {
    final e = de('antes depois');
    e.seleciona(const Pos(0, 6));
    e.cola('uma linha com https://a.com/x aqui\r\n\r\n## Título\n- a\n  - b\n1. n\n```\ncod\n  igo\n```\nfim ');
    expect(ve(e), 'p:antes uma linha com https://a.com/x aqui|h:Título|ul:a|ul1:b|ol:n|codigo:cod\n  igo|p:fim depois');
    expect(e.blocos[1].nivel, 2);
  });

  test('teclado do sistema: acento composto e troca de palavra', () {
    final e = de('ol');
    e.seleciona(const Pos(0, 2));
    e.doTeclado('ol´', 3, compondo: true);
    e.doTeclado('olá', 3);
    expect(e.blocos.first.r.t, 'olá');
    e.doTeclado('olá mundo', 9);
    e.doTeclado('olá mundão', 10);
    expect(e.ponta, const Pos(0, 10));
    e.doTeclado('olá\n mundão', 4);
    expect(ve(e), 'p:olá|p: mundão');
  });

  test('mover, duplicar e apagar blocos com filhos', () {
    final e = de();
    digita(e, '- a\nb\nc');
    e.seleciona(const Pos(1));
    e.recua(1);
    e.move(0, 3);
    expect(ve(e), 'ul:c|ul:a|ul1:b');
    e.duplica(1);
    expect(ve(e), 'ul:c|ul:a|ul1:b|ul:a|ul1:b');
    e.remove(1);
    e.move(2, 0);
    expect(ve(e), 'ul:b|ul:c|ul:a');
  });
}
