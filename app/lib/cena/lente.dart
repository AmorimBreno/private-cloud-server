import 'dart:math' as math;

double prende(double v, double a, double b) => v < a
    ? a
    : v > b
    ? b
    : v;
double mistura(double a, double b, double t) => a + (b - a) * t;
double suave(double t) {
  t = prende(t, 0, 1);
  return t * t * (3 - 2 * t);
}

/// Sai e chega sem tranco.
double jerkMinimo(double t) {
  t = prende(t, 0, 1);
  return t * t * t * (10 - 15 * t + 6 * t * t);
}

double sino(double t) {
  final s = math.sin(math.pi * prende(t, 0, 1));
  return s * s;
}

/// A lente da estante. As duas vistas (todas as prateleiras e a prateleira
/// aberta) olham pela mesma câmera; na geral ela só está mais longe.
class Lente {
  Lente(this.w, this.h) {
    final baixo = h < 680;
    final hw = math.min(.53 * h, w * .46);
    final fs = _r(math.min(math.min(h * .066, w * .05), 68));
    final tt = baixo ? 55.0 : _r(math.max(66, h * .083));
    final pr = baixo ? 6.0 : 14.0, eb = baixo ? 12.0 : 22.0;
    frente = _r(h * .044);
    base = h - 48 - pr - (baixo ? 8 : 16) - 66 - eb - 8 - frente;
    livro = _r(math.min(hw, base - (tt + fs * 1.14 + 22 + (baixo ? 12 : 20))));
    foco = livro * 4.6;
    chao = _r(livro * 1.13);
    horizonte = base - chao;
    zFrente = foco * (1 - chao / (chao + frente));
    zFundo = livro * .72;
    cx = _r(w / 2);
    letra = fs;
    alturaDosTitulos = tt;
    alturaDosControles = base + frente + 8 + eb;
    margemDaRegua = pr;
  }
  final double w;
  final double h;

  /// Tampo visível na frente dos livros.
  late final double frente;

  /// Linha de base da prateleira aberta.
  late final double base;

  /// Altura de um livro na prateleira aberta.
  late final double livro;

  /// Distância focal em pixels.
  late final double foco;

  /// Altura do olho acima do tampo.
  late final double chao;
  late final double horizonte;
  late final double zFrente;
  late final double zFundo;
  late final double cx;

  /// Tamanho da letra dos títulos da prateleira aberta.
  late final double letra;

  /// Onde começam os títulos e os controles de leitura, contados de cima.
  late final double alturaDosTitulos;
  late final double alturaDosControles;

  /// Da régua da fileira até embaixo.
  late final double margemDaRegua;
}

double _r(double v) => (v + .5).floorToDouble();
double arredonda(double v) => _r(v);
