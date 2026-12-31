import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/enfeite_contrato.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/secoes/entretenimento/estante/vista_estante.dart';

import 'apoio.dart';

Future<void> roda(WidgetTester t, Offset em, double dy) async {
  final p = TestPointer(9, PointerDeviceKind.mouse)..hover(em);
  await t.sendEventToBinding(p.scroll(Offset(0, dy)));
}

void main() {
  testWidgets('abre, para, rola, mergulha e volta', (t) async {
    final v = await montaVista(t, enfeites: null);
    await corre(t, 600);
    await foto(t, 'v1-abrindo');
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a abertura não para');
    await foto(t, 'v2-aberta');
    expect(v.controle.naFileira, isFalse);

    await roda(t, const Offset(600, 500), 400);
    await corre(t, 160);
    expect(v.controle.memoria!.s, greaterThan(20));
    expect(await quadrosAteParar(t), isNot(-1));
    await foto(t, 'v3-rolada');
    v.controle.inicio();
    expect(await quadrosAteParar(t), isNot(-1));

    v.controle.mergulha('dracula');
    await corre(t, 400);
    await foto(t, 'v4-voo');
    await corre(t, 1400);
    expect(v.controle.naFileira, isTrue);
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a fileira não para');
    await foto(t, 'v5-fileira');

    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(await quadrosAteParar(t), greaterThan(3));
    await foto(t, 'v6-fileira-seguinte');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(v.abertas, hasLength(1));
    final (_, _, r) = v.abertas.single;
    expect(const Rect.fromLTWH(0, 0, 1280, 880).contains(r.center), isTrue);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await corre(t, 1500);
    expect(v.controle.naFileira, isFalse);
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a volta não para');
    await foto(t, 'v7-de-volta');
  });

  for (final hz in const [60, 120]) {
    testWidgets('o tempo dos enfeites não atrasa a $hz quadros', (t) async {
      final loja = _SoRelogio();
      await montaVista(t, tela: const Size(1047, 823), enfeites: loja);
      await corre(t, 2500);
      final e = loja.feitos.last, antes = e.andou;
      final quadro = Duration(microseconds: 1000000 ~/ hz);
      e.passos = 0;
      for (var i = 0; i < 60 * hz; i++) {
        await t.pump(quadro);
      }
      expect(e.andou - antes, closeTo(60000, 60));
      // Nem numa tela de 120 um enfeite manso passa de 60 por segundo.
      // ignore: avoid_print
      print('$hz Hz: ${e.passos} passos em 60 s');
      expect(e.passos, lessThan(60 * 62));
    });
  }

  testWidgets('a leitura de tela só se refaz quando muda', (t) async {
    final h = t.ensureSemantics();
    final v = await montaVista(t, enfeites: _SoRelogio());
    await corre(t, 2500);
    var refez = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget is VistaEstante) refez++;
    };
    await corre(t, 5000);
    expect(refez, 0);
    await roda(t, const Offset(600, 500), 300);
    await corre(t, 3000);
    debugOnRebuildDirtyWidget = null;
    expect(refez, inInclusiveRange(1, 3));
    expect(v.controle.memoria!.s, greaterThan(20));
    h.dispose();
  });
}

/// Um enfeite de verdade que anota quanto tempo andou.
class _ComHora implements Enfeite {
  _ComHora(this.e);
  final Enfeite e;
  double andou = 0;
  int passos = 0;
  @override
  bool passo(double ms) {
    andou += ms;
    passos++;
    return e.passo(ms);
  }

  @override
  double? get proximoHabito => e.proximoHabito;
  @override
  String get nome => e.nome;
  @override
  String get rotulo => e.rotulo;
  @override
  Size get tamanho => e.tamanho;
  @override
  double get peso => e.peso;
  @override
  bool get mal => e.mal;
  @override
  int get versao => e.versao;
  @override
  void pinta(Canvas c, double escala) => e.pinta(c, escala);
  @override
  void ar(double velocidade) => e.ar(velocidade);
  @override
  bool pousa(double forca) => e.pousa(forca);
  @override
  double conserta() => e.conserta();
  @override
  void toque() => e.toque();
  @override
  set vivo(bool v) => e.vivo = v;
  @override
  void solta() => e.solta();
}

class _SoRelogio extends LojaDosEnfeites {
  _SoRelogio();
  final List<_ComHora> feitos = [];
  @override
  List<String> get nomes => const ['relogio'];
  @override
  Enfeite? cria(String nome, {bool calmo = false}) {
    final e = super.cria(nome, calmo: calmo);
    if (e == null) return null;
    feitos.add(_ComHora(e));
    return feitos.last;
  }
}
