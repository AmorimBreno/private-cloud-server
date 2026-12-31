import 'dart:math' as math;

import 'package:flutter/rendering.dart';

/// Onde está cada item dentro da rolagem, sem perguntar a widget nenhum.
///
/// Os índices seguem a tela: primeiro os itens da pasta, depois os recentes.
/// Serve à lista virtual, ao laço, ao teclado e ao arraste.
class Medidas {
  Medidas({
    required this.largura,
    required this.grade,
    required this.total,
    required this.pastas,
    this.grupos = const [],
  }) {
    final n = ((largura + 8) / 173).floor();
    colunas = grade ? math.max(1, n) : 1;
    passo = grade ? (largura + 8) / colunas : largura;
    fimItens = total == 0 ? topo : _yLinha(linhas) - (grade ? 12 : 2);
    var y = fimItens + 18;
    for (final g in grupos) {
      _recentes.add(y + 32);
      y += 32 + g * 46 - 2 + 14;
    }
    altura = (grupos.isEmpty ? (total == 0 ? topo : fimItens) : y - 14) + 16;
  }

  static const topo = 20.0, esquerda = 16.0, direita = 18.0;
  static const pastaAlta = 188.9, arquivoAlto = 168.9, linhaAlta = 50.0, recenteAlto = 44.0;

  final double largura;
  final bool grade;
  final int total;

  /// Quantos dos primeiros itens são pastas: na grade, a linha delas é maior.
  final int pastas;

  /// Quantas linhas tem cada grupo de recentes.
  final List<int> grupos;
  late final int colunas;
  late final double passo;
  late final double fimItens;
  late final double altura;
  final List<double> _recentes = [];

  double get larguraItem => grade ? passo - 8 : largura;
  int get linhas => (total + colunas - 1) ~/ colunas;
  late final int _altas = (pastas + colunas - 1) ~/ colunas;
  int get quantos => total + grupos.fold(0, (a, b) => a + b);

  /// O topo da linha [l], contando a margem de cima.
  double _yLinha(int l) => grade
      ? topo + math.min(l, _altas) * (pastaAlta + 12) + math.max(0, l - _altas) * (arquivoAlto + 12)
      : topo + l * (linhaAlta + 2);

  int _linhaEm(double y) {
    final d = y - topo;
    if (!grade) return (d / (linhaAlta + 2)).floor();
    final t = _altas * (pastaAlta + 12);
    return d < t ? (d / (pastaAlta + 12)).floor() : _altas + ((d - t) / (arquivoAlto + 12)).floor();
  }

  Rect caixa(int i) {
    if (i < total) {
      final l = i ~/ colunas;
      final alto = !grade
          ? linhaAlta
          : i < pastas
          ? pastaAlta
          : arquivoAlto;
      return Rect.fromLTWH(esquerda + (i % colunas) * passo, _yLinha(l), larguraItem, alto);
    }
    var k = i - total;
    for (var g = 0; g < grupos.length; g++) {
      if (k < grupos[g]) return Rect.fromLTWH(esquerda, _recentes[g] + k * 46, largura, recenteAlto);
      k -= grupos[g];
    }
    return Rect.zero;
  }

  /// O item sob um ponto do conteúdo; -1 no vazio.
  int em(Offset p) {
    for (final i in cruzam(Rect.fromCenter(center: p, width: .01, height: .01))) {
      return i;
    }
    return -1;
  }

  /// Os itens que a caixa [r] toca, em ordem.
  Iterable<int> cruzam(Rect r) sync* {
    if (total > 0 && r.top < fimItens) {
      final a = math.max(0, _linhaEm(r.top)), b = math.min(linhas - 1, _linhaEm(r.bottom));
      for (var l = a; l <= b; l++) {
        for (var i = l * colunas; i < math.min(total, (l + 1) * colunas); i++) {
          if (caixa(i).overlaps(r)) yield i;
        }
      }
    }
    if (r.bottom > fimItens) {
      for (var i = total; i < quantos; i++) {
        if (caixa(i).overlaps(r)) yield i;
      }
    }
  }

  /// O vizinho de [i] pelo teclado.
  int vizinho(int i, AxisDirection d) {
    if (quantos == 0) return -1;
    if (i < 0) return 0;
    if (i >= total) {
      final j = switch (d) {
        AxisDirection.up => i - 1,
        AxisDirection.down => i + 1,
        _ => i,
      };
      return j.clamp(0, quantos - 1);
    }
    switch (d) {
      case AxisDirection.left:
        return grade ? math.max(0, i - 1) : i;
      case AxisDirection.right:
        return grade ? math.min(total - 1, i + 1) : i;
      case AxisDirection.up:
        return i - colunas < 0 ? i : i - colunas;
      case AxisDirection.down:
        if (i + colunas < total) return i + colunas;
        if (i ~/ colunas < linhas - 1) return total - 1;
        return total < quantos ? total : i;
    }
  }
}

/// As mesmas contas para a lista virtual do Flutter (sem a margem de cima).
class DelegadoGrade extends SliverGridDelegate {
  const DelegadoGrade(this.m);
  final Medidas m;
  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => _Desenho(m);
  @override
  bool shouldRelayout(DelegadoGrade v) =>
      v.m.largura != m.largura || v.m.pastas != m.pastas || v.m.total != m.total || v.m.grade != m.grade;
}

class _Desenho extends SliverGridLayout {
  const _Desenho(this.m);
  final Medidas m;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      math.max(0, m._linhaEm(scrollOffset + Medidas.topo)) * m.colunas;
  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      math.max(0, m._linhaEm(scrollOffset + Medidas.topo) + 1) * m.colunas - 1;
  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    final c = m.caixa(index);
    return SliverGridGeometry(
      scrollOffset: c.top - Medidas.topo,
      crossAxisOffset: c.left - Medidas.esquerda,
      mainAxisExtent: c.height,
      crossAxisExtent: c.width,
    );
  }

  @override
  double computeMaxScrollOffset(int childCount) => m.fimItens - Medidas.topo;
}
