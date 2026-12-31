import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/campo.dart';
import '../../comum/dica.dart';
import '../../comum/tipo.dart';
import '../../dados/conexao.dart';
import '../../envios/marca_item.dart';
import '../../movimento/pecas/pecas.dart';
import '../../vidro/pasta.dart';
import '../item_pasta.dart';
import 'item_arquivo.dart';
import 'previa.dart';
import 'quadro.dart';
import 'secao.dart';
import 'textos.dart';

/// O lugar [indice] da pasta, na grade ou na lista. Escuta o quadro e só se
/// refaz quando algo dele muda.
class Celula extends StatefulWidget {
  const Celula({super.key, required this.secao, required this.quadro, required this.indice, required this.grade});
  final SecaoArquivos secao;
  final QuadroArquivos quadro;
  final int indice;
  final bool grade;

  @override
  State<Celula> createState() => _CelulaState();
}

class _CelulaState extends State<Celula> {
  late Listenable _fontes;
  Object? _visto;
  PelePasta? _pele;
  ItemArquivo? _peleDe;

  Listenable _ouve() => Listenable.merge([
    widget.quadro,
    widget.quadro.selecao,
    widget.secao.peles,
    widget.secao.envios?.pastas,
    widget.secao.conexao?.marcas,
  ])
    ..addListener(_mudou);

  @override
  void initState() {
    super.initState();
    _fontes = _ouve();
    _visto = _olha();
  }

  (String, ItemArquivo)? get _item => widget.quadro.em(widget.indice);

  Object? _olha() {
    final x = _item, q = widget.quadro;
    if (x == null) return null;
    return (
      x.$2,
      q.selecao.tem(x.$1),
      q.selecao.anelEm(widget.indice),
      q.renomeando == x.$1,
      q.alvo == widget.indice,
      _peleAgora(x.$2),
      _envio(x.$2),
      _conexao?.fora(x.$2) ?? false,
      _conexao?.espera(x.$2) ?? false,
    );
  }

  LojaConexao? get _conexao => widget.secao.conexao;

  (int, int)? _envio(ItemArquivo i) => i.ehPasta ? widget.secao.envios?.daPasta(i.id) : null;

  /// A pele só troca quando uma miniatura dela chegou.
  PelePasta? _peleAgora(ItemArquivo i) {
    if (!i.ehPasta || !widget.grade) return null;
    final n = widget.secao.peles.de(i), v = _pele;
    if (v != null &&
        identical(_peleDe, i) &&
        n.papel1 == v.papel1 &&
        n.papel2 == v.papel2 &&
        n.papel3 == v.papel3) {
      return v;
    }
    _peleDe = i;
    return _pele = n;
  }

  void _mudou() {
    if (!mounted) return;
    final n = _olha();
    if (n == _visto) return;
    setState(() => _visto = n);
  }

  @override
  void didUpdateWidget(Celula v) {
    super.didUpdateWidget(v);
    if (v.quadro != widget.quadro) {
      _fontes.removeListener(_mudou);
      _fontes = _ouve();
    }
    _visto = _olha();
  }

  @override
  void dispose() {
    _fontes.removeListener(_mudou);
    super.dispose();
  }

  Widget? _marca(ItemArquivo i) => MarcaItem.tem(_conexao, i) ? MarcaItem(conexao: _conexao, item: i) : null;

  @override
  Widget build(BuildContext context) {
    final x = _item;
    if (x == null) return CustomPaint(painter: _Espera(widget.grade));
    final (chave, i) = x;
    final q = widget.quadro, s = q.selecao;
    final escolhido = s.tem(chave), cursor = s.anelEm(widget.indice);
    final campo = q.renomeando == chave
        ? CampoNome(item: i, grade: widget.grade, aoTerminar: (n) => q.terminaNome(i, n))
        : null;
    final Widget corpo;
    if (!widget.grade) {
      corpo = LinhaArquivo(
        nucleo: widget.secao.nucleo,
        item: i,
        escolhido: escolhido || q.alvo == widget.indice,
        cursor: cursor,
        nome: campo,
        envio: _envio(i),
        marca: _marca(i),
      );
    } else if (i.ehPasta) {
      corpo = ItemPasta(
        nome: i.nome,
        itens: i.itens,
        pele: _pele ?? _peleAgora(i)!,
        escolhida: escolhido,
        recebe: q.alvo == widget.indice,
        cursor: cursor,
        rotulo: campo,
        envio: _envio(i),
        aoVerEnvio: () => widget.secao.envios?.viuPasta(i.id),
      );
    } else {
      corpo = LadrilhoArquivo(
        nucleo: widget.secao.nucleo,
        item: i,
        escolhido: escolhido,
        cursor: cursor,
        nome: campo,
        marca: _marca(i),
      );
    }
    return KeyedSubtree(
      key: ValueKey(chave),
      child: SemanticaItem(
        secao: widget.secao,
        quadro: q,
        indice: widget.indice,
        item: i,
        escolhido: escolhido,
        editando: campo != null,
        envio: _envio(i),
        child: _conexao == null ? corpo : Apagado(fora: _conexao!.fora(i), child: corpo),
      ),
    );
  }
}

/// O nome e as ações de um item para o leitor de tela; a dica com o nome
/// inteiro quando ele não cabe na linha.
class SemanticaItem extends StatelessWidget {
  const SemanticaItem({
    super.key,
    required this.secao,
    required this.quadro,
    required this.indice,
    required this.item,
    required this.escolhido,
    this.editando = false,
    this.envio,
    required this.child,
  });
  final SecaoArquivos secao;
  final QuadroArquivos quadro;
  final int indice;
  final ItemArquivo item;
  final bool escolhido, editando;
  final (int, int)? envio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (editando) return child;
    final conta = switch (envio) {
      (final f, final t) when f < t => 'enviando, $f de $t',
      _ => item.ehPasta && item.itens != null ? itens(item.itens!) : null,
    };
    final w = Semantics(
      button: true,
      selected: escolhido,
      label: '${item.nome}${conta == null ? '' : ', $conta'}${MarcaItem.texto(secao.conexao, item)}',
      excludeSemantics: true,
      onTap: () => escolhido && item.ehPasta ? secao.abre(item) : quadro.escolhe(indice),
      child: child,
    );
    return item.nome.length > 20 ? Dica(item.nome, child: w) : w;
  }
}

class _Espera extends CustomPainter {
  const _Espera(this.grade);
  final bool grade;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color.fromRGBO(22, 24, 29, .045);
    final r = grade
        ? Rect.fromCenter(center: Offset(s.width / 2, 74), width: 86, height: 113)
        : Rect.fromLTWH(20, s.height / 2 - 17, 26, 34);
    canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(grade ? 8 : 5)), p);
  }

  @override
  bool shouldRepaint(_Espera v) => v.grade != grade;
}

/// O campo no lugar do nome: Enter grava, Esc desiste, sair grava.
class CampoNome extends StatefulWidget {
  const CampoNome({super.key, required this.item, required this.grade, required this.aoTerminar});
  final ItemArquivo item;
  final bool grade;
  final ValueChanged<String?> aoTerminar;

  @override
  State<CampoNome> createState() => _CampoNomeState();
}

class _CampoNomeState extends State<CampoNome> {
  late final _texto = TextEditingController(text: widget.item.nome);
  late final _foco = FocusNode(debugLabel: 'renomear', onKeyEvent: _tecla);
  bool _fim = false;

  @override
  void initState() {
    super.initState();
    final n = widget.item.nome, p = widget.item.ehPasta ? -1 : n.lastIndexOf('.');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _foco
        ..requestFocus()
        ..addListener(() {
          if (!_foco.hasFocus) _termina(_texto.text);
        });
      // Como no Explorer: o final do nome fica fora da marca.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _texto.selection = TextSelection(baseOffset: 0, extentOffset: p > 0 ? p : n.length);
      });
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    _termina(null);
    return KeyEventResult.handled;
  }

  void _termina(String? nome) {
    if (_fim) return;
    _fim = true;
    widget.aoTerminar(nome);
  }

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 16.9,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.grade ? 6 : 0),
      child: CustomPaint(
        painter: const _FundoCampo(),
        child: CampoTexto(
          rotulo: 'Nome',
          controller: _texto,
          focusNode: _foco,
          estilo: figtree(13, peso: 500, altura: 1.3),
          aoEnviar: _termina,
        ),
      ),
    ),
  );
}

class _FundoCampo extends CustomPainter {
  const _FundoCampo();
  @override
  void paint(Canvas canvas, Size s) => canvas.drawRRect(
    RRect.fromLTRBR(-5, -2, s.width + 5, s.height + 2, const Radius.circular(6)),
    Paint()..color = const Color.fromRGBO(255, 255, 255, .88),
  );
  @override
  bool shouldRepaint(_FundoCampo v) => false;
}

/// Entrada em fila (`tiA`): sobe 14 px e aparece, 32 ms depois do anterior.
class Entra extends StatelessWidget {
  const Entra({super.key, required this.ordem, required this.relogio, required this.child});
  final int ordem;

  /// Em ms desde a chegada.
  final ValueNotifier<double> relogio;
  final Widget child;

  static const dura = 11 * 32 + 420.0;

  double get _v => curvaPadrao.transform(((relogio.value - (ordem < 11 ? ordem : 11) * 32) / 420).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => Movido(
    repinta: relogio,
    opacidade: () => _v,
    transforma: (_) => _v == 1 ? null : matrizCss(dy: 14 * (1 - _v)),
    child: child,
  );
}

/// Uma linha dos recentes.
class LinhaRecente extends StatefulWidget {
  const LinhaRecente({
    super.key,
    required this.secao,
    required this.quadro,
    required this.indice,
    required this.item,
    required this.quando,
  });
  final SecaoArquivos secao;
  final QuadroArquivos quadro;
  final int indice;
  final ItemArquivo item;
  final String quando;

  @override
  State<LinhaRecente> createState() => _LinhaRecenteState();
}

class _LinhaRecenteState extends State<LinhaRecente> {
  String _lugar = '';
  static final _claro = figtree(13, cor: const Color(0xff575d69)), _nome = figtree(13, peso: 500), _forte = figtree(13, peso: 700);

  String get _chave => 'r:${widget.item.id}';

  @override
  void initState() {
    super.initState();
    _acha();
  }

  @override
  void didUpdateWidget(LinhaRecente v) {
    super.didUpdateWidget(v);
    if (v.item.pai != widget.item.pai) _acha();
  }

  Future<void> _acha() async {
    final p = widget.item.pai;
    var n = 'Início';
    if (p.isNotEmpty) {
      try {
        n = (await widget.secao.nucleo.arquivos.item(widget.item.fonte, p)).nome;
      } on ErroNucleo {
        n = '';
      }
    }
    if (mounted && n != _lugar) setState(() => _lugar = n);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.quadro.selecao, widget.quadro, widget.secao.conexao?.marcas]),
    builder: (context, _) {
      final i = widget.item, q = widget.quadro, escolhido = q.selecao.tem(_chave);
      final campo = q.renomeando == _chave
          ? CampoNome(item: i, grade: false, aoTerminar: (n) => q.terminaNome(i, n))
          : null;
      return SemanticaItem(
        secao: widget.secao,
        quadro: q,
        indice: widget.indice,
        item: i,
        escolhido: escolhido,
        editando: campo != null,
        child: FundoItem(
          escolhido: escolhido,
          raio: 12,
          passa: true,
          cursor: q.selecao.anelEm(widget.indice),
          child: Apagado(
            fora: widget.secao.conexao?.fora(i) ?? false,
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: _colunas([
              Row(
                spacing: 12,
                children: [
                  Previa(
                    nucleo: widget.secao.nucleo,
                    item: i,
                    tamanho: const Size(30, 30),
                    raio: 8,
                    sombra: const (1, 2, .14),
                  ),
                  Expanded(
                    child: campo ?? Text(i.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: escolhido ? _forte : _nome),
                  ),
                ],
              ),
              Text(_lugar, maxLines: 1, overflow: TextOverflow.ellipsis, style: _claro),
              Text(widget.quando, maxLines: 1, style: _claro),
              Text(tamanho(i.tamanho), maxLines: 1, textAlign: TextAlign.right, style: _claro),
              Align(alignment: Alignment.centerLeft, child: MarcaItem(conexao: widget.secao.conexao, item: i)),
            ]),
          ),
          ),
        ),
      );
    },
  );

  static Widget _colunas(List<Widget> c) => Row(
    spacing: 10,
    children: [
      Expanded(flex: 24, child: c[0]),
      Expanded(flex: 12, child: c[1]),
      Expanded(flex: 10, child: c[2]),
      SizedBox(width: 72, child: c[3]),
      SizedBox(width: 24, child: c[4]),
    ],
  );
}
