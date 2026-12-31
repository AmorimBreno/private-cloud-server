import 'package:flutter/widgets.dart';

import '../../casca/toque.dart' show PintorCaixa;
import '../../comum/tipo.dart';
import '../../comum/cores.dart';
import '../../movimento/pecas/pecas.dart';
import '../../nucleo/nucleo.dart';
import '../../vidro/pasta.dart';
import 'peles.dart';
import 'previa.dart';
import 'textos.dart';

/// O fundo de um item escolhido, na grade e na lista.
const corEscolhido = Color.fromRGBO(157, 127, 220, .2);

/// Fundo que muda em 150 ms e, com [encolhe], afunda sob o dedo (`.fold`).
class FundoItem extends StatefulWidget {
  const FundoItem({
    super.key,
    required this.escolhido,
    required this.child,
    this.raio = 16,
    this.encolhe = false,
    this.passa = false,
    this.cursor = false,
  });
  final bool escolhido;
  final double raio;
  final bool encolhe;

  /// Acende de leve sob o ponteiro (`.rr:hover`).
  final bool passa;

  /// O teclado está aqui: mostra o anel de foco.
  final bool cursor;
  final Widget child;

  @override
  State<FundoItem> createState() => _FundoItemState();
}

class _FundoItemState extends State<FundoItem> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 150, curva: curvaEase, valor: widget.escolhido ? 1 : 0),
    Transicao(duracao: 150, curva: curvaEase),
    Transicao(duracao: 200, valor: 1),
  ]);

  @override
  void didUpdateWidget(FundoItem v) {
    super.didUpdateWidget(v);
    if (v.escolhido != widget.escolhido) _t.vai(0, widget.escolhido ? 1 : 0, seco: calmo(context));
  }

  void _aperta(bool a) {
    if (!widget.encolhe) return;
    _t.troca(2, a ? .97 : 1, duracao: a ? 90 : 200, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget w = CustomPaint(
      painter: _Fundo(_t, widget.raio, widget.cursor),
      child: widget.child,
    );
    if (widget.encolhe) {
      w = Listener(
        onPointerDown: (_) => _aperta(true),
        onPointerUp: (_) => _aperta(false),
        onPointerCancel: (_) => _aperta(false),
        child: Movido(
          repinta: _t,
          transforma: (s) => _t[2] == 1 ? null : matrizCss(sx: _t[2], centro: s.center(Offset.zero)),
          child: w,
        ),
      );
    }
    if (widget.passa) {
      w = MouseRegion(
        onEnter: (_) => _t.vai(1, 1),
        onExit: (_) => _t.vai(1, 0),
        child: w,
      );
    }
    return w;
  }
}

class _Fundo extends CustomPainter {
  _Fundo(this.t, this.raio, this.cursor) : super(repaint: t);
  final TransicoesCss t;
  final double raio;
  final bool cursor;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio));
    final cor = Color.lerp(Color.fromRGBO(22, 24, 29, .05 * t[1]), corEscolhido, t[0])!;
    if (cor.a > 0) canvas.drawRRect(r, Paint()..color = cor);
    if (cursor) {
      canvas.drawRRect(
        r.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Cores.tinta,
      );
    }
  }

  @override
  bool shouldRepaint(_Fundo v) => v.raio != raio || v.cursor != cursor;
}

/// Um arquivo na grade: capa com a etiqueta do tipo e o nome.
class LadrilhoArquivo extends StatelessWidget {
  const LadrilhoArquivo({
    super.key,
    required this.nucleo,
    required this.item,
    required this.escolhido,
    this.cursor = false,
    this.nome,
    this.marca,
  });
  final Nucleo nucleo;
  final ItemArquivo item;
  final bool escolhido, cursor;

  /// No lugar do nome: o campo de renomear.
  final Widget? nome;

  /// Num círculo no canto da capa, como o sinal do servidor.
  final Widget? marca;

  @override
  Widget build(BuildContext context) {
    final t = tamanhoPrevia(item);
    final ext = extensao(item.nome);
    return FundoItem(
      escolhido: escolhido,
      encolhe: true,
      cursor: cursor,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            SizedBox(
              height: 132,
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Previa(nucleo: nucleo, item: item, tamanho: t, raio: 8),
                    if (ext.isNotEmpty) Positioned(right: -6, bottom: 6, child: _Etiqueta(ext)),
                    if (marca case final m?)
                      Positioned(
                        right: -8,
                        top: -8,
                        child: CustomPaint(
                          painter: const PintorCaixa(
                            raio: 13,
                            fundo: Color(0xffffffff),
                            sombra: Color.fromRGBO(30, 34, 50, .16),
                          ),
                          child: SizedBox.square(dimension: 26, child: Center(child: m)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            nome ?? NomeItem(item.nome, escolhido: escolhido),
          ],
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto);
  final String texto;
  static final _letra = figtree(11, peso: 700, cor: const Color(0xff22252d), altura: 13 / 11);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _FundoEtiqueta(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(texto, style: _letra),
    ),
  );
}

class _FundoEtiqueta extends CustomPainter {
  const _FundoEtiqueta();
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8));
    canvas
      ..drawRRect(
        r.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color.fromRGBO(30, 34, 50, .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawRRect(r, Paint()..color = const Color.fromRGBO(255, 255, 255, .88));
  }

  @override
  bool shouldRepaint(_FundoEtiqueta v) => false;
}

class NomeItem extends StatelessWidget {
  const NomeItem(this.nome, {super.key, required this.escolhido});
  final String nome;
  final bool escolhido;
  static final _normal = figtree(13, peso: 500, altura: 1.3), _forte = figtree(13, peso: 700, altura: 1.3);

  @override
  Widget build(BuildContext context) => SizedBox(
    // 13 × 1,3: o Flutter arredonda a linha para 17.
    height: 16.9,
    child: OverflowBox(
      maxHeight: 20,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          nome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: escolhido ? _forte : _normal,
        ),
      ),
    ),
  );
}

/// Pasta ou arquivo na lista.
class LinhaArquivo extends StatelessWidget {
  const LinhaArquivo({
    super.key,
    required this.nucleo,
    required this.item,
    required this.escolhido,
    this.cursor = false,
    this.nome,
    this.envio,
    this.marca,
  });
  final Nucleo nucleo;
  final ItemArquivo item;
  final bool escolhido, cursor;
  final Widget? nome;

  /// A pasta está recebendo: quantos já chegaram e quantos vêm.
  final (int, int)? envio;

  /// Depois do tamanho.
  final Widget? marca;

  static final _claro = figtree(13, cor: Cores.apagado);
  static final _normal = figtree(13, peso: 500), _forte = figtree(13, peso: 700);

  Widget _capa() {
    if (item.ehPasta) return CustomPaint(size: const Size(42, 34), painter: MiniPasta(corDaPasta(item.estilo)));
    final t = tamanhoPrevia(item);
    final k = (38 / t.width) < (34 / t.height) ? 38 / t.width : 34 / t.height;
    return Previa(
      nucleo: nucleo,
      item: item,
      tamanho: Size((t.width * k).roundToDouble(), (t.height * k).roundToDouble()),
      raio: 5,
      sombra: const (1, 3, .2),
    );
  }

  @override
  Widget build(BuildContext context) => FundoItem(
    escolhido: escolhido,
    raio: 12,
    cursor: cursor,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            flex: 3,
            child: Row(
              spacing: 14,
              children: [
                SizedBox(width: 42, height: 36, child: Center(child: _capa())),
                Expanded(
                  child:
                      nome ??
                      Text(
                        item.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: escolhido ? _forte : _normal,
                      ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(especie(item), maxLines: 1, overflow: TextOverflow.ellipsis, style: _claro),
          ),
          Expanded(
            child: Text(
              switch (envio) {
                (final f, final t) when f < t => '$f de $t',
                _ when !item.ehPasta => tamanho(item.tamanho),
                _ => item.itens == null ? '' : itens(item.itens!),
              },
              maxLines: 1,
              textAlign: TextAlign.right,
              style: _claro,
            ),
          ),
          if (marca case final m?) SizedBox(width: 24, child: Center(child: m)),
        ],
      ),
    ),
  );
}

/// A pasta pequena da lista: costas e aba, sem papéis.
class MiniPasta extends CustomPainter {
  const MiniPasta(this.cor);
  final CorPasta cor;

  static final _costas = Path()
    ..moveTo(24, 34)
    ..quadraticBezierTo(24, 20, 38, 20)
    ..lineTo(92, 20)
    ..cubicTo(104, 20, 106, 34, 120, 34)
    ..lineTo(182, 34)
    ..quadraticBezierTo(196, 34, 196, 48)
    ..lineTo(196, 152)
    ..quadraticBezierTo(196, 166, 182, 166)
    ..lineTo(38, 166)
    ..quadraticBezierTo(24, 166, 24, 152)
    ..close();
  static final _aba = Path()
    ..moveTo(18, 72)
    ..quadraticBezierTo(18, 58, 32, 58)
    ..lineTo(90, 58)
    ..cubicTo(106, 58, 108, 78, 126, 78)
    ..lineTo(188, 78)
    ..quadraticBezierTo(202, 78, 202, 92)
    ..lineTo(202, 156)
    ..quadraticBezierTo(202, 170, 188, 170)
    ..lineTo(32, 170)
    ..quadraticBezierTo(18, 170, 18, 156)
    ..close();
  static final _tudo = Path.combine(PathOperation.union, _costas, _aba);

  @override
  void paint(Canvas canvas, Size s) {
    // viewBox="14 12 192 156", centrado
    final e = (s.width / 192) < (s.height / 156) ? s.width / 192 : s.height / 156;
    canvas
      ..save()
      ..translate((s.width - 192 * e) / 2, (s.height - 156 * e) / 2)
      ..scale(e)
      ..translate(-14, -12)
      ..drawPath(
        _tudo.shift(Offset(0, 2 / e)),
        Paint()
          ..color = const Color.fromRGBO(30, 36, 60, .14)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 / e),
      )
      ..drawPath(_costas, Paint()..color = cor.fundo)
      ..drawPath(_aba, Paint()..color = cor.tinta.withValues(alpha: .8))
      ..drawPath(
        _aba,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color.fromRGBO(255, 255, 255, .6),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(MiniPasta v) => v.cor.id != cor.id;
}
