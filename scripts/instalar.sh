#!/usr/bin/env bash
# Instala gamefroot.clon en un servidor de casa (nazarick) de una vez:
#
#   curl -fsSL https://raw.githubusercontent.com/jlcampana/gamefroot.clon/main/scripts/instalar.sh | bash
#
# Con opciones (después de "bash -s --"):
#
#   curl -fsSL .../instalar.sh | bash -s -- --port 8080 --sin-android
#
#   --dir <carpeta>   dónde se instala (por defecto ~/gamefroot.clon)
#   --port <puerto>   puerto del editor (por defecto 7878)
#   --rama <rama>     rama del repositorio (por defecto main)
#   --sin-android     sin podman (no se podrá exportar a Android)
#
# Qué hace (Ubuntu/Debian con apt, Fedora con dnf; pide sudo para lo del
# sistema):
#   1. Instala lo que hace falta: git, curl, Python 3 con Pillow, ffmpeg
#      (música de tracker), un compilador de C (para Rust) y podman (APK).
#   2. Instala Rust con rustup si no está o es demasiado viejo (el de
#      Ubuntu no sirve: el servidor necesita Rust 1.88 o más).
#   3. Clona el repositorio (o lo actualiza si ya está).
#   4. Descarga el motor Usagi del fork (scripts/install-usagi.sh: una release
#      de github.com/jlcampana/usagi, con su sha256).
#   5. Compila el servidor y lo deja como servicio de systemd de usuario
#      (scripts/install-servicio.sh: pregunta la contraseña del editor).
#   6. Abre el puerto en el cortafuegos (firewalld o ufw, si están activos).
#   Antes del 5, hace que el servicio arranque al encender sin iniciar
#   sesión (loginctl enable-linger).
#
# Se puede volver a ejecutar para actualizar: no borra los proyectos (games/)
# ni la contraseña. Más detalles: docs/nazarick.md.

# Todo va dentro de main(), que se llama en la última línea: si la descarga
# con curl se corta a medias, bash no ejecuta nada.
main() {
  set -euo pipefail

  local REPO_URL="https://github.com/jlcampana/gamefroot.clon.git"
  local DIR="$HOME/gamefroot.clon" PORT=7878 BRANCH=main ANDROID=true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dir) DIR="${2:?falta la carpeta}"; shift ;;
      --port) PORT="${2:?falta el puerto}"; shift ;;
      --rama) BRANCH="${2:?falta la rama}"; shift ;;
      --sin-android) ANDROID=false ;;
      -h|--help) echo "Uso: curl -fsSL <url>/scripts/instalar.sh | bash -s -- [--dir D] [--port P] [--rama R] [--sin-android]"; return 0 ;;
      *) echo "Opción desconocida: $1" >&2; return 1 ;;
    esac
    shift
  done

  say() { printf '\n\033[1;35m==> %s\033[0m\n' "$*"; }

  # El servicio es de usuario (systemctl --user): no se instala como root.
  if [[ $EUID -eq 0 ]]; then
    echo "Ejecútalo con tu usuario normal, no como root (pedirá sudo cuando haga falta)." >&2
    return 1
  fi
  command -v sudo >/dev/null || { echo "Hace falta sudo para instalar paquetes." >&2; return 1; }
  # La contraseña del editor se pregunta por la terminal (stdin es curl).
  if ! { : </dev/tty; } 2>/dev/null; then
    echo "Hace falta una terminal (para preguntar la contraseña). Entra por ssh -t o en la consola." >&2
    return 1
  fi

  # --- 1. Paquetes del sistema --------------------------------------------
  local OS="" ids
  ids="$(. /etc/os-release 2>/dev/null && echo " ${ID:-} ${ID_LIKE:-} ")"
  case "$ids" in
    *" fedora "*|*" rhel "*|*" centos "*) OS=fedora ;;
    *" debian "*|*" ubuntu "*) OS=debian ;;
    *) echo "Sistema no soportado: este instalador es para Ubuntu/Debian o Fedora." >&2; return 1 ;;
  esac

  local PKGS=()
  if [[ $OS == fedora ]]; then
    PKGS=(git curl ca-certificates tar python3 python3-pillow ffmpeg-free gcc)
    $ANDROID && PKGS+=(podman)
    say "Instalando paquetes con dnf: ${PKGS[*]}"
    sudo dnf install -y "${PKGS[@]}"
  else
    PKGS=(git curl ca-certificates tar python3 python3-pil ffmpeg build-essential)
    $ANDROID && PKGS+=(podman)
    say "Instalando paquetes con apt: ${PKGS[*]}"
    sudo env DEBIAN_FRONTEND=noninteractive apt-get update -q
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${PKGS[@]}"
  fi

  # --- 2. Rust --------------------------------------------------------------
  [[ -f "$HOME/.cargo/env" ]] && . "$HOME/.cargo/env"
  local MIN_RUST=88   # 1.88: edición 2024 con "if let ... &&"
  rust_ok() {
    command -v cargo >/dev/null || return 1
    local minor
    minor="$(rustc --version 2>/dev/null | sed -n 's/^rustc 1\.\([0-9]*\).*/\1/p')"
    [[ -n "$minor" && "$minor" -ge $MIN_RUST ]]
  }
  if ! rust_ok; then
    if command -v rustup >/dev/null; then
      say "Actualizando Rust (rustup update stable)"
      rustup update stable
    else
      say "Instalando Rust con rustup (en ~/.cargo, solo para tu usuario)"
      curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
      . "$HOME/.cargo/env"
    fi
    rust_ok || { echo "Rust sigue siendo demasiado viejo: $(rustc --version 2>&1). Quita el de la distribución o pon el de rustup antes en el PATH." >&2; return 1; }
  fi
  echo "Rust: $(rustc --version)"

  # --- 3. El repositorio ----------------------------------------------------
  if [[ -d "$DIR/.git" ]]; then
    say "Actualizando $DIR"
    git -C "$DIR" fetch -q origin "$BRANCH"
    git -C "$DIR" checkout -q "$BRANCH"
    git -C "$DIR" pull -q --ff-only origin "$BRANCH"
  elif [[ -e "$DIR" ]]; then
    echo "$DIR ya existe y no es el repositorio. Usa --dir con otra carpeta." >&2
    return 1
  else
    say "Clonando en $DIR"
    git clone -q --branch "$BRANCH" "$REPO_URL" "$DIR"
  fi

  # --- 4. El motor (fork de Usagi) -----------------------------------------
  say "Descargando el motor Usagi $(tr -d '[:space:]' < "$DIR/.usagi-version") (fork jlcampana/usagi)"
  "$DIR/scripts/install-usagi.sh"

  # --- 5. Servidor como servicio --------------------------------------------
  # Primero el linger: que el systemd del usuario esté en marcha siempre (y
  # ya, aunque se haya entrado sin sesión completa, p. ej. con sudo -iu).
  if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]]; then
    say "Haciendo que arranque al encender, sin iniciar sesión (loginctl enable-linger)"
    sudo loginctl enable-linger "$USER"
  fi
  if [[ -z "${XDG_RUNTIME_DIR:-}" && -d "/run/user/$(id -u)" ]]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
  fi
  say "Compilando el servidor y dejándolo como servicio (puede tardar unos minutos la primera vez)"
  "$DIR/scripts/install-servicio.sh" --port "$PORT"

  # --- 6. Cortafuegos ---------------------------------------------------------
  if command -v firewall-cmd >/dev/null && sudo firewall-cmd --state >/dev/null 2>&1; then
    say "Abriendo el puerto $PORT en firewalld"
    sudo firewall-cmd -q --permanent --add-port="$PORT/tcp"
    sudo firewall-cmd -q --reload
  elif command -v ufw >/dev/null && sudo ufw status 2>/dev/null | grep -q "^Status: active"; then
    say "Abriendo el puerto $PORT en ufw"
    sudo ufw allow "$PORT/tcp" >/dev/null
  fi

  say "¡Listo! Abre http://$(hostname):$PORT desde otro ordenador de casa"
  echo "  Estado:      systemctl --user status gamefroot"
  echo "  Mensajes:    journalctl --user -u gamefroot -f"
  echo "  Actualizar:  vuelve a ejecutar este mismo comando"
  $ANDROID || echo "  (Sin podman: no se podrá exportar a Android. Vuelve a instalar sin --sin-android si lo necesitas.)"
}

main "$@"
