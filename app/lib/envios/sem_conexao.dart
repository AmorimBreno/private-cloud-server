import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../casca/servidor.dart';
import '../casca/servidor_cartao.dart';
import '../casca/toque.dart' show Linha, PintorCaixa;
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../dados/conexao.dart';
import 'aviso.dart';
import 'icones.dart';
import 'painel_envios.dart' show NumeroGrande;
import 'pecas.dart';

/// O painel do servidor sem conexão: desde quando, o que cabe neste PC e a
/// fila do que mudou. Na volta, a fila sai em ordem.
class PainelSemConexao extends StatefulWidget {
  const PainelSemConexao({super.key, required this.loja, required this.servidor});
  final LojaConexao loja;
  final FonteServidor servidor;

  static const largura = 560.0;

  @override
  State<PainelSemConexao> createState() => _PainelSemConexaoState();
}

class _PainelSemConexaoState extends State<PainelSemConexao> {
  LojaConexao get _l => widget.loja;

  @override
  void initState() {
    super.initState();
    unawaited(_l.abre());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _l,
    builder: (_, _) {
      final n = _l.fila.length;
      return Padding(
        padding: const EdgeInsets.all(21),
        child: SizedBox(
          height: (n * 48.0).clamp(291, 336),
          child: Row(
            mainAxisSize: n == 0 ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 176, child: _lado()),
              if (n > 0) ...[
                const SizedBox(width: 26),
                Expanded(
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemExtent: 48,
                      itemCount: n,
                      itemBuilder: (_, i) => _Mudanca(
                        key: ValueKey(_l.fila[i].mudanca.id),
                        guardada: _l.fila[i],
                        feita: _l.fila[i].feita,
                        indo: _l.fila[i] == _l.indo,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _lado() {
    final sem = _l.sem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder(
          valueListenable: widget.servidor,
          builder: (_, e, _) => Row(
            spacing: 12,
            children: [
              DesenhoServidor(e.ligado(!sem), fora: sem),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Linha(
                        switch (_l.rede) {
                          Rede.sem => 'Sem conexão',
                          Rede.voltando => 'Sincronizando',
                          Rede.ligada => 'Conectado',
                        },
                        tamanho: 14,
                        peso: 800,
                      ),
                      Linha(
                        sem ? desdeQuando(_l.desde!, _l.agora()) : e.nome,
                        tamanho: 12,
                        cor: Cores.apagado,
                        corta: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Linha('NESTE PC', tamanho: 11, peso: 800, espaco: .1, cor: Cores.apagado),
        const SizedBox(height: 3),
        ..._disco(),
        const Spacer(),
        BotaoRedondo(
          rotulo: 'Tentar de novo',
          aoTocar: () => unawaited(_l.tenta()),
          child: Gira(
            anda: _l.trabalhando,
            child: Icone(IconesEnvios.gira, tamanho: 20, cor: const Color(0xffffffff)),
          ),
        ),
      ],
    );
  }

  /// Só os números do cache; antes deles, o espaço fica guardado.
  List<Widget> _disco() {
    final u = _l.uso;
    final usado = u == null ? 0 : u.arquivos + u.fixados;
    final (numero, unidade) = medida(usado);
    final limite = u == null ? ('', '') : medida(u.limite);
    // Enche de baixo para cima; o que ocupa algo aparece ao menos uma vez.
    final cheias = u == null || usado == 0 || u.limite <= 0 ? 0 : math.max(1, (usado / u.limite * 27).round()).clamp(0, 27);
    return [
      u == null ? const SizedBox(height: 44) : NumeroGrande(numero, unidade),
      SizedBox(
        height: 15,
        child: u == null
            ? null
            : Linha('/ ${limite.$1} ${limite.$2}', tamanho: 12, peso: 600, cor: Cores.apagado),
      ),
      const SizedBox(height: 14),
      for (var l = 2; l >= 0; l--)
        Padding(
          padding: EdgeInsets.only(bottom: l == 0 ? 0 : 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [for (var k = l * 9; k < l * 9 + 9; k++) casinha(k < cheias ? 0 : null, 16)],
          ),
        ),
    ];
  }

  /// "18,4" e "GB", na conta de 1024 do limite que a pessoa escolhe.
  static (String, String) medida(int bytes) {
    const gb = 1 << 30, mb = 1 << 20;
    if (bytes > 0 && bytes < gb) return ('${math.max(1, (bytes / mb).round())}', 'MB');
    final t = (bytes / gb).toStringAsFixed(1).replaceAll('.', ',');
    return (t.endsWith(',0') ? t.substring(0, t.length - 2) : t, 'GB');
  }
}

DadoIcone _icone(AcaoPendente a) => switch (a) {
  AcaoPendente.envia => IconesEnvios.sobe,
  AcaoPendente.grava || AcaoPendente.renomeia => IconesEnvios.lapis,
  AcaoPendente.cria => IconesEnvios.pasta,
  AcaoPendente.move => IconesEnvios.troca,
  AcaoPendente.copia => IconesEnvios.copia,
  AcaoPendente.apaga => IconesEnvios.lixo,
};

class _Mudanca extends StatelessWidget {
  const _Mudanca({super.key, required this.guardada, required this.feita, required this.indo});
  final Guardada guardada;
  final bool feita, indo;

  @override
  Widget build(BuildContext context) {
    final m = guardada.mudanca;
    return Semantics(
      container: true,
      label:
          '${guardada.nome}${m.onde.isEmpty ? '' : ', ${m.onde}'}, '
          '${feita
              ? 'enviada'
              : indo
              ? 'enviando'
              : 'esperando conexão'}',
      excludeSemantics: true,
      child: TweenAnimationBuilder(
        tween: ColorTween(end: feita ? Cores.apagado : Cores.tinta),
        duration: Duration(milliseconds: semMovimento(context) ? 0 : 300),
        curve: Curves.ease,
        builder: (_, cor, _) => Row(
          children: [
            CustomPaint(
              painter: const PintorCaixa(
                raio: 11,
                fundo: Color.fromRGBO(255, 255, 255, .75),
                sombra: Color.fromRGBO(30, 34, 50, .12),
                desfoque: 4,
                desce: 1,
              ),
              child: SizedBox.square(
                dimension: 36,
                child: Center(child: Icone(_icone(m.acao), tamanho: 18, cor: cor)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Linha(guardada.nome, tamanho: 14, peso: 600, cor: cor!, corta: TextOverflow.ellipsis),
                  if (m.onde.isNotEmpty)
                    Linha(m.onde, tamanho: 12, cor: Cores.apagado, corta: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox.square(
              dimension: 26,
              child: Center(
                child: feita
                    ? const Nasce(child: CertoVerde(lado: 24, icone: 15))
                    : indo
                    ? Gira(anda: true, child: Icone(IconesEnvios.gira, tamanho: 18))
                    : Icone(IconesEnvios.relogio, tamanho: 18, cor: Cores.apagado),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
