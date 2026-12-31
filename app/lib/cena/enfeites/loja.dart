/// A loja dos enfeites vivos: o que a estante usa.
library;

import 'dart:ui';

import '../enfeite_contrato.dart';
import 'baleia.dart';
import 'base.dart';
import 'estatua.dart';
import 'gato.dart';
import 'globo.dart';
import 'luminaria.dart';
import 'moedas.dart';
import 'planta.dart';
import 'relogio.dart';
import 'retrato.dart';
import 'xicara.dart';

class LojaDosEnfeites implements LojaDeEnfeites {
  const LojaDosEnfeites();

  static final Map<String, EnfeiteVivo Function({bool calmo})> _especies = {
    'gato': Gato.new,
    'estatua': Estatua.new,
    'relogio': Relogio.new,
    'planta': Planta.new,
    'globo': Globo.new,
    'luminaria': Luminaria.new,
    'xicara': Xicara.new,
    'retrato': Retrato.new,
    'baleia': Baleia.new,
    'moedas': Moedas.new,
  };

  static final _modelos = <String, (String, Size)>{};

  (String, Size) _sobre(String nome) => _modelos[nome] ??= () {
    final e = _especies[nome]!();
    final s = (e.rotulo, e.tamanho);
    e.solta();
    return s;
  }();

  @override
  List<String> get nomes => _especies.keys.toList(growable: false);

  @override
  String rotulo(String nome) => _sobre(nome).$1;

  @override
  Size tamanho(String nome) => _sobre(nome).$2;

  @override
  Enfeite? cria(String nome, {bool calmo = false}) =>
      _especies[nome]?.call(calmo: calmo)?..comeca();
}
