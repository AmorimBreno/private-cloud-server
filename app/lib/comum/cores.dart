import 'dart:ui';

/// As cores que se repetem no design. Uma cor só entra aqui se mais de uma
/// tela usa; o resto fica na própria tela.
abstract final class Cores {
  static const tinta = Color(0xff16181d);
  static const tinta2 = Color(0xff22252d);
  static const apagado = Color(0xff575d69);
  static const icone2 = Color(0xffa7abb5);
  static const fundo = Color(0xffe8e9ed);
  static const painel = Color.fromRGBO(255, 255, 255, .62);
  static const contorno = Color.fromRGBO(255, 255, 255, .9);
  static const menu = Color.fromRGBO(255, 255, 255, .78);
  static const sobre = Color.fromRGBO(22, 24, 29, .07);
  static const linha = Color.fromRGBO(22, 24, 29, .1);
  static const sombra = Color.fromRGBO(30, 34, 50, 1);
  static const escuroSobre = Color(0xff2a2d36);
  static const perigo = Color(0xffc93b32);
  static const perigoTexto = Color(0xffb3261e);
}
