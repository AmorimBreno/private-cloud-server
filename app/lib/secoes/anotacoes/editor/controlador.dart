import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../dados/anotacoes.dart' show Doc, Mapa;
import 'blocos.dart';
import 'rico.dart';

/// Um ponto do documento: o bloco e a posição no texto dele.
@immutable
class Pos implements Comparable<Pos> {
  const Pos(this.b, [this.o = 0]);
  final int b, o;
  @override
  int compareTo(Pos p) => b == p.b ? o - p.o : b - p.b;
  @override
  bool operator ==(Object other) => other is Pos && other.b == b && other.o == o;
  @override
  int get hashCode => b * 1000003 + o;
}

class _Passo {
  _Passo(this.i, this.antes, this.depois, this.selAntes, this.selDepois, this.grupo, this.hora);
  final int i;
  final List<Bloco> antes;
  List<Bloco> depois;
  final (Pos, Pos)? selAntes;
  (Pos, Pos)? selDepois;
  final String? grupo;
  int hora;
}

/// O documento aberto: blocos, seleção e desfazer. Toda mudança passa por
/// [_poe], que troca uma faixa de blocos e guarda como ela era.
class Editor extends ChangeNotifier {
  Editor(Doc doc, {this.aoMudar}) : blocos = leBlocos(doc) {
    if (blocos.isEmpty) blocos.add(Bloco(Tb.p));
  }

  final List<Bloco> blocos;
  final VoidCallback? aoMudar;

  /// Onde a seleção começou e onde ela está agora.
  Pos? base, ponta;

  /// Marcas ligadas sem seleção: valem para o próximo texto.
  int? pendente;

  /// Muda quando blocos entram, saem ou trocam de tipo.
  int estrutura = 0;

  /// Muda a cada edição: o que depende do texto inteiro se refaz por aqui.
  int versao = 0;

  Doc get doc => gravaBlocos(blocos);

  final _feitos = <_Passo>[], _desfeitos = <_Passo>[];
  final _relogio = Stopwatch()..start();
  bool get podeDesfazer => _feitos.isNotEmpty;
  bool get podeRefazer => _desfeitos.isNotEmpty;

  // ---- seleção
  bool get temPonto => ponta != null;
  bool get vazia => base == ponta;
  Pos get ini => base!.compareTo(ponta!) <= 0 ? base! : ponta!;
  Pos get fim => base!.compareTo(ponta!) <= 0 ? ponta! : base!;

  /// O bloco com o cursor, se é de texto.
  Bloco? get atual => ponta == null || ponta!.b >= blocos.length ? null : blocos[ponta!.b];
  bool get noAtomo => vazia && atual != null && !atual!.temTexto;

  void seleciona(Pos b, [Pos? p]) {
    base = _cabe(b);
    ponta = _cabe(p ?? b);
    pendente = null;
    _quebra = true;
    notifyListeners();
  }

  void solta() {
    if (ponta == null) return;
    base = ponta = null;
    pendente = null;
    notifyListeners();
  }

  void tudo() => seleciona(const Pos(0), Pos(blocos.length - 1, blocos.last.r.n));

  Pos _cabe(Pos p) {
    final b = p.b.clamp(0, blocos.length - 1);
    return Pos(b, blocos[b].temTexto ? p.o.clamp(0, blocos[b].r.n) : 0);
  }

  /// A faixa selecionada dentro do bloco [i]; nula se ele está fora.
  (int, int)? faixaEm(int i) {
    if (ponta == null || vazia || i < ini.b || i > fim.b) return null;
    return (i == ini.b ? ini.o : 0, i == fim.b ? fim.o : blocos[i].r.n);
  }

  /// Os blocos tocados pela seleção.
  Iterable<int> get tocados => ponta == null ? const [] : [for (var i = ini.b; i <= fim.b; i++) i];

  // ---- a única porta de escrita
  bool _quebra = false;

  void _poe(int i, int n, List<Bloco> novos, {Pos? base, Pos? ponta, String? grupo}) {
    final antes = blocos.sublist(i, i + n);
    novos = [...novos];
    // Ninguém fica mais recuado do que o de cima permite.
    int teto(Bloco? a) => a == null ? 0 : a.lista ? a.fundo + 1 : a.fundo;
    Bloco? cima = i == 0 ? null : blocos[i - 1];
    for (var k = 0; k < novos.length; k++) {
      if (novos[k].fundo > teto(cima)) novos[k] = novos[k].com(fundo: teto(cima));
      cima = novos[k];
    }
    while (i + n < blocos.length && blocos[i + n].fundo > teto(cima)) {
      antes.add(blocos[i + n]);
      cima = blocos[i + n].com(fundo: teto(cima));
      novos.add(cima);
      n++;
    }
    if (blocos.length - n + novos.length == 0) novos.add(Bloco(Tb.p));
    final sel = this.ponta == null ? null : (this.base!, this.ponta!);
    if (n != novos.length || Iterable<int>.generate(n).any((k) => antes[k].t != novos[k].t || antes[k].fundo != novos[k].fundo || antes[k].cita != novos[k].cita)) estrutura++;
    n == novos.length ? blocos.setRange(i, i + n, novos) : blocos.replaceRange(i, i + n, novos);
    versao++;
    if (ponta != null) {
      this.ponta = _cabe(ponta);
      this.base = _cabe(base ?? ponta);
    } else if (this.ponta != null) {
      this.ponta = _cabe(this.ponta!);
      this.base = _cabe(this.base!);
    }
    final depois = this.ponta == null ? null : (this.base!, this.ponta!);
    final u = _feitos.lastOrNull, agora = _relogio.elapsedMilliseconds;
    if (grupo != null && !_quebra && u != null && u.grupo == grupo && u.i == i && n == 1 && novos.length == 1 && u.depois.length == 1 && (agora - u.hora < 900 || grupo.startsWith('lousa'))) {
      u
        ..depois = novos
        ..selDepois = depois
        ..hora = agora;
    } else {
      _feitos.add(_Passo(i, antes, novos, sel, depois, grupo, agora));
      if (_feitos.length > 400) _feitos.removeAt(0);
    }
    _quebra = false;
    _desfeitos.clear();
    pendente = null;
    notifyListeners();
    aoMudar?.call();
  }

  void _anda(List<_Passo> de, List<_Passo> para, bool volta) {
    if (de.isEmpty) return;
    final p = de.removeLast();
    final (sai, entra) = volta ? (p.depois, p.antes) : (p.antes, p.depois);
    blocos.replaceRange(p.i, p.i + sai.length, entra);
    if (blocos.isEmpty) blocos.add(Bloco(Tb.p));
    final s = volta ? p.selAntes : p.selDepois;
    para.add(p);
    estrutura++;
    versao++;
    base = s == null ? null : _cabe(s.$1);
    ponta = s == null ? null : _cabe(s.$2);
    pendente = null;
    _quebra = true;
    notifyListeners();
    aoMudar?.call();
  }

  void desfaz() => _anda(_feitos, _desfeitos, true);
  void refaz() => _anda(_desfeitos, _feitos, false);

  // ---- escrever
  int get _marcasAqui {
    if (pendente != null) return pendente!;
    final r = atual!.r, o = ini.o;
    var k = r.em(o - 1);
    // O link e o código não crescem pela ponta.
    if (r.em(o) != k) k &= ~Rico.codigo & 0xff;
    return k;
  }

  /// Escreve no lugar da seleção.
  void escreve(String t) {
    if (ponta == null || t.isEmpty) return;
    if (t.contains('\n') && atual?.t != Tb.codigo) {
      final l = t.split('\n');
      for (final (i, x) in l.indexed) {
        if (i > 0) enter();
        if (x.isNotEmpty) escreve(x);
      }
      return;
    }
    if (!vazia) {
      final k = blocos[ini.b].temTexto ? blocos[ini.b].r.em(ini.o) : 0;
      apagaSelecao();
      pendente ??= k & 0xff;
    }
    if (!_linhaDeBaixo()) return;
    final p = ponta!, b = blocos[p.b], k = b.t == Tb.codigo ? 0 : _marcasAqui;
    _poe(p.b, 1, [b.com(r: b.r.troca(p.o, p.o, Rico.com(t, k)))], ponta: Pos(p.b, p.o + t.length), grupo: 'digita');
    _regras(t);
  }

  /// Com um quadro ou tabela escolhido, escrever vai para a linha de baixo.
  bool _linhaDeBaixo() {
    final b = atual;
    if (b == null) return false;
    if (b.temTexto) return true;
    final i = ponta!.b + 1;
    if (i < blocos.length && blocos[i].t == Tb.p && blocos[i].r.semNada) {
      base = ponta = Pos(i);
    } else {
      _poe(i, 0, [Bloco(Tb.p)], ponta: Pos(i));
    }
    return true;
  }

  /// O teclado do sistema trocou o texto do bloco inteiro.
  void doTeclado(String novo, int cursor, {int? inicio, bool compondo = false}) {
    final b = atual;
    if (b == null || !b.temTexto) return novo.isEmpty ? null : escreve(novo);
    final velho = b.r.t, i = ponta!.b;
    if (novo == velho) {
      final p = Pos(i, cursor), a = Pos(i, inicio ?? cursor);
      if (p != ponta || a != base) seleciona(a, p);
      return;
    }
    if (ini.b != fim.b) {
      // A seleção passa de um bloco: o teclado só conhece este.
      final t = _meio(velho, novo, cursor).$3;
      apagaSelecao();
      return escreve(t);
    }
    final (a, z, t) = _meio(velho, novo, cursor);
    if (t.contains('\n') && b.t != Tb.codigo) {
      base = Pos(i, a);
      ponta = Pos(i, z);
      return escreve(t);
    }
    final k = b.t == Tb.codigo ? 0 : z > a ? b.r.em(a) : _marcasAqui, guarda = compondo ? pendente : null;
    _poe(i, 1, [b.com(r: b.r.troca(a, z, Rico.com(t, k)))], base: Pos(i, inicio ?? cursor), ponta: Pos(i, cursor), grupo: 'digita');
    pendente = guarda;
    if (!compondo && t.isNotEmpty && z == a) _regras(t);
  }

  static (int, int, String) _meio(String a, String b, int cursor) {
    var s = 0;
    final maxS = math.min(a.length, b.length - cursor);
    while (s < maxS && a.codeUnitAt(a.length - 1 - s) == b.codeUnitAt(b.length - 1 - s)) {
      s++;
    }
    var p = 0;
    final maxP = math.min(a.length, b.length) - s;
    while (p < maxP && a.codeUnitAt(p) == b.codeUnitAt(p)) {
      p++;
    }
    return (p, a.length - s, b.substring(p, b.length - s));
  }

  static final _inicio = <(RegExp, Bloco Function(Bloco b, Rico r, Match m))>[
    (RegExp(r'^(#{1,3}) $'), (b, r, m) => b.com(t: Tb.h, nivel: m[1]!.length, r: r, fundo: 0)),
    (RegExp(r'^\[([ xX]?)\] $'), (b, r, m) => b.com(t: Tb.tarefa, feito: m[1]!.toLowerCase() == 'x', r: r)),
    (RegExp(r'^[-+*] $'), (b, r, m) => b.com(t: Tb.ul, r: r)),
    (RegExp(r'^\d+\. $'), (b, r, m) => b.com(t: Tb.ol, r: r)),
    (RegExp(r'^> $'), (b, r, m) => b.com(cita: true, r: r)),
    (RegExp(r'^```[a-z]* $'), (b, r, m) => b.com(t: Tb.codigo, r: Rico(r.t), fundo: 0)),
  ];
  static final _dentro = <(RegExp, int)>[
    (RegExp(r'(?:^|[^*])(\*\*)([^*\s](?:[^*]*[^*\s])?)\*\*$'), Rico.negrito),
    (RegExp(r'(?:^|[^_\w])(__)([^_\s](?:[^_]*[^_\s])?)__$'), Rico.negrito),
    (RegExp(r'(?:^|[^*])(\*)([^*\s](?:[^*]*[^*\s])?)\*$'), Rico.italico),
    (RegExp(r'(?:^|[^_\w])(_)([^_\s](?:[^_]*[^_\s])?)_$'), Rico.italico),
    (RegExp(r'(~~)([^~\s](?:[^~]*[^~\s])?)~~$'), Rico.riscado),
    (RegExp(r'(==)([^=\s](?:[^=]*[^=\s])?)==$'), Rico.marca),
    (RegExp(r'(?:^|[^`])(`)([^`]+)`$'), Rico.codigo),
  ];
  static final _url = RegExp(r'(?:^|\s)((?:https?://|www\.)[^\s]+\.[^\s]+[^\s.,;:!?)\]])$');

  /// O que se escreve e vira formatação: `# `, `- `, `**assim**`.
  void _regras(String t) {
    final p = ponta!, b = blocos[p.b], ult = t[t.length - 1];
    if (b.t == Tb.codigo) return;
    final antes = b.r.t.substring(0, p.o);
    if (ult == ' ') {
      if (p.o < 9 && b.t != Tb.h) {
        for (final (re, f) in _inicio) {
          final m = re.firstMatch(antes);
          if (m == null || (b.lista && !(re.pattern.startsWith(r'^\[') && b.t == Tb.ul))) continue;
          _quebra = true;
          return _poe(p.b, 1, [f(b, b.r.pedaco(p.o), m)], ponta: Pos(p.b));
        }
      }
      return _linka(p.b, p.o - 1);
    }
    if (ult == '-' && antes == '---' && b.t == Tb.p && b.r.n == 3) {
      _quebra = true;
      return _poe(p.b, 1, [Bloco.atomo(Tb.risco), Bloco(Tb.p)], ponta: Pos(p.b + 1));
    }
    if (!'*_~=`'.contains(ult)) return;
    for (final (re, bit) in _dentro) {
      final m = re.firstMatch(antes);
      if (m == null) continue;
      final g = m[1]!.length, dentro = m[2]!.length, a = p.o - dentro - 2 * g;
      final r = b.r.troca(p.o - g, p.o, Rico.vazio).troca(a, a + g, Rico.vazio).poe(a, a + dentro, bit, true);
      _quebra = true;
      _poe(p.b, 1, [b.com(r: r)], ponta: Pos(p.b, a + dentro));
      pendente = b.r.em(a - 1) & 0xff & ~bit;
      return;
    }
  }

  /// Um endereço escrito antes de [ate] vira link.
  void _linka(int i, int ate) {
    final b = blocos[i], m = _url.firstMatch(b.r.t.substring(0, ate));
    if (m == null) return;
    final u = m[1]!, a = ate - u.length;
    if (Rico.linkDe(b.r.em(a)) != null) return;
    _quebra = true;
    _poe(i, 1, [b.com(r: b.r.poeLink(a, ate, u.startsWith('www') ? 'https://$u' : u))]);
  }

  void quebraLinha() {
    if (!vazia) apagaSelecao();
    if (!_linhaDeBaixo()) return;
    final p = ponta!, b = blocos[p.b];
    _poe(p.b, 1, [b.com(r: b.r.troca(p.o, p.o, const Rico('\n')))], ponta: Pos(p.b, p.o + 1));
  }

  void enter() {
    if (ponta == null) return;
    if (!vazia) apagaSelecao();
    if (!atual!.temTexto) {
      _linhaDeBaixo();
      return notifyListeners();
    }
    final p = ponta!, b = blocos[p.b];
    if (b.t == Tb.codigo) {
      if (p.o == b.r.n && b.r.t.endsWith('\n\n')) {
        return _poe(p.b, 1, [b.com(r: b.r.pedaco(0, b.r.n - 2)), Bloco(Tb.p, cita: b.cita)], ponta: Pos(p.b + 1));
      }
      return quebraLinha();
    }
    if (b.t == Tb.p && RegExp(r'^```[a-z]*$').hasMatch(b.r.t)) {
      return _poe(p.b, 1, [b.com(t: Tb.codigo, r: Rico.vazio, fundo: 0)], ponta: Pos(p.b));
    }
    if (b.r.semNada && (b.lista || b.cita || b.fundo > 0)) return _sai(p.b);
    _linka(p.b, p.o);
    final c = blocos[p.b];
    if (c.t == Tb.h && p.o == 0 && c.r.n > 0) return _poe(p.b, 1, [Bloco(Tb.p), c], ponta: Pos(p.b + 1));
    final resto = c.r.pedaco(p.o);
    final novo = Bloco(c.t == Tb.h ? (resto.semNada ? Tb.p : Tb.h) : c.t, r: resto, nivel: c.nivel, fundo: c.fundo, cita: c.cita);
    _poe(p.b, 1, [c.com(r: c.r.pedaco(0, p.o)), novo], ponta: Pos(p.b + 1));
  }

  /// Um nível para fora: do item recuado à lista, da lista ao parágrafo.
  void _sai(int i) {
    final b = blocos[i];
    _poe(i, 1, [
      if (b.fundo > 0 && !b.lista) b.com(t: blocos[i - 1].lista ? blocos[i - 1].t : null, fundo: b.fundo - 1) else if (b.fundo > 0) b.com(fundo: b.fundo - 1) else if (b.lista) b.com(t: Tb.p, feito: false) else b.com(t: Tb.p, cita: false),
    ], ponta: Pos(i, i == ponta?.b ? ponta!.o : 0));
  }

  void apagaSelecao() {
    if (ponta == null || vazia) return;
    final a = ini, z = fim, x = blocos[a.b], y = blocos[z.b];
    final esq = x.temTexto ? x.r.pedaco(0, a.o) : null, dir = y.temTexto ? y.r.pedaco(z.o) : null;
    if (esq == null && dir == null) return _poe(a.b, z.b - a.b + 1, [Bloco(Tb.p)], ponta: Pos(a.b));
    final m = esq == null ? y.com(r: dir) : x.com(r: dir == null ? esq : esq + (x.t == Tb.codigo ? Rico(dir.t) : dir));
    _poe(a.b, z.b - a.b + 1, [m], ponta: Pos(a.b, esq?.n ?? 0));
  }

  /// Apaga para trás; com [palavra], até o começo dela.
  void retrocede({bool palavra = false}) {
    if (ponta == null) return;
    if (!vazia) return apagaSelecao();
    final p = ponta!, b = blocos[p.b];
    if (!b.temTexto) return _tiraAtomo(p.b);
    if (p.o > 0) {
      final a = palavra ? palavraAntes(b.r.t, p.o) : _letraAntes(b.r.t, p.o);
      return _poe(p.b, 1, [b.com(r: b.r.troca(a, p.o, Rico.vazio))], ponta: Pos(p.b, a), grupo: 'apaga');
    }
    if (b.lista || b.fundo > 0) return _sai(p.b);
    if (b.t != Tb.p) return _poe(p.b, 1, [b.com(t: Tb.p)], ponta: p);
    if (p.b == 0) return b.cita ? _sai(0) : null;
    final c = blocos[p.b - 1];
    if (b.cita && !c.cita) return _sai(p.b);
    if (!c.temTexto) {
      if (!b.r.semNada || p.b == blocos.length - 1) return seleciona(Pos(p.b - 1));
      return _poe(p.b, 1, const [], ponta: Pos(p.b - 1));
    }
    _poe(p.b - 1, 2, [c.com(r: c.r + (c.t == Tb.codigo ? Rico(b.r.t) : b.r))], ponta: Pos(p.b - 1, c.r.n));
  }

  void avancaApagando({bool palavra = false}) {
    if (ponta == null) return;
    if (!vazia) return apagaSelecao();
    final p = ponta!, b = blocos[p.b];
    if (!b.temTexto) return _tiraAtomo(p.b);
    if (p.o < b.r.n) {
      final z = palavra ? palavraDepois(b.r.t, p.o) : _letraDepois(b.r.t, p.o);
      return _poe(p.b, 1, [b.com(r: b.r.troca(p.o, z, Rico.vazio))], ponta: p, grupo: 'some');
    }
    if (p.b == blocos.length - 1) return;
    final c = blocos[p.b + 1];
    if (!c.temTexto) return b.r.semNada ? _poe(p.b, 1, const [], ponta: Pos(p.b)) : seleciona(Pos(p.b + 1));
    _poe(p.b, 2, [b.com(r: b.r + (b.t == Tb.codigo ? Rico(c.r.t) : c.r))], ponta: p);
  }

  void _tiraAtomo(int i) => _poe(i, 1, [if (i + 1 >= blocos.length || !blocos[i + 1].temTexto) Bloco(Tb.p)], ponta: Pos(i));

  static int _letraAntes(String t, int o) => o > 1 && (t.codeUnitAt(o - 1) & 0xfc00) == 0xdc00 ? _emoji(t, o - 2) : o - 1;
  static int _emoji(String t, int o) => o > 2 && t.codeUnitAt(o - 1) == 0x200d ? _letraAntes(t, o - 1) : o;
  static int _letraDepois(String t, int o) => o + 1 < t.length && (t.codeUnitAt(o) & 0xfc00) == 0xd800 ? o + 2 : o + 1;
  static final _separa = RegExp(r'[\s.,;:!?()\[\]{}"' "'" r'/\\-]');
  static int palavraAntes(String t, int o) {
    while (o > 0 && _separa.hasMatch(t[o - 1])) {
      o--;
    }
    while (o > 0 && !_separa.hasMatch(t[o - 1])) {
      o--;
    }
    return o;
  }

  static int palavraDepois(String t, int o) {
    while (o < t.length && _separa.hasMatch(t[o])) {
      o++;
    }
    while (o < t.length && !_separa.hasMatch(t[o])) {
      o++;
    }
    return o;
  }

  /// A palavra em volta de [o].
  static (int, int) palavraEm(String t, int o) {
    var a = o, z = o;
    while (a > 0 && !_separa.hasMatch(t[a - 1])) {
      a--;
    }
    while (z < t.length && !_separa.hasMatch(t[z])) {
      z++;
    }
    return a == z && z < t.length ? (a, z + 1) : (a, z);
  }

  /// O ponto uma letra (ou palavra) para o lado.
  Pos aoLado(Pos p, bool dir, {bool palavra = false}) {
    final b = blocos[p.b], t = b.r.t;
    if (dir) {
      if (b.temTexto && p.o < t.length) return Pos(p.b, palavra ? palavraDepois(t, p.o) : _letraDepois(t, p.o));
      return p.b + 1 < blocos.length ? Pos(p.b + 1) : p;
    }
    if (b.temTexto && p.o > 0) return Pos(p.b, palavra ? palavraAntes(t, p.o) : _letraAntes(t, p.o));
    return p.b > 0 ? Pos(p.b - 1, blocos[p.b - 1].r.n) : p;
  }

  // ---- formatar
  bool ativa(int bit) {
    if (ponta == null) return false;
    if (vazia) return atual!.temTexto && _marcasAqui & bit != 0;
    var viu = false;
    for (final i in tocados) {
      final (a, z) = faixaEm(i)!;
      if (a == z || !blocos[i].temTexto || blocos[i].t == Tb.codigo) continue;
      if (!blocos[i].r.tem(a, z, bit)) return false;
      viu = true;
    }
    return viu;
  }

  void alterna(int bit) {
    if (ponta == null) return;
    if (vazia) {
      if (atual!.temTexto) pendente = _marcasAqui ^ bit;
      return notifyListeners();
    }
    final liga = !ativa(bit);
    _naSelecao((b, a, z) => b.t == Tb.codigo ? b : b.com(r: b.r.poe(a, z, bit, liga)));
  }

  void linka(String? u) => _naSelecao((b, a, z) => b.t == Tb.codigo ? b : b.com(r: b.r.poeLink(a, z, u)));

  void _naSelecao(Bloco Function(Bloco b, int a, int z) f) {
    final b0 = base!, p0 = ponta!;
    _poe(ini.b, fim.b - ini.b + 1, [
      for (final i in tocados)
        if (faixaEm(i) case (final a, final z) when blocos[i].temTexto && a < z) f(blocos[i], a, z) else blocos[i],
    ], base: b0, ponta: p0);
  }

  bool ehTipo(Tb t, [int nivel = 0]) => ponta != null && tocados.every((i) => !blocos[i].temTexto || (blocos[i].t == t && (nivel == 0 || blocos[i].nivel == nivel)));
  bool get ehCitacao => ponta != null && tocados.every((i) => blocos[i].cita);

  /// Troca o tipo dos blocos tocados; se já são todos, voltam a parágrafo.
  void poeTipo(Tb t, {int nivel = 1, bool alterna = true}) {
    if (ponta == null) return;
    if (!atual!.temTexto) _linhaDeBaixo();
    final volta = alterna && ehTipo(t, t == Tb.h ? nivel : 0), b0 = base!, p0 = ponta!;
    _quebra = true;
    _poe(ini.b, fim.b - ini.b + 1, [
      for (final i in tocados)
        if (!blocos[i].temTexto)
          blocos[i]
        else if (volta)
          blocos[i].com(t: Tb.p, feito: false)
        else
          blocos[i].com(t: t, nivel: nivel, feito: false, fundo: t == Tb.h || t == Tb.codigo ? 0 : null, r: t == Tb.codigo ? Rico(blocos[i].r.t) : null),
    ], base: b0, ponta: p0);
  }

  void alternaCitacao() {
    if (ponta == null) return;
    final liga = !ehCitacao, b0 = base!, p0 = ponta!;
    _poe(ini.b, fim.b - ini.b + 1, [for (final i in tocados) blocos[i].com(cita: liga)], base: b0, ponta: p0);
  }

  /// Tab e Shift+Tab nas listas. `false`: não havia o que recuar.
  bool recua(int d) {
    if (ponta == null || !tocados.any((i) => blocos[i].lista || blocos[i].fundo > 0)) {
      if (atual?.t == Tb.codigo && d > 0) {
        escreve('  ');
        return true;
      }
      return false;
    }
    final i = ini.b, b0 = base!, p0 = ponta!;
    var z = fim.b;
    // Os filhos vão junto com o pai.
    while (z + 1 < blocos.length && blocos[z + 1].fundo > blocos[fim.b].fundo) {
      z++;
    }
    if (d < 0 && !tocados.any((k) => blocos[k].fundo > 0)) return true;
    _poe(i, z - i + 1, [for (var k = i; k <= z; k++) blocos[k].com(fundo: math.max(0, blocos[k].fundo + d))], base: b0, ponta: p0);
    return true;
  }

  void alternaFeito(int i) => _poe(i, 1, [blocos[i].com(feito: !blocos[i].feito)]);

  // ---- blocos inteiros
  /// O índice logo depois do bloco [i] e dos filhos dele.
  int fimDe(int i) {
    var z = i + 1;
    if (blocos[i].lista) {
      while (z < blocos.length && blocos[z].fundo > blocos[i].fundo) {
        z++;
      }
    }
    return z;
  }

  /// Põe [b] no lugar da linha do cursor, se ela está vazia, ou logo abaixo.
  /// Sobra sempre uma linha depois para continuar escrevendo.
  int insereAqui(Bloco b) {
    if (ponta == null) base = ponta = Pos(blocos.length - 1, blocos.last.r.n);
    final p = ponta!, a = blocos[p.b], troca = a.temTexto && a.r.semNada;
    final i = troca ? p.b : p.b + 1, segue = i + (troca ? 1 : 0);
    _quebra = true;
    final precisa = segue >= blocos.length || !blocos[segue].temTexto;
    _poe(i, troca ? 1 : 0, [b, if (precisa) Bloco(Tb.p)], ponta: Pos(b.temTexto ? i : i + 1));
    return i;
  }

  void insereEm(int i, Bloco b, {bool foca = true}) => _poe(i, 0, [b], ponta: foca ? Pos(i) : ponta == null ? null : Pos(ponta!.b >= i ? ponta!.b + 1 : ponta!.b, ponta!.o));

  /// Mudanças seguidas do mesmo [grupo] se desfazem de uma vez.
  void trocaAttrs(int i, Mapa a, {String? grupo}) => _poe(i, 1, [blocos[i].comAttrs(a)], grupo: grupo);
  void trocaNo(int i, Mapa no) => _poe(i, 1, [blocos[i].com(no: no)]);
  void remove(int i) => _poe(i, fimDe(i) - i, const [], ponta: Pos(math.max(0, i - (i == blocos.length - 1 ? 1 : 0))));
  void duplica(int i) {
    final z = fimDe(i);
    _poe(z, 0, [for (var k = i; k < z; k++) blocos[k].gemeo]);
  }

  /// Leva o bloco [i], com os filhos, para antes do bloco [para].
  void move(int i, int para) {
    final z = fimDe(i);
    if (para >= i && para <= z) return;
    final leva = blocos.sublist(i, z), d = para < blocos.length && para > 0 ? math.min(leva.first.fundo, blocos[para].fundo) - leva.first.fundo : -leva.first.fundo;
    final solto = [for (final b in leva) d == 0 ? b : b.com(fundo: math.max(0, b.fundo + d))];
    _quebra = true;
    if (para < i) {
      _poe(para, z - para, [...solto, ...blocos.sublist(para, i)], ponta: Pos(para));
    } else {
      _poe(i, para - i, [...blocos.sublist(z, para), ...solto], ponta: Pos(para - leva.length));
    }
  }

  // ---- copiar e colar
  static (String, List<Bloco>)? _prancheta;

  /// O texto da seleção; o rico fica guardado para colar aqui dentro.
  String copia() {
    if (ponta == null || (vazia && atual!.temTexto)) return '';
    final bs = [
      for (final i in tocados)
        if (blocos[i].temTexto && !vazia) blocos[i].com(r: blocos[i].r.pedaco(faixaEm(i)!.$1, faixaEm(i)!.$2)) else blocos[i],
    ];
    final t = emTexto(bs);
    _prancheta = (t, bs);
    return t;
  }

  static String emTexto(List<Bloco> bs) {
    final so = bs.length == 1;
    var n = 0;
    return [
      for (final b in bs)
        () {
          n = b.t == Tb.ol ? n + 1 : 0;
          final r = '  ' * b.fundo;
          return switch (b.t) {
            _ when so => b.r.t,
            Tb.ul => '$r- ${b.r.t}',
            Tb.ol => '$r$n. ${b.r.t}',
            Tb.tarefa => '$r- [${b.feito ? 'x' : ' '}] ${b.r.t}',
            Tb.h => '${'#' * b.nivel} ${b.r.t}',
            Tb.risco => '---',
            _ => '${b.cita ? '> ' : ''}${b.r.t}',
          };
        }(),
    ].join('\n');
  }

  void cola(String t) {
    if (ponta == null || t.isEmpty) return;
    t = t.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (atual!.t == Tb.codigo && ini.b == fim.b) {
      if (!vazia) apagaSelecao();
      return escreve(t);
    }
    final rico = _prancheta != null && _prancheta!.$1 == t ? [for (final b in _prancheta!.$2) b.gemeo] : null;
    if (rico == null && !vazia && RegExp(r'^https?://\S+$').hasMatch(t.trim())) return linka(t.trim());
    final bs = rico ?? leTexto(t);
    if (bs.isEmpty) return;
    if (!vazia) apagaSelecao();
    if (!_linhaDeBaixo()) return;
    final p = ponta!, b = blocos[p.b], esq = b.r.pedaco(0, p.o), dir = b.r.pedaco(p.o);
    _quebra = true;
    if (bs.length == 1 && bs.first.temTexto && (bs.first.t == Tb.p || !b.r.semNada)) {
      return _poe(p.b, 1, [b.com(r: esq + bs.first.r + dir)], ponta: Pos(p.b, p.o + bs.first.r.n));
    }
    final novos = [...bs];
    if (!esq.semNada) {
      novos.first.t == Tb.p ? novos[0] = b.com(r: esq + novos.first.r) : novos.insert(0, b.com(r: esq));
    } else if (novos.first.t == Tb.p) {
      novos[0] = b.com(r: novos.first.r);
    }
    final u = novos.last, n = u.temTexto ? u.r.n : 0;
    if (!dir.semNada || !u.temTexto) u.temTexto ? novos.last = u.com(r: u.r + dir) : novos.add(b.com(r: dir, id: Bloco(Tb.p).id));
    _poe(p.b, 1, novos, ponta: Pos(p.b + novos.length - 1, n));
  }

  /// Texto de fora: entende títulos, listas, tarefas, citações, código e links
  /// escritos à moda do Markdown.
  static List<Bloco> leTexto(String t) {
    final r = <Bloco>[], l = t.split('\n');
    final umSo = l.length == 1;
    for (var i = 0; i < l.length; i++) {
      final x = l[i], s = x.trimLeft();
      if (s.isEmpty) continue;
      if (s.startsWith('```')) {
        final c = <String>[];
        while (++i < l.length && !l[i].trimLeft().startsWith('```')) {
          c.add(l[i]);
        }
        r.add(Bloco(Tb.codigo, r: Rico(c.join('\n'))));
        continue;
      }
      final fundo = x.substring(0, x.length - s.length).replaceAll('\t', '  ').length ~/ 2;
      Bloco? b;
      if (!umSo) {
        if (RegExp(r'^(#{1,6}) (.+)$').firstMatch(s) case final m?) b = Bloco(Tb.h, nivel: math.min(3, m[1]!.length), r: emLinha(m[2]!));
        if (RegExp(r'^(?:[-*+•] )?\[([ xX])\] (.*)$').firstMatch(s) case final m?) b ??= Bloco(Tb.tarefa, feito: m[1] != ' ', r: emLinha(m[2]!), fundo: fundo);
        if (RegExp(r'^[-*+•] (.*)$').firstMatch(s) case final m?) b ??= Bloco(Tb.ul, r: emLinha(m[1]!), fundo: fundo);
        if (RegExp(r'^\d+[.)] (.*)$').firstMatch(s) case final m?) b ??= Bloco(Tb.ol, r: emLinha(m[1]!), fundo: fundo);
        if (RegExp(r'^> ?(.*)$').firstMatch(s) case final m?) b ??= Bloco(Tb.p, cita: true, r: emLinha(m[1]!));
        if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(s.trim())) b ??= Bloco.atomo(Tb.risco);
      }
      r.add(b ?? Bloco(Tb.p, r: emLinha(umSo ? x : s)));
    }
    return r;
  }

  static final _marcados = RegExp(r'\*\*(.+?)\*\*|~~(.+?)~~|==(.+?)==|`([^`]+)`|\[([^\]]+)\]\((https?://[^)\s]+)\)|(https?://[^\s<>]+[^\s<>.,;:!?)\]])');
  static Rico emLinha(String t) {
    var r = Rico.vazio, a = 0;
    for (final m in _marcados.allMatches(t)) {
      r += Rico(t.substring(a, m.start));
      r += m[1] != null
          ? Rico.com(m[1]!, Rico.negrito)
          : m[2] != null
          ? Rico.com(m[2]!, Rico.riscado)
          : m[3] != null
          ? Rico.com(m[3]!, Rico.marca)
          : m[4] != null
          ? Rico.com(m[4]!, Rico.codigo)
          : m[5] != null
          ? Rico.com(m[5]!, Rico.linkPara(m[6]!))
          : Rico.com(m[7]!, Rico.linkPara(m[7]!));
      a = m.end;
    }
    return r + Rico(t.substring(a));
  }

  // ---- números das listas
  int _numerosDe = -1;
  final _numeros = <int, int>{};
  int numero(int i) {
    if (_numerosDe != estrutura) {
      _numerosDe = estrutura;
      _numeros.clear();
      final c = <int, int>{};
      for (var k = 0; k < blocos.length; k++) {
        final b = blocos[k];
        c.removeWhere((f, _) => f > b.fundo || (f == b.fundo && b.t != Tb.ol));
        if (b.t == Tb.ol) _numeros[k] = c[b.fundo] = (c[b.fundo] ?? 0) + 1;
      }
    }
    return _numeros[i] ?? 1;
  }
}
