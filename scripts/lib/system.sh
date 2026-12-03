# Funciones comunes de los scripts de instalación (se cargan con `source`).
# Soportan Fedora (y derivadas de RHEL), Ubuntu/Debian (y derivadas) y macOS.
#
#   detect_os                 deja en $OS: fedora | debian | macos (o termina con error)
#   as_root <cmd...>          ejecuta como administrador: directo si ya eres root,
#                             con sudo si no (sudo pide huella o contraseña)
#   pkg_install <paquetes...> instala con dnf / apt-get / brew
#   need_cmd <cmd> <pkgs-fedora> <pkgs-debian> [<pkgs-brew>]
#                             instala los paquetes solo si falta el comando
#                             (varios paquetes: entre comillas y separados por espacio)

detect_os() {
  OS=""
  case "$(uname -s)" in
    Darwin) OS="macos" ;;
    Linux)
      if [[ -r /etc/os-release ]]; then
        # Se lee en un subshell, $( ... ): /etc/os-release define variables como
        # VERSION o NAME que, si se cargaran aquí, pisarían las del script.
        local ids
        # shellcheck disable=SC1091
        ids="$(. /etc/os-release && echo " ${ID:-} ${ID_LIKE:-} ")"
        case "$ids" in
          *" fedora "*|*" rhel "*|*" centos "*) OS="fedora" ;;
          *" debian "*|*" ubuntu "*) OS="debian" ;;
        esac
      fi
      ;;
  esac
  if [[ -z "$OS" ]]; then
    echo "Sistema no soportado: estos scripts cubren Fedora, Ubuntu/Debian y macOS." >&2
    exit 1
  fi
}

as_root() {
  if [[ $EUID -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null; then
    sudo "$@"
  else
    echo "Hace falta ser administrador y no hay sudo. Ejecuta como root: $*" >&2
    exit 1
  fi
}

_APT_UPDATED=0
pkg_install() {
  [[ $# -eq 0 ]] && return 0
  [[ -z "${OS:-}" ]] && detect_os
  echo "Instalando: $*"
  case "$OS" in
    fedora)
      as_root dnf install -y "$@"
      ;;
    debian)
      # noninteractive: que apt no se pare a hacer preguntas (zona horaria...)
      if [[ $_APT_UPDATED -eq 0 ]]; then
        as_root env DEBIAN_FRONTEND=noninteractive apt-get update -q
        _APT_UPDATED=1
      fi
      as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "$@"
      ;;
    macos)
      if ! command -v brew >/dev/null; then
        echo "Hace falta Homebrew (https://brew.sh) para instalar: $*" >&2
        exit 1
      fi
      brew install "$@"
      ;;
  esac
}

need_cmd() {
  local cmd="$1" fedora_pkg="$2" debian_pkg="$3" brew_pkg="${4:-$2}"
  command -v "$cmd" >/dev/null && return 0
  [[ -z "${OS:-}" ]] && detect_os
  # Sin comillas a propósito: "curl ca-certificates" son dos paquetes.
  # shellcheck disable=SC2086
  case "$OS" in
    fedora) pkg_install $fedora_pkg ;;
    debian) pkg_install $debian_pkg ;;
    macos) pkg_install $brew_pkg ;;
  esac
}
