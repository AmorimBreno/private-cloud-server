import 'package:flutter/widgets.dart';

import '../../dados/anotacoes.dart';
import 'pecas.dart';

enum Parte { casa, rapidas, pasta }

/// Em que parte das Anotações a pessoa está.
@immutable
class Onde {
  const Onde(this.t, [this.id, this.div]);
  const Onde.casa() : this(Parte.casa);
  final Parte t;

  /// O caderno, e a divisória escolhida nele.
  final String? id, div;
  String? get pasta => div ?? id;
  String get chave => id ?? t.name;

  @override
  bool operator ==(Object other) => other is Onde && other.t == t && other.id == id && other.div == div;
  @override
  int get hashCode => Object.hash(t, id, div);
}

/// O que a tela sabe fazer. A seção (menu Novo, barra lateral) chama por aqui.
abstract class TelaDasNotas {
  void vai(Onde q);
  void abre(String id);
  void nova({bool rapida});
  void criaCaderno();

  /// Fecha a nota ou a nota rápida que estiver aberta. `false`: não havia.
  bool fecha();
}

/// Onde a pessoa está, dividido entre a página e a barra lateral.
class NavegaNotas extends ChangeNotifier {
  NavegaNotas(this.loja);
  final LojaAnotacoes loja;
  Onde onde = const Onde.casa();
  String? aberta;
  final abertos = <String>{};
  TelaDasNotas? tela;

  /// Os cadernos e linhas que recebem uma nota solta em cima.
  final alvos = <AlvoNotaState>{};

  void poe({Onde? onde, String? aberta, bool fecha = false}) {
    this.onde = onde ?? this.onde;
    if (fecha || aberta != null) this.aberta = aberta;
    final n = loja.nota(this.aberta);
    if (n != null) abertos.addAll(loja.caminho(n.pasta).map((p) => p.id));
    if (this.onde.div != null) abertos.add(this.onde.id!);
    notifyListeners();
  }

  /// O alvo debaixo do ponto. Os da grade ficam por cima dos da barra.
  AlvoNotaState? alvoEm(Offset p) {
    for (final a in alvos) {
      if (a.mounted && lugarDe(a.context).contains(p)) return a;
    }
    return null;
  }

  AlvoNotaState? alvoDe(String? id, {bool caderno = true}) {
    for (final a in alvos) {
      if (a.mounted && a.widget.id == id && (a.widget.caderno == caderno)) return a;
    }
    return null;
  }
}

/// Um lugar que recebe notas. [construtor] sabe se há uma em cima.
class AlvoNota extends StatefulWidget {
  const AlvoNota({super.key, required this.navega, required this.id, this.caderno = false, required this.construtor});
  final NavegaNotas navega;

  /// Nulo: tira do caderno.
  final String? id;

  /// É um caderno desenhado, que abre a capa.
  final bool caderno;
  final Widget Function(BuildContext, AlvoNotaState) construtor;
  @override
  State<AlvoNota> createState() => AlvoNotaState();
}

class AlvoNotaState extends State<AlvoNota> {
  bool recebe = false;

  /// A folha que entrou e espera a capa fechar por cima.
  Widget? folha;
  final cadernoAqui = GlobalKey();

  void poe({bool? recebe, Widget? folha, bool semFolha = false}) {
    if (!mounted) return;
    setState(() {
      this.recebe = recebe ?? this.recebe;
      this.folha = semFolha ? null : folha ?? this.folha;
    });
  }

  @override
  void initState() {
    super.initState();
    widget.navega.alvos.add(this);
  }

  @override
  void didUpdateWidget(AlvoNota old) {
    super.didUpdateWidget(old);
    if (old.navega != widget.navega) {
      old.navega.alvos.remove(this);
      widget.navega.alvos.add(this);
    }
  }

  @override
  void dispose() {
    widget.navega.alvos.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.construtor(context, this);
}
