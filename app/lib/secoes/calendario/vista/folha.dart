/// As folhas pequenas por cima da seção: menu do cartão, cores, escolhas.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import 'controle.dart';

const _sombra = [
  BoxShadow(color: Color.fromRGBO(22, 24, 40, .06), spreadRadius: 1),
  BoxShadow(color: Color.fromRGBO(20, 24, 50, .22), offset: Offset(0, 18), blurRadius: 50),
  BoxShadow(color: Color.fromRGBO(20, 24, 50, .08), offset: Offset(0, 3), blurRadius: 8),
];

/// Onde a camada das folhas está, para pôr cada uma no lugar.
class CamadaDeFolhas extends StatelessWidget {
  const CamadaDeFolhas(this.c, {super.key});
  final ControleCalendario c;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: c.folhas,
    builder: (_, l, _) => Stack(
      children: [
        for (final f in l)
          Positioned.fill(
            key: ObjectKey(f),
            child: _UmaFolha(c, f),
          ),
      ],
    ),
  );
}

class _UmaFolha extends StatefulWidget {
  const _UmaFolha(this.c, this.f);
  final ControleCalendario c;
  final Folha f;
  @override
  State<_UmaFolha> createState() => _UmaFolhaState();
}

class _UmaFolhaState extends State<_UmaFolha> {
  final _escopo = FocusScopeNode(debugLabel: 'folha');
  final _antes = FocusManager.instance.primaryFocus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _escopo.focusedChild != null) return;
      _escopo.requestFocus();
      _escopo.nextFocus();
    });
  }

  @override
  void dispose() {
    final a = _antes;
    if (_escopo.hasFocus && a != null) {
      scheduleMicrotask(() {
        if (a.context != null) a.requestFocus();
      });
    }
    _escopo.dispose();
    super.dispose();
  }

  void _fecha() => widget.c.fechaFolha(widget.f);

  @override
  Widget build(BuildContext context) {
    final f = widget.f;
    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _fecha(),
          ),
        ),
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _Lugar(f, context),
            child: Anda(
              alvo: 1,
              de: 0,
              ms: 180,
              construtor: (_, v) => FadeTransition(
                opacity: v,
                child: ScaleTransition(
                  scale: v.drive(Tween(begin: .94, end: 1)),
                  alignment: Alignment.topLeft,
                  child: FocusScope(
                    node: _escopo,
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape): _fecha,
                        const SingleActivator(LogicalKeyboardKey.arrowDown): _escopo.nextFocus,
                        const SingleActivator(LogicalKeyboardKey.arrowUp): _escopo.previousFocus,
                      },
                      child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        explicitChildNodes: true,
                        label: f.rotulo,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: branco,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: _sombra,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: SingleChildScrollView(child: f.monta(context, _fecha)),
                          ),
                        ),
                      ),
                    ),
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

class _Lugar extends SingleChildLayoutDelegate {
  _Lugar(this.f, this.context);
  final Folha f;
  final BuildContext context;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    minWidth: f.largura ?? 0,
    maxWidth: f.largura ?? c.maxWidth - 16,
    maxHeight: c.maxHeight - 16,
  );

  @override
  Offset getPositionForChild(Size size, Size z) {
    final r = context.findRenderObject()! as RenderBox;
    final de = r.globalToLocal(f.de.topLeft) & f.de.size;
    var y = f.emCima ? de.top - 6 - z.height : de.bottom + 6;
    if (!f.emCima && y + z.height > size.height - 8) {
      y = de.top - 6 - z.height >= 8 ? de.top - 6 - z.height : size.height - 8 - z.height;
    }
    return Offset(de.left.clamp(8, max(8, size.width - z.width - 8)), y.clamp(8, max(8, size.height - z.height - 8)));
  }

  @override
  bool shouldRelayout(_Lugar o) => o.f != f;
}

/// Linhas de menu numa folha.
class LinhasDeMenu extends StatelessWidget {
  const LinhasDeMenu(this.linhas, {super.key, this.minima = 226, required this.fecha});
  final List<Widget> linhas;
  final double minima;
  final VoidCallback fecha;
  @override
  Widget build(BuildContext context) => _Fecha(
    fecha,
    ConstrainedBox(
      constraints: BoxConstraints(minWidth: minima),
      child: IntrinsicWidth(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: linhas),
        ),
      ),
    ),
  );
}

class _Fecha extends InheritedWidget {
  const _Fecha(this.fecha, Widget child) : super(child: child);
  final VoidCallback fecha;
  @override
  bool updateShouldNotify(_Fecha o) => false;
}

class LinhaDeMenu extends StatelessWidget {
  const LinhaDeMenu(this.texto, this.icone, this.aoTocar, {super.key, this.perigo = false, this.marcado, this.corIcone});
  final String texto;
  final DadoIcone? icone;
  final VoidCallback aoTocar;
  final bool perigo;
  final bool? marcado;
  final Color? corIcone;
  @override
  Widget build(BuildContext context) => ItemMenu(
    texto,
    icone: icone == null ? null : Icone(icone!, tamanho: 18, cor: corIcone ?? (perigo ? Cores.perigoTexto : tintaForte)),
    marcado: marcado,
    perigo: perigo,
    aoTocar: () {
      context.getInheritedWidgetOfExactType<_Fecha>()?.fecha();
      aoTocar();
    },
  );
}

/// As nove cores das notas. [atual] nulo: a de fábrica.
class PaletaDeCores extends StatelessWidget {
  const PaletaDeCores({super.key, required this.atual, required this.aoEscolher, this.casa = 26});
  final String? atual;
  final ValueChanged<String> aoEscolher;
  final double casa;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final MapEntry(key: k, value: cor) in coresNota.entries)
        Clicavel(
          rotulo: nomesCor[k]!,
          marcado: k == atual,
          aoTocar: () => aoEscolher(k),
          escala: .9,
          construtor: (_, q) => Dica(
            nomesCor[k]!,
            child: SizedBox.square(
              dimension: casa + 8,
              child: Center(
                child: CustomPaint(
                  size: Size.square(casa),
                  painter: Pinta((c, z) {
                    final m = z.center(Offset.zero), r = casa / 2;
                    c.drawCircle(m, r * (k == atual ? .72 : 1 + .06 * q.sobre), Paint()..color = cor);
                    if (k == atual) {
                      c.drawCircle(
                        m,
                        r - 1,
                        Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = 2
                          ..color = tintaForte,
                      );
                    }
                  }, (k, k == atual), repaint: q.muda),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

String _feitoDe(Evento e) => switch (e.tipo) {
  'filme' => e.feito ? 'Ainda não assisti' : 'Assisti',
  'conta' => e.feito ? 'Marcar como não paga' : 'Marcar como paga',
  'encomenda' => e.feito ? 'Ainda não chegou' : 'Marcar como recebida',
  _ => e.feito ? 'Marcar como não feito' : 'Concluir',
};

/// O menu do botão direito num cartão.
void abreMenuDoCartao(ControleCalendario c, Evento e, Offset ponto) {
  if (e.tipo == 'feriado') return;
  final de = ponto & Size.zero;
  c.abreFolha(
    Folha(de, rotulo: e.titulo, (_, fecha) {
      return LinhasDeMenu(fecha: fecha, [
        LinhaDeMenu('Abrir', Icones.tipoEvento, () {
          if (!c.abre(e)) c.espia(e, de: c.viva?.lugar(e.id)?.$1 ?? de);
        }),
        if (!e.fixo) ...[
          if (e.t.feito) LinhaDeMenu(_feitoDe(e), Icones.certo, () => c.loja.conclui(e)),
          LinhaDeMenu('Mudar cor', Icones.agendaCor, () => abreCores(c, e, de)),
          LinhaDeMenu('Duplicar', Icones.copiar2, () => c.duplica(e)),
          const SeparadorMenu(),
          LinhaDeMenu('Apagar', Icones.lixo2, () => c.apaga(e), perigo: true),
        ],
      ]);
    }),
  );
}

void abreCores(ControleCalendario c, Evento e, Rect de) => c.abreFolha(
  Folha(de, rotulo: 'Cor', (_, fecha) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: PaletaDeCores(
        atual: e.cor,
        aoEscolher: (k) {
          fecha();
          c.loja.muda(e, cor: k);
        },
      ),
    );
  }),
);
