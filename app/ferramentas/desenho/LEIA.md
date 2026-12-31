# Comparar o app com o design

Os roteiros abrem o protótipo HTML num navegador, param o tempo e fotografam o mesmo instante que os testes do app gravam.

Preparo, fora do repositório:

```
trabalho/
  zip/meu-drive-design/   o .zip do design, aberto aqui
  t/                      cópia desta pasta
  f/ cena/ cmp/ casca/ estante/   saídas; crie as que faltarem
```

Rode de dentro de `trabalho/t` com Node e Playwright (Chromium): `node pastas.js`. As comparações em Python pedem `numpy` e `Pillow`.

- `lib.js`: `app(tela, async p => {...}, {w, h, s, pat})`. Telas: `Mistura` (Arquivos), `Anotacoes`, `Entretenimento`, `Calendario`. `pat` altera o HTML servido, para expor variáveis internas.
- `voo.js` grava a cena 3D e o mergulho; `pastas.js`, as pastas de vidro; os demais levam no nome a seção que fotografam.
- `dif.py` e `dif3.py` dizem a diferença média, o p99 e gravam a imagem da diferença.

No app, os testes de imagem gravam quando a variável de ambiente da pasta de saída existe (`SAIDA`, `CENA` ou `SAIDA_FOTOS`; veja o topo de cada `test/**/*imagem*_test.dart` e `fotos_test.dart`).
