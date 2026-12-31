import 'package:flutter/widgets.dart';

import '../../comum/cores.dart';
import '../../comum/tipo.dart';
import '../../dados/arquivos.dart';
import 'previa.dart';
import 'textos.dart';

/// O painel da direita: capa, nome, onde está e os dados do arquivo escolhido.
class Propriedades extends StatefulWidget {
  const Propriedades({super.key, required this.loja, required this.item});
  final LojaArquivos loja;
  final ItemArquivo item;

  @override
  State<Propriedades> createState() => _PropriedadesState();
}

class _PropriedadesState extends State<Propriedades> {
  String _onde = '';
  List<AtividadeArquivo> _atividade = const [];

  @override
  void initState() {
    super.initState();
    _busca();
  }

  @override
  void didUpdateWidget(Propriedades v) {
    super.didUpdateWidget(v);
    if (identical(v.item, widget.item)) return;
    if (v.item.id != widget.item.id) _atividade = const [];
    _busca();
  }

  Future<void> _busca() async {
    final i = widget.item, l = widget.loja;
    try {
      final t = i.pai.isEmpty ? const <ItemArquivo>[] : await l.nucleo.arquivos.trilha(i.fonte, i.pai);
      final a = await l.atividade?.call(i) ?? const <AtividadeArquivo>[];
      if (!mounted || widget.item.id != i.id) return;
      setState(() {
        _onde = ['Início', for (final p in t) p.nome].join(' › ');
        _atividade = a;
      });
    } on ErroNucleo {
      // Sem o caminho, o resto do painel continua valendo.
    }
  }

  static final _nome = figtree(16, peso: 700), _titulo = figtree(14, peso: 700);
  static final _texto = figtree(12), _claro = figtree(12, cor: Cores.apagado), _forte = figtree(12, peso: 700);

  @override
  Widget build(BuildContext context) {
    final i = widget.item, t = tamanhoPrevia(i) * 1.45;
    final agora = widget.loja.agora();
    final linhas = [
      ('Tipo', especie(i)),
      ('Tamanho', tamanho(i.tamanho)),
      ('Modificado', data(i.mudadoEm, agora)),
      if (medidas(i) case final m?) ('Dimensões', m),
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Propriedades',
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(17, 16, 16, 16),
          child: Column(
            spacing: 14,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color.fromRGBO(22, 24, 29, .045),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SizedBox(
                  height: 180,
                  child: Center(
                    child: Previa(
                      key: ValueKey(i.id),
                      nucleo: widget.loja.nucleo,
                      item: i,
                      tamanho: t,
                      raio: 12,
                      sombra: const (6, 12, .18),
                    ),
                  ),
                ),
              ),
              Column(
                spacing: 2,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [Text(i.nome, style: _nome), Text(_onde, style: _claro)],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Propriedades', style: _titulo),
                  const SizedBox(height: 6),
                  for (final (k, v) in linhas)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        spacing: 12,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(k, style: _claro),
                          Expanded(child: Text(v, textAlign: TextAlign.right, style: _texto)),
                        ],
                      ),
                    ),
                ],
              ),
              if (_atividade.isNotEmpty)
                Column(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Transform.translate(offset: const Offset(0, 4), child: Text('Atividade', style: _titulo)),
                    for (final a in _atividade)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [Text(a.texto, style: _forte), Text(data(a.quando, agora), style: _claro)],
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
