import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/arquivos.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/secoes/arquivos/aberto.dart';
import 'package:meu_drive/secoes/arquivos/documentos.dart';
import 'package:meu_drive/secoes/arquivos/folhas.dart';
import 'package:meu_drive/secoes/arquivos/tela_cheia.dart';
import 'package:meu_drive/secoes/arquivos/tocador.dart';
import 'package:meu_drive/secoes/arquivos/visualizador.dart';

import 'apoio.dart';

class TocadorFalso extends Tocador {
  TocadorFalso(this.video) {
    duracao.value = const Duration(seconds: 83);
    vivos++;
  }
  static int vivos = 0;
  final bool video;
  @override
  Widget? imagem(BoxFit ajuste) => video ? const ColoredBox(color: Color(0xff333333)) : null;
  @override
  void alterna() => tocando.value = !tocando.value;
  @override
  void leva(double p) => parte.value = p;
  @override
  void dispose() {
    vivos--;
    super.dispose();
  }
}

/// Um zip pequeno de verdade.
Uint8List zip(Map<String, String> partes) {
  final o = BytesBuilder(), indice = BytesBuilder();
  Uint8List cab(int n, void Function(ByteData) f) {
    final d = ByteData(n);
    f(d);
    return d.buffer.asUint8List();
  }

  const e = Endian.little;
  for (final MapEntry(:key, :value) in partes.entries) {
    final nome = utf8.encode(key), cru = utf8.encode(value), c = ZLibEncoder(raw: true).convert(cru), onde = o.length;
    o
      ..add(cab(30, (d) => d
        ..setUint32(0, 0x04034b50, e)
        ..setUint16(8, 8, e)
        ..setUint16(26, nome.length, e)))
      ..add(nome)
      ..add(c);
    indice
      ..add(cab(46, (d) => d
        ..setUint32(0, 0x02014b50, e)
        ..setUint16(10, 8, e)
        ..setUint32(20, c.length, e)
        ..setUint32(24, cru.length, e)
        ..setUint16(28, nome.length, e)
        ..setUint32(42, onde, e)))
      ..add(nome);
  }
  final i = indice.toBytes(), onde = o.length;
  o
    ..add(i)
    ..add(cab(22, (d) => d
      ..setUint32(0, 0x06054b50, e)
      ..setUint32(12, i.length, e)
      ..setUint32(16, onde, e)));
  return o.toBytes();
}

void main() {
  setUpAll(carregaFonte);
  final pasta = Directory.systemTemp.createTempSync('arquivos_');
  tearDownAll(() => pasta.deleteSync(recursive: true));
  String grava(String nome, List<int> b) => (File('${pasta.path}/$nome')..writeAsBytesSync(b)).path;

  test('lê zip, planilha, documento e código', () {
    final z = leAgora('ZIP', grava('a.zip', zip({'a/b.txt': 'oi', 'c.png': 'xxx'})));
    expect((z as Pacote).itens, [('a/b.txt', 2), ('c.png', 3)]);
    final x = leAgora('XLSX', grava('a.xlsx', zip({
      'xl/sharedStrings.xml': '<sst><si><t>Item</t></si><si><t xml:space="preserve">Luz &amp; água</t></si></sst>',
      'xl/worksheets/sheet1.xml':
          '<sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="C1"><v>2.5</v></c></row>'
          '<row r="2"><c r="A2" t="s"><v>1</v></c></row></sheetData>',
    })));
    expect((x as Tabela).linhas, [['Item', '', '2,5'], ['Luz & água', '', '']]);
    final d = leAgora('DOCX', grava('a.docx', zip({
      'word/document.xml': '<w:p><w:r><w:t>Olá</w:t></w:r><w:r><w:t xml:space="preserve"> mundo</w:t></w:r></w:p><w:p></w:p>',
    })));
    expect((d as Paragrafos).textos, ['Olá mundo']);
    final c = leAgora('PY', grava('a.py', utf8.encode('a = 1\n# nota')), codigo: true);
    expect((c as Linhas).linhas, ['a = 1', '# nota']);
    expect(leAgora('ZIP', grava('ruim.zip', [1, 2, 3])), isA<SemVista>());
    expect(leAgora('ZIP', '/nao/existe.zip'), isA<SemVista>());
  });

  testWidgets('abre por dois toques, anda com setas, troca a qualidade e fecha', (t) async {
    Tocador.abre = (_, {required video}) => TocadorFalso(video);
    final m = Mesa(t);
    m.nucleo.miniaturasPorId['Downloads/Mural neon.jpg'] = Miniatura(bytes: Uint8List(1234), largura: 1, altura: 1);
    await m.abre();
    await m.entra('Downloads');
    await m.toca('Mural neon.jpg');
    expect(find.byType(Visualizador), findsNothing);
    await m.toca('Mural neon.jpg');
    await m.assenta(700);
    expect(find.byType(Visualizador), findsOneWidget);
    expect(find.text('7 de 9'), findsOneWidget);
    expect(find.text('Imagem JPG · 1932 × 2576 · 1,0 MB'), findsOneWidget);
    expect(find.text('1 KB'), findsOneWidget);
    expect(m.loja.recentes.first.item.nome, 'Mural neon.jpg');
    await m.tocaRotulo('Original');
    await m.assenta(500);
    await t.tapAt(const Offset(640, 500));
    await m.assenta(500);
    await m.tocaRotulo('Reduzida');
    await m.assenta(500);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    await m.assenta(500);
    expect(find.text('8 de 9'), findsOneWidget);
    await m.tocaRotulo('Arquivo anterior');
    await m.tocaRotulo('Arquivo anterior');
    await m.assenta(500);
    await m.tocaRotulo('Próximo arquivo');
    await m.assenta(500);
    expect(find.text('7 de 9'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    expect(find.byType(Visualizador), findsNothing);
    // O teclado volta para a lista: Espaço abre de novo, Espaço fecha.
    await m.tecla(LogicalKeyboardKey.space);
    await m.assenta(600);
    expect(find.byType(Visualizador), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.space);
    await m.assenta(400);
    expect(find.byType(Visualizador), findsNothing);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(600);
    await m.tocaRotulo('Fechar visualização');
    await m.assenta(400);
    await m.tocaRotulo('Visualizar (Espaço)');
    await m.assenta(600);
    await t.tapAt(const Offset(20, 860));
    await m.assenta(400);
    expect(find.byType(Visualizador), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('vídeo e som só carregam ao abrir e são soltos ao sair', (t) async {
    Tocador.abre = (_, {required video}) => TocadorFalso(video);
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    expect(TocadorFalso.vivos, 0);
    await m.toca('Demo do app.mp4');
    await m.toca('Demo do app.mp4');
    await m.assenta(700);
    expect(TocadorFalso.vivos, 1);
    expect(find.text('1:23'), findsOneWidget);
    await m.tocaRotulo('Reproduzir');
    await t.pump();
    expect(find.bySemanticsLabel('Pausar'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    await m.assenta(500);
    expect(TocadorFalso.vivos, 0);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    m.casca.vai(const []);
    await m.assenta();
    await m.entra('Música');
    await m.toca('Ensaio.mp3');
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(600);
    expect(TocadorFalso.vivos, 1);
    await m.tocaRotulo('Reproduzir');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    expect(TocadorFalso.vivos, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('tela cheia: aproximar, arrastar, ajustar, fita, baixar e sair', (t) async {
    Tocador.abre = (_, {required video}) => TocadorFalso(video);
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    await m.toca('Mural neon.jpg');
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(600);
    await m.tocaRotulo('Abrir em tela cheia');
    await m.assenta(600);
    expect(find.byType(TelaCheia), findsOneWidget);
    expect(find.text('4 / 5'), findsOneWidget);
    await m.tocaRotulo('Aproximar');
    await m.assenta(400);
    expect(find.text('150%'), findsOneWidget);
    await t.drag(find.byType(CapaCheia).last, const Offset(60, 20), warnIfMissed: false);
    await m.tecla(LogicalKeyboardKey.numpadAdd);
    expect(find.text('225%'), findsOneWidget);
    await m.tocaRotulo('Afastar');
    expect(find.text('150%'), findsOneWidget);
    await m.tocaRotulo('Ajustar à tela');
    expect(find.text('100%'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    await m.assenta(400);
    expect(find.text('5 / 5'), findsOneWidget);
    await m.tocaRotulo('Próximo');
    await m.assenta(400);
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('Demo do app.mp4'), findsWidgets);
    await m.tocaRotulo('Reproduzir');
    await m.tocaRotulo('Anterior');
    await m.assenta(400);
    await t.tap(find.bySemanticsLabel('Night Run painel.jpg').last, warnIfMissed: false);
    await m.assenta(400);
    final antes = (await m.nucleo.transferencias.lista()).length;
    await m.tocaRotulo('Baixar');
    await m.assenta(300);
    expect((await m.nucleo.transferencias.lista()).length, antes + 1);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(700);
    expect(find.byType(TelaCheia), findsNothing);
    expect(find.byType(Visualizador), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    expect(find.byType(Visualizador), findsNothing);
    expect(TocadorFalso.vivos, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('documentos de verdade: zip, código e PDF', (t) async {
    final m = Mesa(t);
    m.nucleo.caminhos['Downloads/Figurinhas.zip'] = grava('f.zip', zip({'gato.png': 'abc'}));
    m.nucleo.caminhos['Código/main.py'] = grava('m.py', utf8.encode('print("oi")\n# fim'));
    await m.abre();
    await m.entra('Downloads');
    await m.toca('Figurinhas.zip');
    await m.tecla(LogicalKeyboardKey.enter);
    Future<void> real(Finder f) async {
      for (var k = 0; k < 40 && f.evaluate().isEmpty; k++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await m.assenta(50);
      }
      expect(f, findsOneWidget);
    }

    await real(find.text('gato.png'));
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    m.casca.vai(const []);
    await m.assenta();
    await m.entra('Código');
    await m.toca('main.py');
    await m.tecla(LogicalKeyboardKey.enter);
    await real(find.text('print("oi")'));
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    expect(t.takeException(), isNull);
  });

  testWidgets('erro ao buscar o arquivo aparece no lugar do conteúdo', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    m.nucleo.proximoErro = const ErroNucleo(CodigoErro.semConexao, 'Sem conexão com o notebook.');
    final a = Aberto(m.loja, m.itens.firstWhere((i) => i.nome == 'Figurinhas.zip'));
    await t.pump();
    await t.pump();
    expect(a.erro, 'Sem conexão com o notebook.');
    expect(a.buscando, isFalse);
    a.dispose();
  });
}
