import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/icones.dart';
import '../../nucleo/nucleo.dart';
import '../../vidro/pasta.dart';

/// Só foto e vídeo com miniatura aparecem como imagem; o resto é desenho.
bool temFoto(ItemLixeira i) => i.hash != null && (i.item == TipoItem.imagem || i.item == TipoItem.video);

/// A miniatura por cima da cor que segura o lugar dela.
class FotoLixeira extends StatelessWidget {
  const FotoLixeira({super.key, required this.nucleo, required this.item, required this.tamanho, required this.raio});
  final Nucleo nucleo;
  final ItemLixeira item;
  final Size tamanho;
  final double raio;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(raio),
    child: ColoredBox(
      color: const Color(0xffe4e6ee),
      child: Image(
        image: ImagemMiniatura(nucleo, Arquivos.servidor, item.id, lado: 160, versao: item.hash ?? ''),
        width: tamanho.width,
        height: tamanho.height,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => SizedBox.fromSize(size: tamanho),
      ),
    ),
  );
}

/// Os dois tons de cada cor de pasta nas listas do design.
(Color, Color) _tons(Map<String, Object?> estilo) => switch (estilo['color']) {
  'azul' => (const Color(0xff2f63c6), const Color(0xff8fb7f3)),
  'rosa' => (const Color(0xffc2356d), const Color(0xfff5a3c1)),
  'amarelo' => (const Color(0xffc98d0a), const Color(0xffffd96a)),
  final id => switch (CorPasta.todas.firstWhere((c) => c.id == id, orElse: () => CorPasta.vidro)) {
    final c => (c.fundo, c.tinta),
  },
};

/// A cor da barra da folha, por tipo.
Color _barra(ItemLixeira i) => switch (i.tipo) {
  TipoLixo.nota || TipoLixo.caderno => const Color(0xff9d7fdc),
  TipoLixo.tabela => const Color(0xff2cada8),
  TipoLixo.arquivo => switch (i.item) {
    TipoItem.pdf => const Color(0xffec6655),
    TipoItem.planilha => const Color(0xff33b57c),
    TipoItem.audio => const Color(0xff9d7fdc),
    TipoItem.compactado => const Color(0xffefb91f),
    _ => const Color(0xff5b97ee),
  },
};

/// O ícone de 30 da linha: foto, pasta ou folha.
class IconeLixeira extends StatelessWidget {
  const IconeLixeira({super.key, required this.nucleo, required this.item});
  final Nucleo nucleo;
  final ItemLixeira item;

  static const _sombra = [BoxShadow(color: Color.fromRGBO(30, 34, 50, .14), offset: Offset(0, 1), blurRadius: 2.6)];

  @override
  Widget build(BuildContext context) {
    if (item.item == TipoItem.pasta) {
      final (escura, clara) = _tons(item.estilo);
      return Icone(Icones.pasta, tamanho: 30, cor: escura, cor2: clara);
    }
    final foto = temFoto(item);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: foto ? null : const Color(0xffffffff),
        borderRadius: BorderRadius.circular(8),
        boxShadow: _sombra,
      ),
      child: SizedBox.square(
        dimension: 30,
        child: foto
            ? FotoLixeira(nucleo: nucleo, item: item, tamanho: const Size(30, 30), raio: 8)
            : Center(child: CustomPaint(size: const Size(18, 18), painter: _Folha(_barra(item)))),
      ),
    );
  }
}

class _Folha extends CustomPainter {
  const _Folha(this.cor);
  final Color cor;

  @override
  void paint(Canvas canvas, Size s) {
    void barra(double y, double w, double h, Color c) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(1, y, w, h), Radius.circular(h / 2)),
      Paint()..color = c,
    );
    const linha = Color.fromRGBO(22, 24, 29, .2);
    barra(1.5, 8, 3, cor);
    barra(7, 16, 2, linha);
    barra(10.8, 16, 2, linha);
    barra(14.6, 10, 2, linha);
  }

  @override
  bool shouldRepaint(_Folha v) => v.cor != cor;
}

/// Até três cartões em leque sobre a pergunta, as fotos primeiro.
class LequeLixeira extends StatelessWidget {
  const LequeLixeira({super.key, required this.nucleo, required this.itens});
  final Nucleo nucleo;
  final List<ItemLixeira> itens;

  @override
  Widget build(BuildContext context) {
    final tres = itens.where(temFoto).take(3).toList();
    if (tres.length < 3) tres.addAll(itens.where((i) => !temFoto(i)).take(3 - tres.length));
    // (deslocamento x, y, giro em graus); o do meio é desenhado por último
    const esquerda = (-30.0, 0.0, -10.0), direita = (30.0, 0.0, 10.0), meio = (0.0, -4.0, -1.0);
    final cartas = switch (tres) {
      [final a, final b, final c] => [(a, esquerda), (c, direita), (b, meio)],
      [final a, final b] => [(a, esquerda), (b, direita)],
      _ => [for (final a in tres) (a, meio)],
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: 150,
        height: 84,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, (x, y, giro)) in cartas)
              Positioned(
                left: 43 + x,
                top: 8 + y,
                child: Transform.rotate(angle: giro * math.pi / 180, child: _carta(i)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _carta(ItemLixeira i) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffffffff),
      borderRadius: BorderRadius.circular(10),
      boxShadow: const [BoxShadow(color: Color.fromRGBO(30, 34, 50, .18), offset: Offset(0, 4), blurRadius: 7.8)],
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        width: 56,
        height: 64,
        child: temFoto(i)
            ? FotoLixeira(nucleo: nucleo, item: i, tamanho: const Size(56, 64), raio: 6)
            : Center(child: IconeLixeira(nucleo: nucleo, item: i)),
      ),
    ),
  );
}
