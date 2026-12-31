import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// O que o cartão do servidor mostra no lugar do disco: sem conexão, fila
/// saindo, versões para escolher.
@immutable
class AvisoServidor {
  const AvisoServidor({required this.estado, this.numero, this.texto = '', this.conectado = false, this.aoTocar});

  /// "Sem conexão".
  final String estado;

  /// "5" e "mudanças guardadas". Sem número, só o texto.
  final int? numero;
  final String texto;
  final bool conectado;

  /// No lugar de abrir o painel.
  final ValueChanged<BuildContext>? aoTocar;

  @override
  bool operator ==(Object other) =>
      other is AvisoServidor &&
      other.estado == estado &&
      other.numero == numero &&
      other.texto == texto &&
      other.conectado == conectado;
  @override
  int get hashCode => Object.hash(estado, numero, texto, conectado);
}

/// O aviso e o painel que ele abre, no lugar do painel do servidor.
@immutable
class AcessoAviso {
  const AcessoAviso({required this.aviso, required this.rotulo, required this.largura, required this.painel});

  /// Nulo: o cartão é o de sempre.
  final ValueListenable<AvisoServidor?> aviso;
  final String rotulo;
  final double largura;
  final WidgetBuilder painel;
}
