import 'package:flutter/widgets.dart';

/// Guarda as páginas montadas para ir e voltar sem recomeçar.
///
/// A atual e as [limite] − 1 mais recentes ficam na árvore. Quem não é a atual
/// não é pintada, não recebe toque nem foco e fica com os relógios parados:
/// custa memória, não processador. A mais antiga sai da árvore e volta pelo
/// que guardou no [PageStorage] (rolagem) e na loja (dados).
class ControlePaginas extends ChangeNotifier {
  ControlePaginas(this._atual, {this.limite = 3, this.frente}) : _ordem = [_atual];
  final int limite;

  /// As que têm preferência para ficar quando passa do limite.
  final bool Function(String id)? frente;
  String _atual;
  final List<String> _ordem;

  String get atual => _atual;

  /// Da mais antiga para a mais recente.
  List<String> get montadas => List.unmodifiable(_ordem);

  void vai(String id) {
    if (id == _atual) return;
    _atual = id;
    _ordem
      ..remove(id)
      ..add(id);
    _apara();
    notifyListeners();
  }

  /// Monta [id] fora da vista, para a entrada já encontrar tudo pronto.
  void prepara(String id) {
    if (_ordem.contains(id)) return;
    _ordem.insert(_ordem.length - 1, id);
    _apara();
    notifyListeners();
  }

  /// A página não volta mais (a aba fechou): sai da árvore já.
  void tira(String id) {
    if (id != _atual && _ordem.remove(id)) notifyListeners();
  }

  /// O sistema pediu memória: fica só a página à vista.
  void encolhe() {
    if (_ordem.length == 1) return;
    _ordem.removeWhere((x) => x != _atual);
    notifyListeners();
  }

  void _apara() {
    while (_ordem.length > limite) {
      final i = _ordem.indexWhere((x) => x != _atual && !(frente?.call(x) ?? false));
      _ordem.removeAt(i < 0 ? 0 : i);
    }
  }
}

class PilhaPaginas extends StatefulWidget {
  const PilhaPaginas({super.key, required this.controle, required this.monta});
  final ControlePaginas controle;
  final Widget Function(BuildContext, String id) monta;

  @override
  State<PilhaPaginas> createState() => _PilhaPaginasState();
}

class _PilhaPaginasState extends State<PilhaPaginas>
    with WidgetsBindingObserver {
  final _guarda = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() => widget.controle.encolhe();

  @override
  Widget build(BuildContext context) => PageStorage(
    bucket: _guarda,
    child: ListenableBuilder(
      listenable: widget.controle,
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          // Ordem fixa por nome: trocar de página não reposiciona elementos.
          for (final id in [...widget.controle.montadas]..sort())
            _Guardada(
              key: ValueKey(id),
              avista: id == widget.controle.atual,
              child: RepaintBoundary(
                child: KeyedSubtree(
                  key: PageStorageKey(id),
                  child: widget.monta(context, id),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Guardada extends StatelessWidget {
  const _Guardada({super.key, required this.avista, required this.child});
  final bool avista;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !avista,
    child: TickerMode(
      enabled: avista,
      child: ExcludeFocus(excluding: !avista, child: child),
    ),
  );
}
