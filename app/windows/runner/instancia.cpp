#include "instancia.h"

namespace {

// A classe da janela em win32_window.cpp.
constexpr wchar_t kClasse[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kMarca[] = L"MeuDrive.Instancia";
constexpr DWORD kPasso = 100;
constexpr DWORD kEspera = 10000;

// FNV-1a do caminho dos dados, sem ligar para maiuscula nem para o lado da
// barra. Sem `--dados=`, o da pasta padrao.
unsigned long long Quem(const std::vector<std::string>& args) {
  std::string dados;
  for (const auto& a : args) {
    if (a == "--mostra") {
      return 0;
    }
    if (a.rfind("--dados=", 0) == 0) {
      dados = a.substr(8);
    }
  }
  while (!dados.empty() && (dados.back() == '\\' || dados.back() == '/')) {
    dados.pop_back();
  }
  unsigned long long h = 14695981039346656037ull;
  for (char c : dados) {
    if (c >= 'A' && c <= 'Z') {
      c = static_cast<char>(c - 'A' + 'a');
    }
    if (c == '/') {
      c = '\\';
    }
    h = (h ^ static_cast<unsigned char>(c)) * 1099511628211ull;
  }
  return h == 0 ? 1 : h;
}

}  // namespace

Instancia::Instancia(const std::vector<std::string>& args)
    : quem_(Quem(args)) {}

Instancia::~Instancia() {
  if (trava_ != nullptr) {
    ::ReleaseMutex(trava_);
    ::CloseHandle(trava_);
  }
}

UINT Instancia::Mensagem() {
  static const UINT m = ::RegisterWindowMessageW(L"MeuDrive.Abre");
  return m;
}

HWND Instancia::Acha() const {
  HWND h = nullptr;
  while ((h = ::FindWindowExW(nullptr, h, kClasse, nullptr)) !=
         nullptr) {
    if (reinterpret_cast<unsigned long long>(::GetPropW(h, kMarca)) == quem_) {
      return h;
    }
  }
  return nullptr;
}

void Instancia::Marca(HWND janela) const {
  if (quem_ != 0) {
    ::SetPropW(janela, kMarca, reinterpret_cast<HANDLE>(quem_));
  }
}

bool Instancia::Assume() {
  if (quem_ == 0) {
    return true;
  }
  const std::wstring nome = L"Local\\MeuDrive." + std::to_wstring(quem_);
  trava_ = ::CreateMutexW(nullptr, FALSE, nome.c_str());
  if (trava_ == nullptr) {
    return true;  // Melhor abrir dois do que nenhum.
  }
  bool chamou = false;
  for (DWORD t = 0;; t += kPasso) {
    // WAIT_ABANDONED: o outro caiu sem soltar; a vez tambem e desta.
    const DWORD r = ::WaitForSingleObject(trava_, chamou ? kPasso : 0);
    if (r == WAIT_OBJECT_0 || r == WAIT_ABANDONED) {
      return true;
    }
    const HWND h = Acha();
    if (h != nullptr && !chamou) {
      DWORD processo = 0;
      ::GetWindowThreadProcessId(h, &processo);
      ::AllowSetForegroundWindow(processo);
      chamou = ::PostMessageW(h, Mensagem(), 0, 0) != 0;
    } else if (h != nullptr && ::IsWindowVisible(h)) {
      break;
    }
    if (t >= kEspera) {
      break;
    }
    if (!chamou) {
      ::Sleep(kPasso);
    }
  }
  ::CloseHandle(trava_);
  trava_ = nullptr;
  return false;
}
