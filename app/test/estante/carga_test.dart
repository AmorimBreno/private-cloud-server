import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/arrumacao.dart';
import 'package:meu_drive/cena/capas.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/cena/motor.dart';
import 'package:meu_drive/cena/obra.dart';
import 'package:meu_drive/cena/pintor.dart';
import 'package:meu_drive/cena/tela3d.dart';

import 'apoio.dart';

/// [n] obras inventadas a partir das de exemplo.
List<Obra> muitas(int n) {
  final base = json('dados/estante.json')['obras'] as List;
  return [
    for (var i = 0; i < n; i++)
      if (base[i % base.length] case final Map<String, dynamic> o)
        Obra.json({...o, 'id': 'o$i', 'titulo': '${o['titulo']} ${i + 1}'}),
  ];
}

/// Tudo de lombada, menos uma em cada oito: a estante mais cheia possível.
Arrumacao cheia(List<Obra> obras) {
  final m = <Secao, List<String>>{};
  for (final o in obras) {
    (m[secaoDe(o.situacao)] ??= []).add(o.id);
  }
  return {
    for (final MapEntry(:key, :value) in m.entries)
      key: [
        for (var i = 0; i < value.length; i += 8)
          [
            for (var j = i; j < math.min(i + 8, value.length); j++)
              '${value[j]}${j == i + 3 ? '*' : ''}',
          ].join(' '),
      ],
  };
}

/// Os dez enfeites espalhados pelas primeiras prateleiras de cada trecho.
Arrumacao comEnfeites(Arrumacao a) {
  const em = {
    Secao.andamento: ['luminaria', 'xicara', 'relogio', 'retrato', 'gato'],
    Secao.fila: ['planta', 'globo'],
    Secao.fim: ['estatua', 'moedas', 'baleia'],
  };
  return {
    for (final MapEntry(:key, :value) in em.entries)
      key: [
        for (
          var i = 0;
          i < math.max(value.length, a[key]?.length ?? 0);
          i++
        ) ...[
          if (i < value.length) '@${value[i]}',
          ?a[key]?.elementAtOrNull(i),
        ],
      ],
  };
}

class Medida {
  final List<double> _ms = [];
  int faces = 0;
  final _r = Stopwatch();
  void quadro(void Function() f) {
    _r
      ..reset()
      ..start();
    f();
    _r.stop();
    _ms.add(_r.elapsedMicroseconds / 1000);
  }

  double get media => _ms.reduce((a, b) => a + b) / _ms.length;
  double p(double q) => (_ms.toList()..sort())[(q * (_ms.length - 1)).floor()];
  double get pior => _ms.reduce(math.max);
  @override
  String toString() =>
      '${_ms.length} quadros: média ${media.toStringAsFixed(2)}, '
      'p99 ${p(.99).toStringAsFixed(2)}, pior ${pior.toStringAsFixed(2)} ms, '
      'até $faces faces';
}

/// Separa o tempo de fazer capas do resto da conta.
class CapasMedidas extends Capas {
  final Stopwatch r = Stopwatch();
  final Medida feitas = Medida();
  @override
  bool faz({double ms = 2}) {
    final antes = folhas;
    r.start();
    final t = Stopwatch()..start();
    final resta = super.faz(ms: ms);
    r.stop();
    if (folhas != antes) feitas._ms.add(t.elapsedMicroseconds / 1000);
    return resta;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (n, lombadas) in const [(1000, false), (10000, true)]) {
    {
      test('$n obras, ${lombadas ? 'só lombadas' : 'só capas'}', () async {
        final obras = muitas(n);
        final arr = comEnfeites(lombadas ? cheia(obras) : const {});
        final tela = await Tela3D.carrega();
        final capas = CapasMedidas();
        final r = Stopwatch()..start();
        final m = MotorEstante(
          w: 1500,
          h: 900,
          obras: obras,
          arrumacao: arr,
          loja: const LojaDosEnfeites(),
          calmo: false,
          pintor: PintorDeCena(tela, capas),
        );
        final abre = r.elapsedMicroseconds / 1000;
        final aquece = Medida();
        for (var falta = true; falta;) {
          aquece.quadro(() => falta = m.aquece());
        }

        void quadro(Medida q) {
          ui.Picture? p;
          capas.r.reset();
          q.quadro(() {
            m.passo(1000 / 120);
            final g = ui.PictureRecorder();
            m.pinta(ui.Canvas(g));
            p = g.endRecording();
          });
          q._ms.last -= capas.r.elapsedMicroseconds / 1000;
          q.faces = math.max(q.faces, m.faces);
          p!.dispose();
        }

        // Aparição.
        final surge = Medida();
        m.geral.entra();
        for (var i = 0; i < 240; i++) {
          quadro(surge);
        }
        // O compilador do Dart esquenta aqui; o app abre já compilado.
        final g = m.geral;
        for (var i = 0; i < 300; i++) {
          if (i % 6 == 0) g.roda(i % 60 < 30 ? 900 : -900);
          quadro(surge);
        }
        final mem0 = ProcessInfo.currentRss;

        // Rolagem muito rápida, ida e volta de ponta a ponta.
        final rola = Medida();
        for (var volta = 0; volta < 4; volta++) {
          for (var i = 0; i < 400; i++) {
            if (i % 3 == 0) g.roda(volta.isEven ? 2400 : -2400);
            if (i == 200) volta.isEven ? g.ate() : g.inicio();
            quadro(rola);
          }
        }

        // 50 mergulhos no meio da rolagem, metade interrompida.
        final voa = Medida(), aperta = Medida();
        final sorte = math.Random(7);
        for (var k = 0; k < 50; k++) {
          g.roda(sorte.nextBool() ? 1600 : -1600);
          m.adianta();
          for (var i = 0; i < 8; i++) {
            quadro(voa);
          }
          final c = [
            for (final c in g.vivos)
              if (c.obra != null) c,
          ];
          final a = c[sorte.nextInt(c.length)];
          aperta.quadro(() => m.mergulha(a.id, a.volume));
          for (var i = 0; i < (k.isEven ? 150 : 40); i++) {
            quadro(voa);
          }
          aperta.quadro(m.volta);
          for (var i = 0; i < (k % 3 == 0 ? 30 : 140); i++) {
            quadro(voa);
          }
        }
        // Mudar uma obra e trocar a lista inteira.
        final troca = Medida();
        for (var i = 0; i < 10; i++) {
          final o = obras[i * 7];
          troca.quadro(() => m.muda(o.naPagina(10 + i, hojeDoExemplo)));
          quadro(voa);
        }
        final mem1 = ProcessInfo.currentRss;

        // Parar: depois do repouso só os enfeites pedem quadro.
        var ate = 0;
        while (m.passo(1000 / 120) && !m.soEnfeites && ate < 2000) {
          ate++;
        }
        // ignore: avoid_print
        print(
          '\n== $n ${lombadas ? 'lombadas' : 'capas'}: montar ${abre.toStringAsFixed(0)} ms\n'
          'preparar $aquece\n'
          'aparição $surge\nrolagem  $rola\nmergulho $voa\n'
          'começo do voo $aperta\nmudar    $troca\n'
          'capas    ${capas.feitas}\n'
          'folhas ${capas.folhas}, ${capas.bytes >> 20} MB; processo '
          '${mem0 >> 20} -> ${mem1 >> 20} MB; parou em $ate quadros',
        );
        expect(ate, lessThan(2000));
        for (final q in [surge, rola, voa]) {
          expect(q.media, lessThan(3));
        }
        expect(capas.bytes, lessThan(100 << 20));
        m.solta();
      });
    }
  }

  testWidgets('a vista inteira com 10.000 obras', (t) async {
    final v = await montaVista(
      t,
      tela: const Size(1500, 900),
      obras: muitas(10000),
      arrumacao: comEnfeites(const {}),
    );
    final q = Medida(), voo = Medida(), entra = Medida(), r = Stopwatch();
    Future<void> quadro(Medida q) async {
      r
        ..reset()
        ..start();
      await t.pump(const Duration(milliseconds: 8));
      q._ms.add(r.elapsedMicroseconds / 1000);
    }

    for (var i = 0; i < 190; i++) {
      await quadro(entra);
    }
    final p = TestPointer(9, PointerDeviceKind.mouse)
      ..hover(const Offset(700, 500));
    for (var i = 0; i < 400; i++) {
      if (i % 3 == 0) {
        await t.sendEventToBinding(
          p.scroll(Offset(0, i % 200 < 100 ? 1500 : -1500)),
        );
      }
      await quadro(q);
    }
    await corre(t, 1200);
    for (var k = 0; k < 4; k++) {
      v.controle.mergulha('o${k * 33}');
      for (var i = 0; i < 200; i++) {
        await quadro(voo);
      }
      v.controle.volta();
      for (var i = 0; i < 180; i++) {
        await quadro(voo);
      }
    }
    // ignore: avoid_print
    print(
      '\n== vista, 10000 (montar, medir, pintar e compor)\n$entra\n$q\n$voo',
    );
    expect(q.media, lessThan(12));
  });
}
