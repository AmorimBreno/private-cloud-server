import 'package:flutter/widgets.dart';

import '../../dados/entretenimento.dart';
import '../../movimento/pecas/pecas.dart';

/// O que as telas pedem a quem as reúne: abrir uma ficha, o calendário.
abstract class Palco {
  LojaEntretenimento get loja;

  /// Todo lugar de onde uma imagem pode partir, à vista ou não.
  final partidas = <PartidaState>{};

  /// Abre a ficha; com [de] (ou só o [lugar] na janela), a imagem viaja dali.
  void abre(String id, {PartidaState? de, Rect? lugar});

  /// Abre os lançamentos; com [id], pergunta em que dia lembrar daquela obra.
  void lancamentos({String? id, PartidaState? de});

  static Palco de(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PalcoEnt>()!.palco;
}

class PalcoEnt extends InheritedWidget {
  const PalcoEnt({super.key, required this.palco, required super.child});
  final Palco palco;

  @override
  bool updateShouldNotify(PalcoEnt old) => old.palco != palco;
}

/// De onde uma imagem parte e para onde volta. Enquanto ela viaja, este lugar
/// fica vazio.
class Partida extends StatefulWidget {
  const Partida({
    super.key,
    required this.id,
    required this.raio,
    this.cena = false,
    this.titulo,
    this.fonteTitulo = 0,
    required this.child,
  });
  final String id;
  final double raio;

  /// Mostra a cena 16:9, e não a capa.
  final bool cena;

  /// O título desenhado por cima da cena, que vira o cabeçalho da ficha.
  final GlobalKey? titulo;
  final double fonteTitulo;
  final Widget child;

  @override
  State<Partida> createState() => PartidaState();
}

class PartidaState extends State<Partida> {
  final _some = ValueNotifier<bool>(false);
  Palco? _palco;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _palco?.partidas.remove(this);
    _palco = context.getInheritedWidgetOfExactType<PalcoEnt>()?.palco;
    _palco?.partidas.add(this);
  }

  String get id => widget.id;
  double get raio => widget.raio;
  bool get cena => widget.cena;

  /// O lugar na janela, ou nulo se saiu da tela.
  Rect? get lugar => mounted ? retanguloGlobal(context) : null;

  /// Está numa tela que se vê (a outra vista fica guardada por baixo).
  bool get viva => mounted && TickerMode.valuesOf(context).enabled;

  Rect? get lugarDoTitulo => mounted ? retanguloGlobal(widget.titulo?.currentContext) : null;
  double get fonteTitulo => widget.fonteTitulo;

  bool get oculta => _some.value;
  set oculta(bool v) {
    if (mounted) _some.value = v;
  }

  @override
  void dispose() {
    _palco?.partidas.remove(this);
    _some.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Movido(repinta: _some, opacidade: () => _some.value ? 0 : 1, child: widget.child);
}
