import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../casca/fundo.dart';
import '../casca/janela.dart';
import '../casca/toque.dart';
import '../comum/comum.dart';
import '../movimento/pecas/base.dart';
import '../nucleo/nucleo.dart';
import 'arte.dart';
import 'pecas.dart';

/// Onde o último endereço fica; coleção fora de [Colecoes] não sai do aparelho.
const colecaoEntrada = 'entrada';
const idServidor = 'servidor';

enum _Campo { endereco, usuario, senha }

/// A entrada no servidor: primeiro o endereço, depois a conta.
class Entrar extends StatefulWidget {
  const Entrar({
    super.key,
    required this.conta,
    required this.documentos,
    required this.janela,
    required this.aoEntrar,
    this.aparelho,
  });
  final Conta conta;
  final Documentos documentos;
  final Janela janela;
  final VoidCallback aoEntrar;
  final String? aparelho;

  @override
  State<Entrar> createState() => _EntrarState();
}

class _EntrarState extends State<Entrar> with SingleTickerProviderStateMixin {
  late final _aparelho = widget.aparelho ?? Platform.localHostname;
  final _endereco = TextEditingController();
  final _usuario = TextEditingController();
  final _senha = TextEditingController();
  final _repete = TextEditingController();
  final _fEndereco = FocusNode(debugLabel: 'endereço');
  final _fUsuario = FocusNode(debugLabel: 'usuário');
  final _fSenha = FocusNode(debugLabel: 'senha');
  final _fRepete = FocusNode(debugLabel: 'repita');

  /// Nulo no passo do endereço.
  SituacaoServidor? _servidor;
  bool _criar = false;
  bool _ocupado = false;
  bool _pronto = false;
  bool _ve = false;

  _Campo? _erro;
  String? _mensagem;
  bool _senhaRecusada = false;
  int _tremidas = 0;

  // o visto verde, com uma folga para ser visto antes da casca
  late final _visto = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_lembra());
  }

  Future<void> _lembra() async {
    try {
      final d = await widget.documentos.le(colecaoEntrada, idServidor);
      final e = d?.corpo['endereco'];
      if (mounted && e is String && _endereco.text.isEmpty) {
        _endereco.value = TextEditingValue(
          text: e,
          selection: TextSelection.collapsed(offset: e.length),
        );
      }
    } on Object {
      // sem o lembrete, o campo começa vazio
    }
  }

  @override
  void dispose() {
    for (final c in [_endereco, _usuario, _senha, _repete]) {
      c.dispose();
    }
    for (final f in [_fEndereco, _fUsuario, _fSenha, _fRepete]) {
      f.dispose();
    }
    _visto.dispose();
    super.dispose();
  }

  void _falha(_Campo campo, [String? mensagem, bool senha = false]) {
    setState(() {
      _ocupado = false;
      _erro = campo;
      _mensagem = mensagem;
      _senhaRecusada = senha;
      _tremidas++;
    });
  }

  void _limpa() {
    if (_erro == null) return;
    setState(() {
      _erro = _mensagem = null;
      _senhaRecusada = false;
    });
  }

  static String _texto(ErroNucleo e) => switch (e.codigo) {
    CodigoErro.senhaErrada => 'Senha incorreta',
    CodigoErro.semConexao => 'Sem conexão com o servidor',
    CodigoErro.naoEncontrado => 'Servidor não encontrado',
    CodigoErro.jaExiste || CodigoErro.conflito => 'Este servidor já tem dono',
    CodigoErro.semEspaco => 'Sem espaço no servidor',
    CodigoErro.semPermissao => 'Sem permissão',
    // o motivo vem pronto do núcleo ou do servidor
    CodigoErro.recusado => e.mensagem.replaceFirst(RegExp(r'\.$'), ''),
    _ => 'Algo deu errado',
  };

  Future<void> _conecta({bool teclado = false}) async {
    if (_ocupado) return;
    final digitado = _endereco.text.trim();
    if (digitado.isEmpty) return _falha(_Campo.endereco);
    _limpa();
    setState(() => _ocupado = true);
    final SituacaoServidor s;
    try {
      s = await widget.conta.situacao(digitado);
    } on Object catch (e) {
      if (!mounted) return;
      _falha(_Campo.endereco, e is ErroNucleo ? _texto(e) : 'Algo deu errado');
      if (teclado) _fEndereco.requestFocus();
      return;
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _servidor = s;
      _criar = !s.temDono;
    });
    // o foco só segue quem está no teclado; com o mouse a tela fica limpa
    if (teclado) {
      _foca(_usuario.text.isEmpty ? _fUsuario : _fSenha);
    }
    unawaited(
      widget.documentos
          .grava(colecaoEntrada, idServidor, {'endereco': digitado})
          .then((_) {}, onError: (_) {}),
    );
  }

  /// Depois do quadro: o campo pode ainda não existir.
  void _foca(FocusNode f) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) f.requestFocus();
    });
  }

  /// O que o servidor exige de uma conta nova (ele conta em bytes).
  (_Campo, String)? _confere(String usuario) {
    final u = utf8.encode(usuario).length, s = utf8.encode(_senha.text).length;
    if (u < 3) return (_Campo.usuario, 'Usuário curto demais');
    if (u > 40) return (_Campo.usuario, 'Usuário longo demais');
    if (usuario.contains(RegExp(r'[\s@]'))) {
      return (_Campo.usuario, 'Usuário com espaço ou @');
    }
    if (s < 8) return (_Campo.senha, 'Senha curta demais');
    if (s > 256) return (_Campo.senha, 'Senha longa demais');
    if (_senha.text != _repete.text) {
      return (_Campo.senha, 'As senhas não são iguais');
    }
    return null;
  }

  Future<void> _entra({bool teclado = false}) async {
    final servidor = _servidor;
    if (_ocupado || _pronto || servidor == null) return;
    final usuario = _usuario.text.trim();
    if (_criar) {
      if (_confere(usuario) case (final campo, final m)?) {
        return _falha(campo, m);
      }
    } else {
      if (usuario.isEmpty) return _falha(_Campo.usuario);
      // a mesma senha recusada não vai de novo: só treme
      if (_senha.text.isEmpty || _senhaRecusada) {
        return _falha(_Campo.senha, 'Senha incorreta', _senhaRecusada);
      }
    }
    _limpa();
    setState(() => _ocupado = true);
    final pede = _criar ? widget.conta.cria : widget.conta.entra;
    try {
      await pede(
        servidor: servidor.endereco,
        usuario: usuario,
        senha: _senha.text,
        aparelho: _aparelho,
      );
    } on Object catch (e) {
      if (!mounted) return;
      final codigo = e is ErroNucleo ? e.codigo : null;
      // alguém criou o dono antes: o que resta é entrar
      if (_criar &&
          (codigo == CodigoErro.conflito || codigo == CodigoErro.jaExiste)) {
        _criar = false;
      }
      _falha(
        _Campo.senha,
        e is ErroNucleo ? _texto(e) : 'Algo deu errado',
        codigo == CodigoErro.senhaErrada,
      );
      if (teclado) _foca(_fSenha);
      return;
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _pronto = true;
    });
    if (calmo(context)) return widget.aoEntrar();
    await _visto.forward().orCancel.catchError((_) {});
    if (mounted) widget.aoEntrar();
  }

  void _volta() {
    if (_ocupado || _pronto) return;
    _limpa();
    setState(() {
      _servidor = null;
      _criar = false;
      _ve = false;
    });
  }

  /// Enter sem foco em nada faz o botão principal.
  KeyEventResult _tecla(FocusNode no, KeyEvent e) {
    if (e is! KeyDownEvent ||
        !no.hasPrimaryFocus ||
        (e.logicalKey != LogicalKeyboardKey.enter &&
            e.logicalKey != LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    unawaited(
      _servidor == null ? _conecta(teclado: true) : _entra(teclado: true),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Fundo(
    child: Focus(
      autofocus: true,
      skipTraversal: true,
      onKeyEvent: _tecla,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BarraDaJanela(janela: widget.janela),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 56),
                    child: Center(child: SizedBox(width: 360, child: _tudo())),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tudo() {
    final s = _servidor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 30,
      children: [
        Column(
          spacing: 14,
          children: [
            ArteServidor(ligado: s != null, buscando: _ocupado),
            Semantics(
              header: true,
              child: Linha(
                _criar ? 'Criar conta' : 'Meu drive',
                tamanho: 34,
                peso: 800,
                espaco: -.02,
              ),
            ),
          ],
        ),
        Sobe(
          key: ValueKey(s == null),
          child: s == null ? _passoEndereco() : _passoConta(s),
        ),
      ],
    );
  }

  /// O campo com a mensagem embaixo; treme quando o erro é dele.
  Widget _grupo(_Campo campo, Widget child) => Treme(
    vezes: _erro == campo ? _tremidas : 0,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        child,
        if (_erro == campo && _mensagem != null) MensagemDeErro(_mensagem!),
      ],
    ),
  );

  Widget _passoEndereco() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 18,
    children: [
      _grupo(
        _Campo.endereco,
        CampoDeEntrada(
          rotulo: 'Endereço do servidor',
          texto: _endereco,
          foco: _fEndereco,
          erro: _erro == _Campo.endereco,
          soLeitura: _ocupado,
          aoMudar: _limpa,
          aoEnviar: () => unawaited(_conecta(teclado: true)),
          fim: const Padding(
            padding: EdgeInsets.only(right: 15),
            child: Icone(iconeCasa, tamanho: 20, cor: Cores.apagado),
          ),
        ),
      ),
      BotaoPrincipal(
        rotulo: 'Conectar',
        ocupado: _ocupado,
        aoTocar: () => unawaited(_conecta()),
      ),
    ],
  );

  Widget _passoConta(SituacaoServidor s) {
    final parado = _ocupado || _pronto;
    void enviaSenha() {
      if (_criar) return _fRepete.requestFocus();
      _fSenha.requestFocus();
      unawaited(_entra(teclado: true));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        CartaoDoServidor(
          nome: s.nome,
          endereco: s.endereco.replaceFirst(RegExp(r'^https://'), ''),
          aoTrocar: parado ? null : _volta,
        ),
        _grupo(
          _Campo.usuario,
          CampoDeEntrada(
            rotulo: 'Usuário',
            texto: _usuario,
            foco: _fUsuario,
            erro: _erro == _Campo.usuario,
            soLeitura: parado,
            aoMudar: _limpa,
            aoEnviar: _fSenha.requestFocus,
          ),
        ),
        _grupo(
          _Campo.senha,
          CampoDeEntrada(
            rotulo: 'Senha',
            texto: _senha,
            foco: _fSenha,
            erro: _erro == _Campo.senha,
            oculto: !_ve,
            soLeitura: parado,
            aoMudar: _limpa,
            aoEnviar: enviaSenha,
            fim: Padding(
              padding: const EdgeInsets.only(right: 3),
              child: Botao(
                rotulo: 'Mostrar senha',
                ligado: _ve,
                tipo: TipoBotao.simples,
                corSobre: Cores.sobre,
                altura: 44,
                raio: 14,
                icone: const Icone(Icones.olho, traco: 1.9, cor: Cores.apagado),
                aoTocar: () => setState(() => _ve = !_ve),
              ),
            ),
          ),
        ),
        if (_criar)
          CampoDeEntrada(
            rotulo: 'Repita a senha',
            texto: _repete,
            foco: _fRepete,
            oculto: !_ve,
            soLeitura: parado,
            aoMudar: _limpa,
            aoEnviar: () {
              _fRepete.requestFocus();
              unawaited(_entra(teclado: true));
            },
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: BotaoPrincipal(
            rotulo: _criar ? 'Criar conta' : 'Entrar',
            ocupado: _ocupado,
            pronto: _pronto ? _visto : null,
            aoTocar: () => unawaited(_entra()),
          ),
        ),
        NomeDoAparelho(_aparelho),
      ],
    );
  }
}
