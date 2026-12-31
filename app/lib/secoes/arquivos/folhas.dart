import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../comum/comum.dart';
import '../../nucleo/nucleo.dart';
import 'aberto.dart';
import 'documentos.dart';
import 'figurinhas.dart' show SombraFora;
import 'previa.dart';
import 'textos.dart';
import 'tocador.dart';

/// O miolo do visualizador para arquivos que não são foto.
class Folha extends StatelessWidget {
  const Folha({super.key, required this.aberto});
  final Aberto aberto;

  @override
  Widget build(BuildContext context) {
    final a = aberto, i = a.item;
    if (a.erro.isNotEmpty) return _Recado(a.erro);
    if (a.ehVideo) return _Video(a);
    if (a.ehAudio) return _Audio(a);
    if (a.pdf case final d?) return _Pdf(d);
    return switch (a.conteudo) {
      null => const SizedBox.shrink(),
      Linhas(:final linhas) => _Codigo(linhas),
      Paragrafos(:final textos) => _Texto(i.nome, textos),
      Tabela(:final linhas) => _Planilha(linhas),
      Pacote(:final itens) => _Zip(itens),
      SemVista() => Center(
        child: Previa(nucleo: a.loja.nucleo, item: i, tamanho: tamanhoPrevia(i) * 1.45, raio: 12, sombra: const (6, 12, .18)),
      ),
    };
  }
}

class _Recado extends StatelessWidget {
  const _Recado(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(liveRegion: true, child: Text(texto, style: figtree(14, cor: Cores.apagado))),
  );
}

BoxDecoration _papel(double raio) => BoxDecoration(
  color: const Color(0xffffffff),
  borderRadius: BorderRadius.circular(raio),
  boxShadow: const [BoxShadow(offset: Offset(0, 8), blurRadius: 24, color: Color.fromRGBO(30, 34, 50, .12))],
);
const _risco = BorderSide(color: Color.fromRGBO(22, 24, 29, .08));

class _Pdf extends StatelessWidget {
  const _Pdf(this.documento);
  final PdfDocument documento;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = math.min(420.0, c.maxWidth * .78);
      return ListView.builder(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        itemCount: documento.pages.length,
        itemBuilder: (_, i) {
          final p = documento.pages[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Center(
              child: Container(
                width: w,
                height: w * p.height / p.width,
                decoration: _papel(8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: PdfPageView(document: documento, pageNumber: i + 1, decoration: const BoxDecoration()),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _Texto extends StatelessWidget {
  const _Texto(this.nome, this.textos);
  final String nome;
  final List<String> textos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = math.min(420.0, c.maxWidth * .78);
      return SingleChildScrollView(
        padding: const EdgeInsets.only(top: 22, bottom: 30),
        child: Center(
          child: Container(
            width: w,
            constraints: BoxConstraints(minHeight: w * 11 / 8.5),
            padding: EdgeInsets.symmetric(vertical: w * .07, horizontal: w * .08),
            decoration: _papel(8),
            child: Text(textos.join('\n\n'), style: figtree(13, altura: 1.5)),
          ),
        ),
      );
    },
  );
}

/// Papel de largura cheia com linhas virtuais.
class _Rolo extends StatelessWidget {
  const _Rolo({required this.quantos, required this.linha, this.larguraMinima = 0, this.dentro = EdgeInsets.zero});
  final int quantos;
  final Widget Function(int) linha;
  final double larguraMinima;
  final EdgeInsets dentro;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = math.max(c.maxWidth, larguraMinima + 40);
      final lista = CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
            sliver: DecoratedSliver(
              decoration: _papel(12),
              sliver: SliverPadding(
                padding: dentro,
                sliver: SliverList.builder(
                  itemCount: quantos,
                  itemBuilder: (_, i) => linha(i),
                ),
              ),
            ),
          ),
        ],
      );
      return w == c.maxWidth
          ? lista
          : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: w, child: lista));
    },
  );
}

class _Codigo extends StatelessWidget {
  const _Codigo(this.linhas);
  final List<String> linhas;
  static TextStyle _letra(Color c) => TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: const ['Menlo', 'DejaVu Sans Mono', 'monospace'],
    fontSize: 13,
    height: 1.7,
    color: c,
  );

  @override
  Widget build(BuildContext context) => _Rolo(
    quantos: linhas.length,
    dentro: const EdgeInsets.symmetric(vertical: 14),
    linha: (i) {
      final t = linhas[i], s = t.trimLeft();
      final nota = s.startsWith('#') || s.startsWith('//');
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            SizedBox(
              width: linhas.length < 1000 ? 24 : 36,
              child: Text('${i + 1}', textAlign: TextAlign.right, style: _letra(Cores.icone2)),
            ),
            Expanded(
              child: Text(t.replaceAll('\t', '    '), style: _letra(nota ? Cores.apagado : Cores.tinta)),
            ),
          ],
        ),
      );
    },
  );
}

class _Planilha extends StatelessWidget {
  const _Planilha(this.linhas);
  final List<List<String>> linhas;

  @override
  Widget build(BuildContext context) {
    final n = linhas.first.length;
    return _Rolo(
      quantos: linhas.length,
      larguraMinima: math.max(560, n * 110),
      linha: (i) => DecoratedBox(
        decoration: BoxDecoration(
          color: i == 0 ? const Color(0xfff1ecfb) : null,
          borderRadius: i == 0 ? const BorderRadius.vertical(top: Radius.circular(12)) : null,
          border: const Border(bottom: _risco),
        ),
        child: Row(
          children: [
            for (final (k, v) in linhas[i].indexed)
              Expanded(
                flex: k == 0 ? 14 : 10,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                  child: Text(
                    v,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: k == 0 ? TextAlign.left : TextAlign.right,
                    style: figtree(13, peso: i == 0 ? 700 : 400),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Zip extends StatelessWidget {
  const _Zip(this.itens);
  final List<(String, int)> itens;

  @override
  Widget build(BuildContext context) => _Rolo(
    quantos: itens.length,
    linha: (i) => Container(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
      decoration: const BoxDecoration(border: Border(bottom: _risco)),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Text(
              itens[i].$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: figtree(14, peso: 600),
            ),
          ),
          Text(tamanho(itens[i].$2), style: figtree(12, cor: Cores.apagado)),
        ],
      ),
    ),
  );
}

/// Tocar e pausar.
class BotaoTocar extends StatelessWidget {
  const BotaoTocar(this.t, {super.key, required this.lado, required this.desenho, required this.fundo, required this.sombra});
  final Tocador t;
  final double lado, desenho;
  final Color fundo;
  final SombraFora sombra;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: t.tocando,
    builder: (context, toca, _) => Clicavel(
      rotulo: toca ? 'Pausar' : 'Reproduzir',
      aoTocar: t.alterna,
      escala: .94,
      construtor: (_, _) => CustomPaint(
        painter: sombra,
        child: Container(
          width: lado,
          height: lado,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fundo),
          child: Icone(toca ? Icones.casca61 : Icones.casca62, tamanho: desenho, cor: Cores.tinta),
        ),
      ),
    ),
  );
}

class _Video extends StatelessWidget {
  const _Video(this.a);
  final Aberto a;

  @override
  Widget build(BuildContext context) {
    final t = a.tocador;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (t == null)
          CapaCheia(nucleo: a.loja.nucleo, item: a.item, ajuste: BoxFit.cover)
        else ...[
          t.imagem(BoxFit.contain) ?? const SizedBox(),
          Positioned(
            left: 12,
            right: 12,
            bottom: 50,
            height: 48,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color.fromRGBO(255, 255, 255, .82),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xffffffff)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 14, 0),
                child: Row(
                  spacing: 12,
                  children: [
                    BotaoTocar(
                      t,
                      lado: 38,
                      desenho: 18,
                      fundo: const Color(0xffffffff),
                      sombra: const SombraFora(19, 1, 4, .14),
                    ),
                    Expanded(child: _Barra(t)),
                    ValueListenableBuilder(
                      valueListenable: t.duracao,
                      builder: (_, d, _) => Text(tempo(d), style: figtree(12, peso: 600, cor: Cores.apagado)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra(this.t);
  final Tocador t;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => t.leva((d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0)),
      child: SizedBox(height: 38, child: CustomPaint(painter: _PintaBarra(t.parte))),
    ),
  );
}

class _PintaBarra extends CustomPainter {
  const _PintaBarra(this.parte) : super(repaint: parte);
  final ValueNotifier<double> parte;
  @override
  void paint(Canvas canvas, Size s) {
    RRect r(double w) => RRect.fromLTRBR(0, s.height / 2 - 2.5, w, s.height / 2 + 2.5, const Radius.circular(3));
    canvas
      ..drawRRect(r(s.width), Paint()..color = const Color.fromRGBO(22, 24, 29, .14))
      ..drawRRect(r(s.width * parte.value), Paint()..color = Cores.tinta);
  }

  @override
  bool shouldRepaint(_PintaBarra v) => v.parte != parte;
}

class _Audio extends StatelessWidget {
  const _Audio(this.a);
  final Aberto a;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const CustomPaint(size: Size(42 * 9 - 4, 120), painter: _Barras()),
      const SizedBox(height: 22),
      if (a.tocador case final t?)
        BotaoTocar(
          t,
          lado: 56,
          desenho: 22,
          fundo: const Color.fromRGBO(255, 255, 255, .72),
          sombra: const SombraFora(28, 2, 8, .1),
        )
      else
        const SizedBox(height: 56),
    ],
  );
}

class _Barras extends CustomPainter {
  const _Barras();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xff9d7fdc);
    for (var k = 0; k < 42; k++) {
      final h = 14 + math.sin(k * .7 + 1).abs() * 92;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(k * 9.0, (s.height - h) / 2, 5, h), const Radius.circular(3)),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Barras v) => false;
}

/// A foto (ou o quadro do vídeo) no tamanho da vista: a miniatura da grade
/// aparece na hora, a cópia reduzida entra por cima e o original por último.
class CapaCheia extends StatelessWidget {
  const CapaCheia({super.key, required this.nucleo, required this.item, required this.ajuste, this.original, this.lado = 2048});
  final Nucleo nucleo;
  final ItemArquivo item;
  final BoxFit ajuste;

  /// Caminho do arquivo inteiro; nulo mostra a cópia.
  final String? original;

  /// Até quantos pixels o original é decodificado.
  final int lado;

  @override
  Widget build(BuildContext context) {
    Widget de(ImageProvider p) => Image(
      image: p,
      fit: ajuste,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    final deitada = (item.largura ?? 3) >= (item.altura ?? 2);
    return Stack(
      fit: StackFit.expand,
      children: [
        de(ImagemMiniatura.de(nucleo, item, lado: 320, prioridade: 3)),
        de(ImagemMiniatura.de(nucleo, item, lado: Aberto.reduzida, prioridade: 2)),
        if (original case final c?)
          de(
            ResizeImage(
              FileImage(File(c)),
              width: deitada ? lado : null,
              height: deitada ? null : lado,
              policy: ResizeImagePolicy.fit,
            ),
          ),
      ],
    );
  }
}
