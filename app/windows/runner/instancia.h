#ifndef RUNNER_INSTANCIA_H_
#define RUNNER_INSTANCIA_H_

#include <windows.h>

#include <string>
#include <vector>

// Um processo por pasta de dados: dois no mesmo banco se atrapalham, e quem
// abre o app de novo quer a janela que ja existe. `--mostra` nao guarda nada e
// abre quantas vezes for pedido.
class Instancia {
 public:
  explicit Instancia(const std::vector<std::string>& args);
  ~Instancia();

  Instancia(const Instancia&) = delete;
  Instancia& operator=(const Instancia&) = delete;

  // `true`: este processo e o unico e segue abrindo. `false`: o outro ja foi
  // chamado para a frente. Se o outro estava terminando, espera e assume.
  bool Assume();

  // Marca a janela para os proximos processos a acharem.
  void Marca(HWND janela) const;

  // A mensagem que pede a janela de volta.
  static UINT Mensagem();

 private:
  HWND Acha() const;

  unsigned long long quem_ = 0;  // 0: nao e unica
  HANDLE trava_ = nullptr;
};

#endif  // RUNNER_INSTANCIA_H_
