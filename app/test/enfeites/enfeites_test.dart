import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/enfeites/base.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/cena/enfeites/relogio.dart';
import 'package:meu_drive/cena/enfeites/svg.dart';

/// O mesmo roteiro de `gera.js`: o quadro e o que acontece nele.
void _acao(EnfeiteVivo e, int n) {
  if (n < 8) e.ar(n < 5 ? 2200 : -1500);
  switch (n) {
    case 40:
      e.pousa(.9);
    case 100:
      e.pousa(.5);
    case 130:
      e.conserta();
    case 260:
      e.toque();
    case 320:
      e.pousa(.4);
    case 340:
      e.toque();
  }
}

EnfeiteVivo _novo(String nome, {bool calmo = false}) {
  final e =
      const LojaDosEnfeites().cria(nome, calmo: calmo)! as EnfeiteVivo;
  e.sorte = Semente(99);
  return e;
}

void main() {
  final numeros =
      jsonDecode(File('test/enfeites/numeros.json').readAsStringSync()) as Map;
  const loja = LojaDosEnfeites();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // a mesma hora parada de `gera.js`
    Relogio.agora = () => DateTime(2000, 1, 1, 10, 8, 30);
    final f = FontLoader('Figtree')
      ..addFont(
        Future.value(
          ByteData.sublistView(File('fontes/Figtree.ttf').readAsBytesSync()),
        ),
      );
    await f.load();
  });

  for (final nome in loja.nomes) {
    test('$nome: medidas e roteiro iguais ao original', () {
      final ref = numeros[nome] as Map;
      final e = _novo(nome)..pausaHabitos = true;
      expect(e.rotulo, ref['rotulo']);
      expect(e.tamanho.width, ref['w']);
      expect(e.tamanho.height, ref['h']);
      expect(e.peso, ref['peso']);
      expect(e.limiar, ref['limiar']);
      final quadros = {
        for (final q in ref['quadros'] as List) (q as Map)['n'] as int: q,
      };
      final erros = <String>[];
      for (var n = 0; n < 420; n++) {
        _acao(e, n);
        e.passo(16);
        final q = quadros[n];
        if (q == null) continue;
        void confere(String o, num esperado, num? veio, double folga) {
          if (veio == null || (veio - esperado).abs() > folga) {
            erros.add('q$n $o: $veio != $esperado');
          }
        }

        expect(e.mal, q['mal'], reason: 'quadro $n');
        final molas = (q['m'] as Map).entries.toList();
        expect(e.molas.length, molas.length);
        for (var i = 0; i < molas.length; i++) {
          confere('mola ${molas[i].key}', molas[i].value as num, e.molas[i].x, .002);
        }
        final pecas = e.cena.pecas;
        for (final p in (q['p'] as Map).entries) {
          final peca = pecas[p.key];
          final a = p.value as Map;
          for (final c in a.entries) {
            final onde = '${p.key} ${c.key}';
            switch (c.key) {
              case 'transform':
                final m = lerTransforma(c.value as String) ?? Af();
                final v = peca?.transforma ?? Af();
                confere('$onde a', m.a, v.a, .007);
                confere('$onde b', m.b, v.b, .007);
                confere('$onde c', m.c, v.c, .007);
                confere('$onde d', m.d, v.d, .007);
                confere('$onde e', m.e, v.e, .06);
                confere('$onde f', m.f, v.f, .06);
              case 'opacity':
                confere(onde, num.parse(c.value as String), peca?.opacidade, .011);
              case 'visibility':
                if ((peca?.visivel ?? false) != (c.value == 'visible')) {
                  erros.add('q$n $onde: ${peca?.visivel} != ${c.value}');
                }
              case 'rx':
                confere(onde, num.parse(c.value as String), peca?.rx, .011);
              case 'ry':
                confere(onde, num.parse(c.value as String), peca?.ry, .011);
              case 'stroke-dashoffset':
                final fr = peca?.fracao;
                confere(
                  onde,
                  num.parse(c.value as String),
                  fr == null ? null : 1 - fr,
                  .011,
                );
            }
          }
        }
      }
      expect(erros.take(12).toList(), isEmpty, reason: '${erros.length} erros');
      e.solta();
    });
  }

  test('parado não pede quadro depois que assenta', () {
    for (final nome in loja.nomes) {
      final e = _novo(nome)..pausaHabitos = true;
      e.toque();
      var n = 0;
      while ((e.passo(16) || e.devagar) && n < 2000) {
        n++;
      }
      // o relógio tem pêndulo e a baleia corda: demoram, mas param
      expect(n, lessThan(2000), reason: nome);
      // fora de cena, nem a fumaça anda
      e.vivo = false;
      final v = e.versao;
      e.passo(16);
      expect(e.versao, v, reason: '$nome parado mudou o desenho');
      e.solta();
    }
  });

  test('reduzir movimento: tudo termina na hora', () {
    for (final nome in loja.nomes) {
      final e = _novo(nome, calmo: true);
      expect(e.pousa(1), isTrue, reason: nome);
      expect(e.passo(16), isFalse, reason: nome);
      expect(e.proximoHabito, isNull, reason: nome);
      expect(e.conserta(), 60, reason: nome);
      expect(e.mal, isFalse);
      expect(e.passo(16), isFalse, reason: nome);
      e.solta();
    }
  });

  test('loja: nomes, medidas e espécie que não existe', () {
    expect(loja.nomes, numeros.keys.toList());
    for (final nome in loja.nomes) {
      expect(loja.rotulo(nome), (numeros[nome] as Map)['rotulo']);
      expect(loja.tamanho(nome).width, (numeros[nome] as Map)['w']);
    }
    expect(loja.cria('dragao'), isNull);
  });

  test('hábito acorda o enfeite parado na hora marcada', () {
    final e = _novo('gato')..sorteHabitos = Semente(1);
    expect(e.passo(16), isFalse);
    final v = e.versao, espera = e.proximoHabito!;
    expect(espera, greaterThan(1000));
    expect(e.passo(espera), isTrue);
    var n = 0;
    while (e.passo(16) && n++ < 600) {}
    expect(e.versao, greaterThan(v));
    e.vivo = false;
    expect(e.proximoHabito, isNull);
    e.solta();
  });

  test('a fumaça acorda a estante de tempos em tempos, sem prender o quadro', () {
    final e = _novo('xicara')..passo(0);
    final v = e.versao;
    expect(e.passo(intervaloManso * 2), isFalse);
    expect(e.proximoHabito, intervaloManso);
    expect(e.versao, greaterThan(v));
    // quebrada, a fumaça some e o pedido acaba
    e.pousa(1);
    var n = 0;
    while (e.passo(16) && n++ < 600) {}
    expect(e.proximoHabito, isNull);
    e.solta();
  });

  test('relógio e companhia: movimento lento não pede todos os quadros', () {
    for (final nome in ['relogio', 'gato', 'luminaria']) {
      final e = _novo(nome)..pausaHabitos = true;
      e.toque();
      var cheios = 0, mansos = 0;
      for (var n = 0; n < 1500; n++) {
        if (e.passo(16)) {
          cheios++;
        } else if (e.devagar) {
          mansos++;
          expect(e.proximoHabito, intervaloManso);
        } else {
          break;
        }
      }
      // ignore: avoid_print
      print('$nome: $cheios quadros cheios, $mansos mansos');
      expect(mansos, greaterThan(cheios), reason: nome);
      e.solta();
    }
  });

  test('a última instância que sai solta as imagens guardadas', () {
    for (final nome in loja.nomes) {
      final a = _novo(nome), b = _novo(nome);
      final m = a.cena.modelo;
      expect(b.cena.modelo, same(m), reason: 'o desenho é um só');
      final g = ui.PictureRecorder(), c = ui.Canvas(g);
      a.pinta(c, 2);
      final uma = m.imagens;
      b.pinta(c, 2);
      expect(m.imagens, uma, reason: '$nome refez imagem');
      g.endRecording().dispose();
      a.solta();
      expect(m.imagens, uma);
      b.solta();
      expect(m.imagens, 0);
    }
  });

  // Com SAIDA definida, grava cada enfeite nos instantes da referência do
  // navegador, para comparar imagem com imagem.
  final saida = Platform.environment['SAIDA'];
  testWidgets('imagens', skip: saida == null, (t) async {
    await t.runAsync(() async {
      for (final nome in loja.nomes) {
        for (final (rotulo, acao, quadros) in const [
          ('repouso', '', 0),
          ('quebra20', 'pousa', 20),
          ('quebra90', 'pousa', 90),
          ('toque12', 'toque', 12),
        ]) {
          final e = _novo(nome);
          e.passo(0);
          if (acao == 'pousa') e.pousa(.9);
          if (acao == 'toque') e.toque();
          for (var i = 0; i < quadros; i++) {
            e.passo(16);
          }
          final w = e.tamanho.width, h = e.tamanho.height;
          const s = 2.0;
          final g = ui.PictureRecorder();
          final c = ui.Canvas(g)
            ..drawColor(const ui.Color(0xffd9d9de), ui.BlendMode.src)
            ..scale(s)
            ..translate((w * .28).roundToDouble(), (h * .38).roundToDouble());
          e.pinta(c, s);
          final im = await g.endRecording().toImage(
            (w * 1.56 * s).round(),
            (h * 1.42 * s).round(),
          );
          final d = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$saida/$nome-$rotulo.png')
              .writeAsBytesSync(d!.buffer.asUint8List());
          e.solta();
        }
      }
    });
  });
}
