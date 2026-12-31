/// O que as vistas, a coluna do lado e as janelas do calendário dividem: o dia
/// à mostra, a vista, os avisos e o que está aberto por cima.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../dados/calendario.dart';
import '../datas.dart';
import '../tipos.dart';

enum Vista {
  mes('Mês'),
  semana('Semana'),
  dia('Dia'),
  agenda('Agenda');

  const Vista(this.nome);
  final String nome;

  /// O período que ela mostra em volta de [d].
  (String, String) per(String d) => switch (this) {
    dia => (d, d),
    semana => (mais(d, -diaSemana(d)), mais(d, 6 - diaSemana(d))),
    _ => ('${d.substring(0, 7)}-01', '${d.substring(0, 7)}-${z2(diasNoMes(d.substring(0, 7)))}'),
  };
}

/// Uma vista na tela, para quem está fora dela.
abstract interface class VistaViva {
  /// Leva ao dia. Já à mostra, o número dele dá um pulinho.
  void vai(String d);

  /// Lugar do dia na janela, para o que nasce dele. Nulo: fora da tela.
  Rect? lugarDoDia(String d);

  /// Lugar do cartão na janela; e a marca dele, para esconder.
  (Rect, String)? lugar(String id);

  /// Esconde o cartão desta marca enquanto outro está no lugar dele.
  void esconde(String? marca);

  /// Um pulinho no cartão que se veio buscar.
  void acena(String id);
  void foca();
}

class Aviso {
  Aviso(this.texto, {this.desfaz, this.todos});
  final String texto;
  final VoidCallback? desfaz;
  final MudarTodos? todos;
}

/// O que a janela por cima mostra.
sealed class Pedido {
  Pedido(this.de);

  /// De onde ela nasce, na janela.
  final Rect? de;
}

class PedeEspia extends Pedido {
  PedeEspia(this.id, super.de, {this.cheio = false});
  final String id;

  /// O cartão de onde ela sai já é o cheio: a janela encaixa em cima dele.
  final bool cheio;
}

class PedeCria extends Pedido {
  PedeCria(super.de, {required this.d, this.df, this.h, this.hf, this.tipo = 'evento'});
  final String d, tipo;
  final String? df, h, hf;
}

/// Uma folha pequena (menu, escolha de data) presa a um retângulo da janela.
class Folha {
  Folha(this.de, this.monta, {this.rotulo = '', this.largura, this.emCima = false});
  final Rect de;
  final Widget Function(BuildContext, VoidCallback fecha) monta;
  final String rotulo;
  final double? largura;
  final bool emCima;
}

const _ela = {'reuniao', 'viagem', 'conta', 'encomenda', 'consulta', 'compras'};

class ControleCalendario extends ChangeNotifier {
  ControleCalendario(this.loja) : d = Agora.hoje, _vendo = Vista.mes.per(Agora.hoje) {
    janela.addListener(() {
      if (janela.value is! PedeCria) rascunho.value = null;
    });
  }

  final LojaCalendario loja;
  Vista vista = Vista.mes;

  /// O dia escolhido: a vista está em volta dele.
  String d;

  /// A vista que está na frente. Quem a monta se põe aqui.
  VistaViva? viva;

  /// Na agenda o que está à mostra anda com a rolagem.
  (String, String) _vendo;
  (String, String) get vendo => _vendo;
  bool get temHoje => _vendo.$1.compareTo(Agora.hoje) <= 0 && _vendo.$2.compareTo(Agora.hoje) >= 0;

  final aviso = ValueNotifier<Aviso?>(null);
  final janela = ValueNotifier<Pedido?>(null);
  final rascunho = ValueNotifier<Evento?>(null);
  final folhas = ValueNotifier<List<Folha>>(const []);
  final buscando = ValueNotifier<bool>(false);

  void Function(String id)? aoAbrirPagina;

  /// A hora do topo ao sair da grade e quando foi: trocar de dia para semana
  /// logo em seguida mantém a altura.
  (double, DateTime)? saiuDaGrade;

  /// Troca de vista, de dia, ou dos dois. [quieto]: foi a própria vista que
  /// andou, e ela não precisa ir a lugar nenhum.
  void vai({Vista? vista, String? d, bool quieto = false}) {
    final mudaVista = vista != null && vista != this.vista, mudaDia = d != null && d != this.d;
    if (mudaDia) this.d = d;
    if (mudaVista) {
      this.vista = vista;
      janela.value = null;
      folhas.value = const [];
    }
    if (mudaVista || mudaDia || !quieto) _vendo = this.vista.per(this.d);
    if (!quieto && !mudaVista && d != null) viva?.vai(d);
    if (mudaVista || mudaDia) notifyListeners();
  }

  /// A agenda diz o que está à mostra.
  void mostra(String a, String z) {
    if (_vendo == (a, z)) return;
    _vendo = (a, z);
    notifyListeners();
  }

  String _passo(int s) {
    switch (vista) {
      case Vista.dia:
        return mais(d, s);
      case Vista.semana:
        return mais(d, 7 * s);
      case _:
        final m = mesMais(d.substring(0, 7), s);
        return Agora.hoje.startsWith(m) ? Agora.hoje : '$m-01';
    }
  }

  void anterior() => vai(d: _passo(-1));
  void seguinte() => vai(d: _passo(1));
  void hoje() => vai(d: Agora.hoje);

  // ---- por cima

  /// Vai ao dia do evento e, quando a vista chegar lá, abre a janela dele.
  void busca(Evento e) {
    vai(d: e.d);
    _tBusca?.cancel();
    _tBusca = Timer(const Duration(milliseconds: 360), () {
      viva?.acena(e.id);
      janela.value = PedeEspia(e.id, viva?.lugar(e.id)?.$1 ?? viva?.lugarDoDia(e.d));
    });
  }

  Timer? _tBusca;

  /// Pedir de novo o mesmo cartão fecha.
  void espia(Evento e, {Rect? de, bool cheio = false}) => janela.value = switch (janela.value) {
    PedeEspia(:final id) when id == e.id => null,
    _ => PedeEspia(e.id, de, cheio: cheio),
  };

  void cria({required String d, String? df, String? h, String? hf, String tipo = 'evento', Rect? de}) =>
      janela.value = PedeCria(de ?? viva?.lugarDoDia(d), d: d, df: df, h: h, hf: hf, tipo: tipo);

  /// O botão Novo: hoje, se estiver à mostra, na próxima hora cheia.
  void nova([String tipo = 'evento']) {
    final dia = temHoje ? Agora.hoje : d;
    final t = tipoEvento(tipo);
    final m = ((Agora.minuto + 5) / 60).ceil() * 60;
    cria(
      d: dia,
      h: t.dia ? null : (dia == Agora.hoje ? hora(m > 1380 ? 1380 : m) : '09:00'),
      tipo: tipo,
    );
  }

  bool abre(Evento e) {
    final f = aoAbrirPagina, id = e.nid;
    if (f == null || id == null) return false;
    janela.value = null;
    f(id);
    return true;
  }

  void abreFolha(Folha f) => folhas.value = [...folhas.value, f];
  void fechaFolha([Folha? f]) {
    final l = folhas.value;
    if (l.isEmpty) return;
    final i = f == null ? l.length - 1 : l.indexOf(f);
    if (i >= 0) folhas.value = l.sublist(0, i);
  }

  // ---- fazer, dizendo o que foi feito

  void avisa(String texto, [VoidCallback? desfaz]) =>
      aviso.value = Aviso(texto, desfaz: desfaz, todos: loja.ultima);

  static String _a(Evento e, String t) => '${e.t.nome} $t${_ela.contains(e.tipo) ? 'a' : 'o'}';

  void apaga(Evento e, {bool comNome = false}) {
    if (e.fixo) return;
    if (janela.value case PedeEspia(:final id) when id == e.id) janela.value = null;
    final desfaz = loja.apaga(e);
    avisa(comNome ? '“${e.titulo}” apagado' : _a(e, 'apagad'), desfaz);
  }

  Evento? duplica(Evento e) {
    final p = e.pagina;
    if (p == null) return null;
    final novo = loja.cria(
      tipo: e.tipo,
      titulo: p.tituloCru,
      d: e.perna == 'volta' ? (Quando.le(_cru(p))?.d ?? e.d) : e.d,
      h: e.perna == 'volta' ? Quando.le(_cru(p))?.h : e.h,
      df: Quando.le(_cru(p))?.df == null ? null : (e.ocor == null ? Quando.le(_cru(p))!.df : e.df),
      hf: Quando.le(_cru(p))?.hf == null ? e.hf : (e.perna != null ? Quando.le(_cru(p))!.hf : e.hf),
      ev: {...e.ev},
      base: p.base,
      doc: p.blocos.isEmpty ? null : p.blocos,
      cor: p.cor,
    );
    avisa(_a(e, 'duplicad'), () => loja.apaga(novo, todas: true));
    return novo;
  }

  Object? _cru(Pagina p) {
    if (p.corpo['quando'] != null) return p.corpo['quando'];
    return p.props.values.where((v) => Quando.le(v) != null).firstOrNull;
  }

  /// Volta data e hora como estavam: o desfazer de arrastar e esticar.
  VoidCallback volta(Evento antes) {
    final p = antes.pagina!, q = antes.ocor == null ? Quando.le(_cru(p))! : Quando(antes.d, h: antes.h, df: antes.df, hf: antes.hf);
    final ev = {'chega': antes.texto('chega'), 'voltaChega': antes.texto('voltaChega')};
    return () {
      final e = loja.evento(antes.id) ?? loja.evento(antes.nid);
      if (e != null) loja.muda(e, d: q.d, h: q.h, df: q.df, hf: q.hf, ev: antes.perna == null ? null : ev);
    };
  }

  @override
  void dispose() {
    _tBusca?.cancel();
    for (final n in [aviso, janela, rascunho, folhas, buscando]) {
      n.dispose();
    }
    super.dispose();
  }
}
