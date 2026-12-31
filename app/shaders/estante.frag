#version 460 core
#include <flutter/runtime_effect.glsl>

// Os materiais da estante, portados do WebGL do design. Cada face é um
// retângulo com a própria perspectiva; aqui só se decide a cor.
precision highp float;

uniform vec2 uTam;    // largura e altura da face
uniform vec4 uL;      // recorte da textura: origem e tamanho
uniform vec4 uK;      // modo, opacidade, conta páginas lidas, reflexo
uniform vec4 uA;      // parâmetros do modo
uniform vec4 uC;      // cor do modo
uniform vec2 uPx;     // quanto da face cabe em um pixel, no centro dela
uniform sampler2D uTex;

out vec4 o;

const vec3 N = vec3(.043, .051, .078);

float R(float x, float a, float b) { return clamp((x - a) / (b - a), 0., 1.); }

// tinta com alfa por cima da cor, interpolada como os degradês do CSS
vec3 T(vec3 c, float g0, float a0, float g1, float a1, float t) {
  float a = mix(a0, a1, t);
  return c * (1. - a) + mix(g0 * a0, g1 * a1, t);
}

float E(float x) {
  float s = sign(x);
  x = abs(x);
  float t = 1. + x * (.278393 + x * (.230389 + x * (.000972 + x * .078108)));
  t *= t;
  t *= t;
  return s * (1. - 1. / t);
}

float B(vec2 p, vec2 h, float s) {
  vec2 a = (p + h) / (s * 1.41421), b = (p - h) / (s * 1.41421);
  return .25 * (E(a.x) - E(b.x)) * (E(a.y) - E(b.y));
}

// Oito amostras no tamanho do pixel: nítido mesmo com a capa quase de lado.
vec4 px(vec2 t) {
  vec2 d = uPx / uTam * uL.zw;
  vec2 q = uL.xy + uL.zw;
  vec2 lo = min(uL.xy, q), hi = max(uL.xy, q);
  vec4 s = vec4(0.);
  for (int i = 0; i < 4; i++) {
    float x = (float(i) - 1.5) * .25;
    s += texture(uTex, clamp(t + d * vec2(x, -.25), lo, hi));
    s += texture(uTex, clamp(t + d * vec2(x, .25), lo, hi));
  }
  return s * .125;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uTam;
  float u = p.x, v = p.y, al = uK.y;
  int m = int(uK.x + .5);
  vec2 t = uL.xy + p * uL.zw;
  vec3 c = uC.rgb;
  vec4 f4 = vec4(0.); // cor já pronta, dos modos com alfa próprio
  float pronta = 0.;
  if (uK.w > .0) al *= .42 * (1. - .6 * clamp(v * uK.w, 0., 1.));

  if (m == 1) { // lombada
    c = px(t).rgb;
    c = u < .16 ? T(c, 0., .2, 1., .12, u / .16)
      : u < .4 ? T(c, 1., .12, 1., 0., R(u, .16, .4))
      : u < .66 ? c : T(c, 0., 0., 0., .2, R(u, .66, 1.));
    c = mix(c, N, uA.x);
  } else if (m == 2) { // capa
    c = px(t).rgb;
    if (uA.y > .5) {
      c = u < .015 ? T(c, 0., .16, 0., 0., u / .015)
        : u < .03 ? c
        : u < .036 ? T(c, 0., 0., 0., .1, R(u, .03, .036))
        : u < .05 ? T(c, 0., .1, 0., 0., R(u, .036, .05)) : c;
    } else {
      c = u < .012 ? T(c, 0., .2, 1., .14, u / .012)
        : u < .024 ? T(c, 1., .14, 1., 0., R(u, .012, .024))
        : u < .042 ? T(c, 0., 0., 0., .2, R(u, .024, .042))
        : u < .052 ? T(c, 0., .2, 1., .13, R(u, .042, .052))
        : u < .07 ? T(c, 1., .13, 1., 0., R(u, .052, .07)) : c;
    }
    if (uA.z > -9.) {
      float s = abs(u + (v - .5) * .34 - uA.z) / .2;
      c = mix(c, vec3(1.), .5 * max(0., 1. - s));
    }
    c = mix(c, N, uA.x);
  } else if (m == 3) { // capa de longe e reflexos
    c = mix(px(t).rgb, N, uA.x);
  } else if (m == 4) { // contracapa
    c = mix(c, vec3(1.), .08 * (1. - R(u, 0., .6)));
    c = mix(c, N, uA.x);
  } else if (m == 5 || m == 6) { // miolo: folhas, bordas da capa e o já lido
    float q = m == 5 ? u : v, w = uA.x, bd = uA.y, x = q * w;
    float f = m == 5 ? uPx.x : uPx.y, pv = mod(x, 3.);
    vec3 k = c / .68, g = vec3(.941, .91, .847);
    float s = pv < .7 ? .2 : pv < 1.5 ? mix(.2, .03, (pv - .7) / .8) : .03;
    s = mix(s, .082, smoothstep(.5, 1.6, f)) * uK.z;
    g = mix(g, vec3(.376, .298, .188), s);
    if (m == 6) g = mix(g, vec3(.275, .212, .133), .16 * (1. - R(u, 0., .6)));
    float l = m == 5 ? u : 1. - v;
    g = mix(g, mix(k, vec3(.47, .33, .196), .55), .36 * uA.w * step(l, uA.z));
    float e = m == 5 ? 0. : uC.a;
    float d = min(x - e, w - e - x);
    c = mix(c, g, smoothstep(bd - f * .6, bd + f * .6, d));
    if (m == 6) al *= smoothstep(-f * .5, f * .5, d);
  } else if (m == 7) { // tampo de vidro
    float a = v < .62 ? .5 * v / .62 : mix(.5, .78, R(v, .62, 1.));
    float k = .34 * max(1. - R(u, 0., .012), R(u, .988, 1.)) * R(v, .1, 1.);
    c = mix(vec3(a), vec3(.47, .573, .651), k);
    a = a * (1. - k) + k;
    f4 = vec4(c, a) * al;
    pronta = 1.;
  } else if (m == 8) { // borda do vidro
    vec4 a = vec4(1.), b = vec4(.839, .886, .918, .85);
    vec4 d = vec4(.659, .737, .792, .62), e = vec4(.47, .557, .627, .55);
    vec4 g = v < .18 ? mix(a, b, v / .18)
      : v < .82 ? mix(b, d, R(v, .18, .82)) : mix(d, e, R(v, .82, 1.));
    float k = .9 * max(1. - R(u, 0., .018), R(u, .982, 1.));
    g = vec4(mix(g.rgb * g.a, vec3(1.), k), g.a * (1. - k) + k);
    f4 = g * al;
    pronta = 1.;
  } else if (m == 9) { // sombra embaixo da prateleira
    float a = v < .4 ? mix(.17, .055, v / .4) : mix(.055, 0., R(v, .4, 1.));
    al *= a * min(R(u, 0., .026), 1. - R(u, .974, 1.));
    c = vec3(.157, .196, .294);
  } else if (m == 10) { // sombra do livro no tampo
    vec2 h = uA.xy;
    float s = uA.z;
    float a = .5 * step(abs(t.x), h.x) * step(abs(t.y), h.y);
    float b = .5 * B(t, h + 5. * s, 8. * s), d = .2 * B(t, h + 12. * s, 22. * s);
    al *= 1. - (1. - a) * (1. - b) * (1. - d);
    c = vec3(.094, .11, .18);
  } else if (m == 11) { // sombra do enfeite
    float r = length((p - .5) * 2.);
    al *= r < .55 ? mix(.62, .3, r / .55) : mix(.3, 0., R(r, .55, 1.));
    c = vec3(.07, .094, .165);
  } else if (m == 12) { // enfeite
    f4 = px(t) * al;
    pronta = 1.;
  } else if (m == 13) { // número do volume
    al *= px(t).a;
    c = mix(c, N, uA.x);
  }
  // Uma saída só: vários returns com textura quebram o compilador do Windows.
  o = pronta > .5 ? f4 : vec4(c * al, al);
}
