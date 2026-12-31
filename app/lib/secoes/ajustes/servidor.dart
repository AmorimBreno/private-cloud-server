import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../casca/servidor.dart';
import '../../casca/servidor_cartao.dart' show DesenhoServidor;
import '../../casca/toque.dart' show Linha;
import '../../comum/comum.dart';
import '../../comum/confirma.dart';
import '../../nucleo/nucleo.dart';
import 'pecas.dart';

/// A conta deste computador e o servidor em que ela mora.
class TelaServidor extends StatefulWidget {
  const TelaServidor(this.nucleo, this.fonte, {super.key});
  final Nucleo nucleo;
  final FonteServidor fonte;
  @override
  State<TelaServidor> createState() => _TelaServidorState();
}

class _TelaServidorState extends State<TelaServidor> {
  SituacaoServidor? _situacao;
  String? _erro;
  bool _vista = false;
  late final StreamSubscription<Sessao?> _ouve;

  Conta get _conta => widget.nucleo.conta;

  @override
  void initState() {
    super.initState();
    _ouve = _conta.observa().listen((_) => unawaited(_le()));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vista = TickerMode.valuesOf(context).enabled;
    if (vista && !_vista) unawaited(_le());
    _vista = vista;
  }

  @override
  void dispose() {
    unawaited(_ouve.cancel());
    super.dispose();
  }

  /// Sem resposta, a tela fica com o que já se sabia.
  Future<void> _le() async {
    final s = _conta.sessao;
    if (s == null) {
      if (mounted) setState(() => _situacao = null);
      return;
    }
    try {
      final r = await _conta.situacao(s.servidor);
      if (mounted) setState(() => _situacao = r);
    } on ErroNucleo {
      if (mounted) setState(() {});
    }
  }

  Future<void> _sai(EstadoServidor e) async {
    final n = widget.nucleo.sincronia.agora.pendentes;
    if (n > 0) {
      final sim = await confirma(
        context,
        arte: Padding(padding: const EdgeInsets.only(bottom: 8), child: _desenho(e)),
        titulo: 'Sair deste PC?',
        detalhe: n == 1 ? '1 mudança ainda não foi enviada.' : '$n mudanças ainda não foram enviadas.',
        acao: 'Sair',
      );
      if (!sim || !mounted) return;
    }
    String? erro;
    try {
      await _conta.sai();
    } on ErroNucleo catch (e) {
      erro = e.mensagem;
    }
    if (mounted) setState(() => _erro = erro);
  }

  static Widget _desenho(EstadoServidor e) => SizedBox(
    width: 84,
    height: 90,
    child: Transform.scale(
      scale: 1.448,
      alignment: Alignment.topLeft,
      child: Align(alignment: Alignment.topLeft, child: DesenhoServidor(e)),
    ),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.fonte,
    builder: (_, e, _) {
      final s = _conta.sessao;
      final endereco = s == null ? null : Uri.tryParse(s.servidor);
      final linhas = [
        if (s != null) ...[
          ('Endereço', endereco == null || endereco.host.isEmpty ? s.servidor : endereco.host),
          ('Usuário', s.usuario),
        ],
        if (_situacao case final x?) ('Versão do servidor', x.versao),
        if (s != null && e.usadoGb != null) ('Espaço usado', '${e.usadoTexto} de ${e.totalTexto} GB'),
      ];
      return PaginaAjustes(
        titulo: 'Servidor',
        filhos: [
          Cartao(
            filhos: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 22),
                child: Row(
                  spacing: 22,
                  children: [
                    ExcludeSemantics(child: _desenho(e)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Linha(_situacao?.nome ?? e.nome, tamanho: 20, peso: 800, espaco: -.01, corta: TextOverflow.ellipsis),
                          Linha(
                            e.conectado ? 'Conectado' : 'Não conectado',
                            tamanho: 14,
                            peso: 700,
                            cor: e.conectado ? const Color(0xff1f7a57) : Cores.apagado,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (linhas.isNotEmpty)
            Cartao(
              filhos: [
                for (final (i, (nome, valor)) in linhas.indexed)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: i == linhas.length - 1
                          ? null
                          : const Border(bottom: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(top: 15, bottom: i == linhas.length - 1 ? 15 : 16),
                      child: Row(
                        spacing: 16,
                        children: [
                          Linha(nome, tamanho: 15, cor: Cores.apagado),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Linha(valor, tamanho: 15, peso: 600, corta: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          if (_erro case final x?) Recado(x),
          if (s != null)
            Align(
              alignment: Alignment.centerLeft,
              child: BotaoAjuste(
                'Sair deste PC',
                altura: 48,
                cor: vermelho,
                desenho: const Icone(_sair, tamanho: 18, cor: vermelho),
                aoTocar: () => unawaited(_sai(e)),
              ),
            ),
        ],
      );
    },
  );
}

const _sair = DadoIcone(
  nome: 'sair',
  largura: 24,
  altura: 24,
  espessura: 2,
  formas: [
    Forma(
      'M10 4.5H6a1.5 1.5 0 0 0-1.5 1.5v12A1.5 1.5 0 0 0 6 19.5h4M15 8l4 4-4 4M19 12H9.5',
      tracado: Pintura(Papel.atual),
    ),
  ],
);
