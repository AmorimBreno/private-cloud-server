import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../calendario/datas.dart';
import '../pecas.dart';

/// O dia no calendário, com hora e fim quando quiser.
class EscolheData extends StatefulWidget {
  const EscolheData({super.key, required this.valor, required this.aoMudar, required this.aoFechar, this.soDia = false});
  final String? valor;
  final ValueChanged<String?> aoMudar;
  final VoidCallback aoFechar;

  /// Sem hora nem fim: para os filtros.
  final bool soDia;
  @override
  State<EscolheData> createState() => _EscolheDataState();
}

class _EscolheDataState extends State<EscolheData> {
  late Quando? _q = Quando.le(widget.valor);
  late String _mes = (_q?.d ?? Agora.hoje).substring(0, 7);
  bool _noFim = false;

  void _poe(Quando? q, {bool fecha = false}) {
    setState(() => _q = q);
    widget.aoMudar(q?.escreve());
    if (fecha) widget.aoFechar();
  }

  void _dia(String d) {
    final q = _q;
    if (_noFim && q != null) {
      return _poe(d.compareTo(q.d) < 0 ? Quando(d, h: q.h, df: q.d, hf: q.hf) : Quando(q.d, h: q.h, df: d == q.d ? null : d, hf: q.hf));
    }
    final dura = q?.df == null ? null : entreDias(q!.d, q.df!);
    _poe(Quando(d, h: q?.h, df: dura == null ? null : mais(d, dura), hf: q?.hf), fecha: widget.soDia || (q?.h == null && q?.df == null));
  }

  String? _leHora(String t) {
    final m = RegExp(r'^(\d{1,2})(?:[:h.]?(\d{2}))?h?$').firstMatch(t.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!), n = int.parse(m[2] ?? '0');
    return h > 23 || n > 59 ? null : '${z2(h)}:${z2(n)}';
  }

  @override
  Widget build(BuildContext context) {
    final q = _q, dias = gradeDoMes(_mes);
    final d = '$_mes-01';
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.pageUp): () => setState(() => _mes = mesMais(_mes, -1)),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => setState(() => _mes = mesMais(_mes, 1)),
      },
      child: SizedBox(
        width: 292,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 0, 8),
                child: Row(
                  children: [
                    Expanded(child: Text('${maiuscula(meses[mes(d) - 1])} de ${ano(d)}', style: figtree(15, peso: 600))),
                    Redondo('Mês anterior', Icones.esquerda, (_) => setState(() => _mes = mesMais(_mes, -1)), lado: 32, tamanho: 17),
                    Redondo('Próximo mês', Icones.direita, (_) => setState(() => _mes = mesMais(_mes, 1)), lado: 32, tamanho: 17),
                  ],
                ),
              ),
              Row(
                children: [
                  for (final s in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                    Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(s, textAlign: TextAlign.center, style: figtree(12, peso: 500, cor: cinzaNota)))),
                ],
              ),
              for (var l = 0; l < dias.length; l += 7)
                Row(children: [for (final x in dias.skip(l).take(7)) Expanded(child: Center(child: _celula(x)))]),
              const SizedBox(height: 12),
              if (!widget.soDia && q != null) ...[
                Row(
                  spacing: 8,
                  children: [
                    Expanded(child: _Hora('Hora', q.h, (t) => _hora(t, false))),
                    if (q.h != null || q.df != null) Expanded(child: _Hora('Até', q.hf, (t) => _hora(t, true))),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                spacing: 8,
                children: [
                  BotaoNota('Hoje', (_) => _dia(Agora.hoje), altura: 32, lados: 14, peso: 500),
                  if (!widget.soDia && q != null) BotaoNota(_noFim ? 'Escolhendo o fim' : q.df != null ? 'Mudar o fim' : 'Data final', (_) => setState(() => _noFim = !_noFim), altura: 32, lados: 14, peso: 500, escuro: _noFim),
                  if (q != null) BotaoNota('Limpar', (_) => _poe(null, fecha: true), altura: 32, lados: 14, peso: 500),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _hora(String t, bool fim) {
    final q = _q!, h = t.trim().isEmpty ? null : _leHora(t);
    if (h == null && t.trim().isNotEmpty) return;
    _poe(fim ? Quando(q.d, h: q.h, df: q.df, hf: h) : Quando(q.d, h: h, df: q.df, hf: h == null && q.df == null ? null : q.hf));
  }

  Widget _celula(String x) {
    final q = _q, on = q != null && (x == q.d || x == q.df), meio = q?.df != null && x.compareTo(q!.d) > 0 && x.compareTo(q.df!) < 0;
    final fora = !x.startsWith(_mes);
    return Clicavel(
      rotulo: dataLonga(x),
      escolhido: on,
      escala: 1,
      aoTocar: () => _dia(x),
      construtor: (_, c) => CustomPaint(
        painter: FundoToque(c, cor: on ? Cores.tinta : meio ? tinta(.07) : const Color(0x0016181d), sobre: on ? Cores.tinta : tinta(.1), anel: x == Agora.hoje && !on ? (1.5, tinta(.24)) : null),
        child: SizedBox.square(
          dimension: 35,
          child: Center(child: Text('${diaDo(x)}', style: figtree(14, cor: on ? const Color(0xffffffff) : fora ? const Color(0xffa3a7b3) : Cores.tinta).copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
        ),
      ),
    );
  }
}

const meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

class _Hora extends StatefulWidget {
  const _Hora(this.rotulo, this.valor, this.aoMudar);
  final String rotulo;
  final String? valor;
  final ValueChanged<String> aoMudar;
  @override
  State<_Hora> createState() => _HoraState();
}

class _HoraState extends State<_Hora> {
  late final _t = TextEditingController(text: widget.valor);
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CampoNota(widget.rotulo, dica: widget.rotulo, controle: _t, foca: false, maximo: 5, aoMudar: widget.aoMudar);
}
