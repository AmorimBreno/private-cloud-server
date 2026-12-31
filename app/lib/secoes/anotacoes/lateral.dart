import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../casca/lateral.dart' show Recolhe, RiscoLateral;
import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/mola.dart';
import '../../movimento/pecas/pecas.dart';
import 'icones_notas.dart';
import 'navega.dart';
import 'pecas.dart';

class _Ramo {
  const _Ramo(this.id, this.nome, this.icone, this.nivel, {this.onde, this.nota, this.alvo = false, this.filhos = false});
  final String? id, nota;
  final String nome;
  final DadoIcone icone;
  final int nivel;
  final Onde? onde;
  final bool alvo, filhos;
}

/// A árvore de cadernos na barra do app. Só monta as linhas à vista.
class ArvoreNotas extends StatefulWidget {
  const ArvoreNotas({super.key, required this.navega, required this.aoIr, required this.aoAbrir});
  final NavegaNotas navega;
  final ValueChanged<Onde> aoIr;
  final ValueChanged<String> aoAbrir;
  @override
  State<ArvoreNotas> createState() => _ArvoreNotasState();
}

class _ArvoreNotasState extends State<ArvoreNotas> {
  NavegaNotas get nav => widget.navega;
  LojaAnotacoes get loja => nav.loja;
  static const _passo = 38.0;
  final _rola = ScrollController();
  final _anda = Mola([1], eps: .002, rigidez: Molas.lista);
  final _pilula = Mola([0], rigidez: Molas.pilula);
  final _de = <String, double>{};
  List<_Ramo> _ramos = const [];
  bool _temPilula = false, _recolhida = false;
  late final _vigia = Listenable.merge([nav, loja, loja.texto]);

  @override
  void initState() {
    super.initState();
    _vigia.addListener(_mudou);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _monta(seco: true);
  }

  @override
  void dispose() {
    _vigia.removeListener(_mudou);
    _rola.dispose();
    _anda.dispose();
    _pilula.dispose();
    super.dispose();
  }

  void _mudou() {
    if (mounted) setState(_monta);
  }

  String _chave(_Ramo r) => r.nota != null ? 'n${r.nota}' : r.id ?? r.nome;
  // Dois riscos de 17 separam os grupos.
  double _y(int i) => i * _passo + (i < 2 ? 17 : 34);

  bool _ativo(_Ramo r) => r.nota != null ? r.nota == nav.aberta : nav.aberta == null && r.onde != null && (r.onde == nav.onde || (r.onde!.t == Parte.pasta && r.onde!.pasta == nav.onde.pasta && nav.onde.t == Parte.pasta));

  void _monta({bool seco = false}) {
    final novos = <_Ramo>[
      _Ramo(null, 'Todas as notas', IconesNotas.todas, 0, onde: const Onde.casa(), alvo: true),
      _Ramo(null, 'Notas rápidas', IconesNotas.rapidas, 0, onde: const Onde(Parte.rapidas)),
    ];
    void ramo(Pasta p, int k) {
      final d = loja.divisorias(p.id), n = loja.de(p.id);
      novos.add(_Ramo(p.id, p.nome, IconesNotas.pasta(p), k, onde: p.pai != null ? Onde(Parte.pasta, p.pai, p.id) : Onde(Parte.pasta, p.id), alvo: true, filhos: d.isNotEmpty || n.isNotEmpty));
      if (!nav.abertos.contains(p.id) || _recolhida) return;
      for (final x in d) {
        ramo(x, k + 1);
      }
      for (final x in n) {
        novos.add(_Ramo(p.id, x.nome, IconesNotas.nota, k + 1, nota: x.id));
      }
    }

    for (final p in loja.topo) {
      ramo(p, 0);
    }
    seco = seco || calmo(context) || !TickerMode.valuesOf(context).enabled;
    final antes = {for (final (i, r) in _ramos.indexed) _chave(r): _y(i)};
    _ramos = novos;
    _de.clear();
    if (!seco) {
      var pai = 0.0;
      for (final (i, r) in novos.indexed) {
        final a = antes[_chave(r)];
        if (a != null) pai = a;
        // Quem nasce sai de baixo do item de cima.
        final d = (a ?? pai) - _y(i);
        if (d != 0 || a == null) _de[_chave(r)] = a == null ? d - .001 : d;
      }
      if (_de.isNotEmpty) {
        _novos = {for (final r in novos) if (!antes.containsKey(_chave(r))) _chave(r)};
        _anda.x[0] = _anda.visto[0] = 0;
        unawaited(_anda.vai([1]));
      }
    }
    final i = novos.indexWhere(_ativo);
    if (i >= 0) unawaited(_pilula.vai([_y(i)], semMovimento: seco || !_temPilula));
    _temPilula = i >= 0;
  }

  Set<String> _novos = const {};

  void _abreRamo(String id) {
    nav.abertos.contains(id) ? nav.abertos.remove(id) : nav.abertos.add(id);
    _mudou();
  }

  @override
  Widget build(BuildContext context) {
    final rec = Recolhe.de(context);
    return ValueListenableBuilder(
      valueListenable: rec.largura,
      builder: (context, v, _) {
        if ((v > .5) != _recolhida) {
          _recolhida = v > .5;
          _monta(seco: true);
        }
        return CustomPaint(
          painter: _temPilula ? _Pilula(_pilula, _rola) : null,
          child: ListView.builder(
            controller: _rola,
            padding: const EdgeInsets.only(bottom: 6),
            itemExtentBuilder: (i, _) => i > _ramos.length + 1 ? null : i == 0 || i == 3 ? 17 : _passo,
            itemCount: _ramos.length + 2,
            itemBuilder: (_, i) {
              if (i == 0 || i == 3) return const RiscoLateral();
              final r = _ramos[i - (i > 3 ? 2 : 1)], k = _chave(r);
              return Movido(
                key: ValueKey(k),
                repinta: _anda,
                transforma: (_) => _anda.valor == 1 || _de[k] == null ? null : Matrix4.translationValues(0, _de[k]! * (1 - _anda.valor), 0),
                opacidade: () => _novos.contains(k) && _de.containsKey(k) ? (_anda.valor * 1.35 - .35).clamp(0, 1) : 1,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: r.alvo ? AlvoNota(navega: nav, id: r.id, construtor: (_, a) => _linha(r, a.recebe, rec)) : _linha(r, false, rec),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _linha(_Ramo r, bool recebe, Recolhe rec) {
    final on = _ativo(r), cor = recebe ? const Color(0xffffffff) : Cores.tinta, aberto = nav.abertos.contains(r.id);
    final linha = Clicavel(
      rotulo: r.nome,
      raio: 12,
      escala: .98,
      escolhido: on,
      aoTocar: () {
        if (r.nota != null) return widget.aoAbrir(r.nota!);
        if (r.id != null) nav.abertos.add(r.id!);
        widget.aoIr(r.onde!);
      },
      construtor: (_, c) => CustomPaint(
        painter: FundoToque(c, cor: recebe ? Cores.tinta : const Color(0x00ffffff), sobre: recebe ? Cores.tinta : on ? const Color(0x00ffffff) : const Color(0x57ffffff), raio: 12),
        child: ClipRect(
          child: SizedBox(
            height: 36,
            child: LayoutBuilder(
              builder: (_, l) {
                final p = entre2(12 + r.nivel * 14.0, 9, rec.largura.value), lado = r.nivel > 0 ? 20.0 : 22.0;
                return Stack(
                  children: [
                    Positioned(left: p, top: (36 - lado) / 2, child: Icone(r.icone, tamanho: lado, cor: cor)),
                    Positioned(
                      left: p + lado + (r.nivel > 0 ? 8 : 10),
                      right: r.filhos ? 32 : 10,
                      top: 0,
                      bottom: 0,
                      child: ListenableBuilder(
                        listenable: rec.rotulos,
                        builder: (_, w) => Opacity(opacity: rec.rotulos.value.clamp(0, 1), child: w),
                        child: Align(alignment: Alignment.centerLeft, child: Text(r.nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(r.nivel > 0 ? 14 : 15, peso: 500, cor: cor))),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    if (!r.filhos || _recolhida) return linha;
    return Stack(
      children: [
        linha,
        Positioned(
          right: 4,
          top: 5,
          child: ListenableBuilder(
            listenable: rec.rotulos,
            builder: (_, w) => Opacity(opacity: rec.rotulos.value.clamp(0, 1), child: w),
            child: Clicavel(
              rotulo: '${aberto ? 'Recolher' : 'Expandir'} ${r.nome}',
              raio: 9,
              aberto: aberto,
              aoTocar: () => _abreRamo(r.id!),
              construtor: (_, c) => CustomPaint(
                painter: FundoToque(c, sobre: tinta(.08), raio: 9),
                child: SizedBox.square(
                  dimension: 26,
                  child: AnimatedRotation(
                    turns: aberto ? .25 : 0,
                    duration: Duration(milliseconds: calmo(context) ? 0 : 200),
                    child: Center(child: Icone(Icones.direita, tamanho: 15, traco: 2.2, cor: recebe ? cor : Cores.apagado)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

double entre2(double a, double b, double t) => a + (b - a) * t;

class _Pilula extends CustomPainter {
  _Pilula(this.y, this.rola) : super(repaint: Listenable.merge([y, rola]));
  final Mola y;
  final ScrollController rola;
  @override
  void paint(Canvas c, Size s) {
    final t = y.valor - (rola.hasClients ? rola.offset : 0), estica = math.min(10.0, y.v[0].abs() / 120);
    c.save();
    c.clipRect(Offset.zero & s);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, t - estica / 2, s.width, 36 + estica), const Radius.circular(12)), Paint()..color = const Color(0xb8ffffff));
    c.restore();
  }

  @override
  bool shouldRepaint(_Pilula o) => true;
}
