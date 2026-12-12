#!/bin/sh
# Instalador POSIX de xroot-distro desde GitHub Releases.
# Uso: curl -fsSL https://raw.githubusercontent.com/itskreisler/xroot-distro/main/install.sh | sh
# El instalador se sirve desde el repo; los releases publican los tarballs y SHA256SUMS.
set -eu

REPO="${REPO:-__REPO__}"
VERSION="${VERSION:-latest}"
ARCH="${ARCH:-}"
PREFIX="${PREFIX:-}"
BIN_DIR="${BIN_DIR:-}"
BASE_URL="${BASE_URL:-}"
ADD_TO_PATH=1

version_explicit=0
if [ -n "$VERSION" ] && [ "$VERSION" != latest ] && [ "$VERSION" != dev ]; then
  version_explicit=1
fi

die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }
info() { printf 'install.sh: %s\n' "$*"; }

usage() {
  cat <<'EOF'
Uso: sh install.sh [OPCIONES] [VERSION]

Instala xroot-distro y xd desde un release de GitHub y verifica el SHA256
del tarball contra el SHA256SUMS publicado.

Opciones:
  -v, --version VERSION   Tag del release (por defecto: el ultimo publicado)
  -a, --arch ARCH         x86_64 | aarch64 | armv7 | i686 | riscv64
                          (por defecto: detectado con uname -m)
  -p, --prefix PREFIX     Prefijo de instalacion (instala en PREFIX/bin)
  -b, --bin-dir DIR       Directorio exacto de los binarios
  -l, --local-bin         Instalar en ~/.local/bin (no requiere root)
  -s, --system            Instalar en /usr/local/bin (requiere root)
      --no-modify-path    No anadir ~/.local/bin a los perfiles del shell
  -r, --repo OWNER/REPO   Repositorio GitHub (por defecto: el de este repo)
  -h, --help              Muestra esta ayuda

Por defecto se instala en /usr/bin; si no hay permisos, se usa ~/.local/bin.
Los releases oficiales son para Linux x86_64 con glibc.
En Alpine/musl compila desde fuente: make binaries && sudo make tool.

Variables de entorno: VERSION, ARCH, PREFIX, BIN_DIR, REPO, BASE_URL.
BASE_URL permite usar un espejo o un directorio local (file://...) en pruebas.

Ejemplos:
  curl -fsSL https://raw.githubusercontent.com/itskreisler/xroot-distro/main/install.sh | sh
  curl -fsSL .../install.sh | sudo sh
  curl -fsSL .../install.sh | sh -s -- --local-bin
  sh install.sh v0.1.3
  BASE_URL=file:///tmp/dist sh install.sh -p /tmp/xroot-install
EOF
}

positional_version=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -v|--version)
      [ "$#" -ge 2 ] || die "$1 requiere VERSION"
      VERSION="$2"
      version_explicit=1
      shift 2
      ;;
    --version=*)
      VERSION="${1#*=}"
      version_explicit=1
      shift
      ;;
    -a|--arch)
      [ "$#" -ge 2 ] || die "$1 requiere ARCH"
      ARCH="$2"
      shift 2
      ;;
    --arch=*)
      ARCH="${1#*=}"
      shift
      ;;
    -p|--prefix)
      [ "$#" -ge 2 ] || die "$1 requiere PREFIX"
      PREFIX="$2"
      shift 2
      ;;
    --prefix=*)
      PREFIX="${1#*=}"
      shift
      ;;
    -b|--bin-dir)
      [ "$#" -ge 2 ] || die "$1 requiere DIR"
      BIN_DIR="$2"
      shift 2
      ;;
    --bin-dir=*)
      BIN_DIR="${1#*=}"
      shift
      ;;
    -l|--local-bin)
      : "${HOME:?HOME no definido; usa -b/--bin-dir}"
      BIN_DIR="$HOME/.local/bin"
      shift
      ;;
    -s|--system)
      BIN_DIR="/usr/local/bin"
      shift
      ;;
    --no-modify-path)
      ADD_TO_PATH=0
      shift
      ;;
    -r|--repo)
      [ "$#" -ge 2 ] || die "$1 requiere OWNER/REPO"
      REPO="$2"
      shift 2
      ;;
    --repo=*)
      REPO="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "opcion desconocida: $1"
      ;;
    *)
      [ -z "$positional_version" ] || die "version duplicada: $1"
      positional_version="$1"
      shift
      ;;
  esac
done
if [ -n "$positional_version" ]; then
  [ "$version_explicit" -eq 0 ] || die "version duplicada (usa solo -v/--version o el argumento posicional)"
  VERSION="$positional_version"
  version_explicit=1
fi
[ "$#" -eq 0 ] || die "argumentos inesperados: $*"

# El marcador __REPO__ se resuelve al repositorio real o a GITHUB_REPOSITORY.
if [ "$REPO" = "__REPO__" ]; then
  REPO="${GITHUB_REPOSITORY:-itskreisler/xroot-distro}"
fi

case "$REPO" in
  */*) ;;
  *) die "REPO debe tener forma owner/repo: $REPO" ;;
esac

# -p conserva el significado historico de prefijo (PREFIX/bin). -b y
# --local-bin fijan el directorio exacto de los binarios.
if [ -z "$BIN_DIR" ] && [ -n "$PREFIX" ]; then
  BIN_DIR="$PREFIX/bin"
fi

if [ -z "$BIN_DIR" ]; then
  BIN_DIR="/usr/bin"
  if [ ! -d "$BIN_DIR" ] || [ ! -w "$BIN_DIR" ]; then
    : "${HOME:?HOME no definido; usa -b/--bin-dir}"
    BIN_DIR="$HOME/.local/bin"
    info "sin permisos en /usr/bin; usando $BIN_DIR"
  fi
fi
BIN_DIR="${BIN_DIR%/}"
[ -n "$BIN_DIR" ] || die "el directorio de instalacion no puede estar vacio"

if [ "$BIN_DIR" = "/usr/local/bin" ] && [ "$(id -u)" -ne 0 ]; then
  die "--system requiere root (usa: curl ... | sudo sh -s -- --system)"
fi

if [ -z "$ARCH" ]; then
  case "$(uname -m)" in
    x86_64|amd64) ARCH=x86_64 ;;
    aarch64|arm64) ARCH=aarch64 ;;
    armv7*) ARCH=armv7 ;;
    i386|i486|i586|i686) ARCH=i686 ;;
    riscv64) ARCH=riscv64 ;;
    *) die "arquitectura no soportada: $(uname -m) (usa -a/--arch)" ;;
  esac
fi
case "$ARCH" in
  x86_64|aarch64|armv7|i686|riscv64) ;;
  *) die "arquitectura no soportada: $ARCH" ;;
esac

musl=0
if command -v ldd >/dev/null 2>&1; then
  ldd_version="$(ldd --version 2>&1 || true)"
  if printf '%s' "$ldd_version" | grep -qi musl; then
    musl=1
  elif printf '%s' "$ldd_version" | grep -qi 'glibc\|gnu libc\|gnu c library'; then
    musl=0
  else
    # BusyBox ldd on Alpine may not understand --version; fall back to the loader.
    for candidate in /lib/ld-musl-*.so.1; do
      if [ -e "$candidate" ]; then
        musl=1
        break
      fi
    done
  fi
else
  for candidate in /lib/ld-musl-*.so.1; do
    if [ -e "$candidate" ]; then
      musl=1
      break
    fi
  done
fi
if [ "$musl" -eq 1 ]; then
  die "este release requiere glibc; en Alpine/musl compila desde fuente: make binaries && sudo make tool"
fi

if [ -z "$BASE_URL" ]; then
  case "$VERSION" in
    ''|latest|dev)
      BASE_URL="https://github.com/${REPO}/releases/latest/download"
      ;;
    v*)
      BASE_URL="https://github.com/${REPO}/releases/download/${VERSION}"
      ;;
    *)
      BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION}"
      ;;
  esac
fi
BASE_URL="${BASE_URL%/}"
ASSET="xroot-distro-linux-${ARCH}.tar.gz"

for tool in tar mktemp awk uname id; do
  command -v "$tool" >/dev/null 2>&1 || die "falta la herramienta: $tool"
done

fetch() {
  fetch_url="$1"
  fetch_out="$2"
  info "descargando $fetch_url"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 3 --retry-delay 1 --connect-timeout 15 -o "$fetch_out" "$fetch_url" \
      || die "no se pudo descargar $fetch_url"
  elif command -v wget >/dev/null 2>&1; then
    wget -q -O "$fetch_out" "$fetch_url" || die "no se pudo descargar $fetch_url"
  else
    die "no hay curl ni wget; instala uno y reintenta"
  fi
}

sha256_of() {
  sha_file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$sha_file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$sha_file" | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$sha_file" | awk '{print $NF}'
  else
    return 1
  fi
}

tmp="$(mktemp -d)" || die "no se pudo crear el directorio temporal"
tmp_xroot=""
tmp_xd=""
cleanup() {
  rm -rf "$tmp"
  if [ -n "$tmp_xroot" ]; then rm -f "$tmp_xroot"; fi
  if [ -n "$tmp_xd" ]; then rm -f "$tmp_xd"; fi
}
trap cleanup 0
trap 'exit 130' 2
trap 'exit 143' 15

fetch "$BASE_URL/SHA256SUMS" "$tmp/SHA256SUMS"
fetch "$BASE_URL/$ASSET" "$tmp/$ASSET"
[ -s "$tmp/$ASSET" ] || die "el archivo descargado esta vacio: $ASSET"

expected="$(awk -v a="$ASSET" '{ name=$NF; sub(/^\*/, "", name); if (name == a) { print $1; exit } }' "$tmp/SHA256SUMS")" \
  || die "awk es necesario para leer SHA256SUMS"
[ -n "$expected" ] || die "$ASSET no aparece en SHA256SUMS"
[ "${#expected}" -eq 64 ] || die "SHA256 invalido para $ASSET en SHA256SUMS"
case "$expected" in
  *[!0-9a-fA-F]*) die "SHA256 invalido para $ASSET en SHA256SUMS" ;;
esac

actual="$(sha256_of "$tmp/$ASSET")" || die "no hay herramienta SHA-256 (instala coreutils, perl-digest-sha u openssl)"
expected_lc="$(printf '%s' "$expected" | tr 'A-F' 'a-f')"
actual_lc="$(printf '%s' "$actual" | tr 'A-F' 'a-f')"
[ "$actual_lc" = "$expected_lc" ] \
  || die "SHA256 no coincide para $ASSET (esperado $expected_lc, obtenido $actual_lc)"
info "SHA256 verificado para $ASSET"

mkdir -p "$tmp/pkg"
tar -xzf "$tmp/$ASSET" -C "$tmp/pkg" || die "no se pudo extraer $ASSET"
[ -f "$tmp/pkg/xroot-distro" ] || die "el tarball no contiene xroot-distro"
[ -f "$tmp/pkg/xd" ] || die "el tarball no contiene xd"

if [ -d "$BIN_DIR" ]; then
  [ -w "$BIN_DIR" ] || die "no se puede escribir en $BIN_DIR (usa --local-bin o ejecuta con sudo)"
else
  mkdir -p "$BIN_DIR" 2>/dev/null || die "no se pudo crear $BIN_DIR (usa --local-bin o ejecuta con sudo)"
fi

tmp_xroot="$BIN_DIR/.xroot-distro.tmp.$$"
tmp_xd="$BIN_DIR/.xd.tmp.$$"
if command -v install >/dev/null 2>&1; then
  install -m 0755 "$tmp/pkg/xroot-distro" "$tmp_xroot" || die "no se pudo escribir $tmp_xroot"
  install -m 0755 "$tmp/pkg/xd" "$tmp_xd" || die "no se pudo escribir $tmp_xd"
else
  cp "$tmp/pkg/xroot-distro" "$tmp_xroot" || die "no se pudo escribir $tmp_xroot"
  cp "$tmp/pkg/xd" "$tmp_xd" || die "no se pudo escribir $tmp_xd"
  chmod 0755 "$tmp_xroot" "$tmp_xd" || die "no se pudo hacer ejecutables los binarios"
fi
mv -f "$tmp_xroot" "$BIN_DIR/xroot-distro" || die "no se pudo reemplazar $BIN_DIR/xroot-distro"
mv -f "$tmp_xd" "$BIN_DIR/xd" || die "no se pudo reemplazar $BIN_DIR/xd"
tmp_xroot=""
tmp_xd=""

"$BIN_DIR/xd" help >/dev/null 2>&1 \
  || die "el binario instalado no responde; puede que este release no sea compatible con este sistema"
info "instalado xroot-distro y xd en $BIN_DIR"

case "$BIN_DIR" in
  "$HOME/.local/bin")
    if [ -n "${GITHUB_PATH:-}" ] && [ -w "$GITHUB_PATH" ]; then
      printf '%s\n' "$BIN_DIR" >> "$GITHUB_PATH"
    fi

    in_path=0
    case ":$PATH:" in
      *":$BIN_DIR:"*) in_path=1 ;;
    esac

    if [ "$in_path" -eq 1 ]; then
      info "$BIN_DIR ya esta en PATH"
    elif [ "$ADD_TO_PATH" -eq 0 ]; then
      info "no se modifica PATH; anade $BIN_DIR manualmente"
    else
      profile=""
      already=0

      # Otro instalador (uv, rustup, pipx, la distro...) puede haber anadido
      # ~/.local/bin antes. En ese caso no duplicamos la linea.
      for rel in .profile .bashrc .bash_profile .bash_login .zshrc .zshenv; do
        candidate="$HOME/$rel"
        if [ -f "$candidate" ] && grep -qF '.local/bin' "$candidate" 2>/dev/null; then
          already=1
          profile="$candidate"
          break
        fi
      done
      if [ "$already" -eq 0 ] && [ -n "${ZDOTDIR:-}" ]; then
        for rel in .zshrc .zshenv; do
          candidate="$ZDOTDIR/$rel"
          if [ -f "$candidate" ] && grep -qF '.local/bin' "$candidate" 2>/dev/null; then
            already=1
            profile="$candidate"
            break
          fi
        done
      fi
      if [ "$already" -eq 0 ] && [ -f "$HOME/.config/fish/config.fish" ] \
        && grep -qF '.local/bin' "$HOME/.config/fish/config.fish" 2>/dev/null; then
        already=1
        profile="$HOME/.config/fish/config.fish"
      fi
      if [ "$already" -eq 0 ]; then
        for candidate in "$HOME"/.config/fish/conf.d/*.fish; do
          [ -f "$candidate" ] || continue
          if grep -qF '.local/bin' "$candidate" 2>/dev/null; then
            already=1
            profile="$candidate"
            break
          fi
        done
      fi

      if [ "$already" -eq 1 ]; then
        info "$BIN_DIR ya esta referenciado en $profile (abre un shell nuevo o carga ese archivo)"
      else
        case "$(basename "${SHELL:-sh}")" in
          zsh)
            if [ -n "${ZDOTDIR:-}" ]; then
              profile="$ZDOTDIR/.zshrc"
            else
              profile="$HOME/.zshrc"
            fi
            ;;
          bash)
            if [ -f "$HOME/.bashrc" ]; then
              profile="$HOME/.bashrc"
            elif [ -f "$HOME/.bash_profile" ]; then
              profile="$HOME/.bash_profile"
            else
              profile="$HOME/.profile"
            fi
            ;;
          fish)
            mkdir -p "$HOME/.config/fish/conf.d" 2>/dev/null \
              || die "no se pudo crear $HOME/.config/fish/conf.d"
            profile="$HOME/.config/fish/conf.d/xroot-distro.fish"
            {
              printf '\n# Anadido por el instalador de xroot-distro\n'
              # shellcheck disable=SC2016 # literal fish variables for the generated file
              printf 'if not contains "%s" $PATH\n' "$BIN_DIR"
              # shellcheck disable=SC2016
              printf '    set -gx PATH "%s" $PATH\n' "$BIN_DIR"
              printf 'end\n'
            } >> "$profile" 2>/dev/null || die "no se pudo actualizar $profile"
            info "anadido $BIN_DIR a PATH en $profile"
            info "abre un shell fish nuevo o ejecuta: source \"$profile\""
            profile=""
            ;;
          *)
            if [ -f "$HOME/.profile" ]; then
              profile="$HOME/.profile"
            else
              profile="$HOME/.bashrc"
            fi
            ;;
        esac

        if [ -n "$profile" ]; then
          {
            printf '\n# Anadido por el instalador de xroot-distro\n'
            # shellcheck disable=SC2016 # literal $HOME/$PATH for the generated profile
            printf 'export PATH="$HOME/.local/bin:$PATH"\n'
          } >> "$profile" 2>/dev/null || die "no se pudo actualizar $profile"
          info "anadido $BIN_DIR a PATH en $profile"
          info "abre un shell nuevo o ejecuta: . \"$profile\""
        fi
      fi
    fi
    ;;
  *)
    in_path=0
    case ":$PATH:" in
      *":$BIN_DIR:"*) in_path=1 ;;
    esac
    if [ -n "${GITHUB_PATH:-}" ] && [ -w "$GITHUB_PATH" ]; then
      printf '%s\n' "$BIN_DIR" >> "$GITHUB_PATH"
    fi
    if [ "$in_path" -eq 0 ]; then
      info "aviso: $BIN_DIR no esta en PATH; ejecuta $BIN_DIR/xd o anadelo manualmente"
    fi
    ;;
esac

printf 'Instalado: %s/xroot-distro y %s/xd\n' "$BIN_DIR" "$BIN_DIR"
printf 'Prueba: %s/xd help\n' "$BIN_DIR"
