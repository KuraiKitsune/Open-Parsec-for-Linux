#!/bin/sh
# Arch Linux (and Arch-based: CachyOS, EndeavourOS, Manjaro...) installer for Open Parsec.
#
# Port of the release's Debian/Ubuntu install.sh. The distro-neutral parts
# (scripts/install-openparsec.sh, setup-desktop.py, open-parsec-login) are reused
# unchanged; only the platform check and dependency installation are replaced,
# plus an x-terminal-emulator shim, because Arch has no Debian alternatives system
# and the control panel opens sudo prompts through that command.
#
# Usage: ./install-arch.sh [--check | --uninstall] [ARCHIVE.tar.gz | EXTRACTED_DIR]
#   With no path, uses the newest open-parsec-*-linux-x86_64.tar.gz next to this script.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
mode=install
src=
for arg in "$@"; do
    case "$arg" in
        --check) mode=check;;
        --uninstall) mode=uninstall;;
        -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
        -*) echo "Unknown option: $arg" >&2; exit 2;;
        *) src=$arg;;
    esac
done

die() { echo "$*" >&2; exit 2; }

# ---- Platform checks (replace the Ubuntu-only gate) -------------------------
[ "$(id -u)" != 0 ] || die 'Run this as your normal desktop user, not with sudo.'
[ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || die 'This installer supports Linux x86_64 only.'
. /etc/os-release
case " ${ID:-} ${ID_LIKE:-} " in
    *" arch "*) ;;
    *) die "This installer is for Arch-based systems (found: ${PRETTY_NAME:-unknown}). Use the upstream install.sh on Ubuntu.";;
esac
for cmd in sudo pacman systemctl python3 sha256sum tar; do
    command -v "$cmd" >/dev/null || die "Missing required command: $cmd"
done
[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || die 'Run from a terminal in your graphical desktop session.'

shim=/usr/local/bin/x-terminal-emulator
shim_marker='# open-parsec-arch shim'

# ---- Uninstall -------------------------------------------------------------
if [ "$mode" = uninstall ]; then
    sudo -v
    systemctl --user disable --now open-parsec-session.service 2>/dev/null || true
    rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/org.openparsec.Desktop.desktop"
    sudo systemctl disable --now open-parsecd.service 2>/dev/null || true
    sudo rm -f /etc/systemd/system/open-parsecd.service /etc/systemd/user/open-parsec-session.service \
        /usr/share/applications/org.openparsec.Desktop.desktop /usr/share/applications/open-parsec.desktop \
        /usr/share/icons/hicolor/256x256/apps/org.openparsec.Desktop.png \
        /usr/local/bin/open-parsec /usr/local/bin/open-parsec-login
    sudo rm -rf /opt/open-parsec
    if [ -f "$shim" ] && grep -qF "$shim_marker" "$shim"; then sudo rm -f "$shim"; fi
    sudo systemctl daemon-reload
    systemctl --user daemon-reload || true
    sudo update-desktop-database /usr/share/applications 2>/dev/null || true
    printf 'Open Parsec removed. Settings and the Parsec session token were kept in\n/etc/openparsec and ~/.config/openparsec; delete them yourself if you want them gone.\n'
    exit 0
fi

# ---- Locate and verify the release ----------------------------------------
if [ -z "$src" ]; then
    src=$(ls -1 "$here"/open-parsec-*-linux-x86_64.tar.gz 2>/dev/null | sort -V | tail -n 1)
    [ -n "$src" ] || die "No open-parsec-*-linux-x86_64.tar.gz found next to $0; pass an archive or extracted directory."
fi

if [ -d "$src" ]; then
    root=$(cd "$src" && pwd)
else
    [ -f "$src" ] || die "Not found: $src"
    archive=$(cd "$(dirname "$src")" && pwd)/$(basename "$src")
    name=$(basename "$archive")
    sums=$(dirname "$archive")/SHA256SUMS
    if [ -f "$sums" ] && grep -q "  $name\$" "$sums"; then
        (cd "$(dirname "$archive")" && grep "  $name\$" SHA256SUMS | sha256sum -c -) || die 'Checksum mismatch: refusing to install.'
    else
        echo "Warning: no SHA256SUMS entry for $name; skipping checksum verification." >&2
    fi
    top=$(tar -tzf "$archive" | head -n 1 | cut -d/ -f1)
    case "$top" in open-parsec-*) ;; *) die "Unexpected archive layout in $name";; esac
    work=$(dirname "$archive")/build
    mkdir -p "$work"
    rm -rf "${work:?}/$top"
    tar -xzf "$archive" -C "$work"
    root=$work/$top
fi
[ -f "$root/scripts/install-openparsec.sh" ] || die "$root does not look like an Open Parsec release or checkout."
cd "$root"

# Runtime dependencies (Ubuntu package -> Arch package):
#   python3-gi, gir1.2-gtk-3.0     -> python-gobject, gtk3
#   libayatana-appindicator3-1     -> libayatana-appindicator
#   desktop-file-utils             -> desktop-file-utils
#   libvulkan1 / libegl1 / libgbm1 -> vulkan-icd-loader / libglvnd / mesa
#   libpulse0 / libopus0 / libssl3 -> libpulse / opus / openssl
#   ca-certificates                -> ca-certificates
#   (dlopen'd by the daemon)       -> libva, systemd-libs
deps='python python-gobject gtk3 libayatana-appindicator desktop-file-utils vulkan-icd-loader libglvnd mesa libpulse opus openssl ca-certificates libva systemd-libs'
# xterm was only there as a fallback x-terminal-emulator; pulled in only if no terminal is found.
terms='konsole gnome-terminal kgx ptyxis xfce4-terminal alacritty kitty foot wezterm xterm'
have_term=
for t in $terms; do command -v "$t" >/dev/null && { have_term=$t; break; }; done

if [ "$mode" = check ]; then
    echo "Platform: ${PRETTY_NAME:-$ID} / $(uname -m)"
    echo "Release: $root"
    if [ -x bin/open-parsecd ] && [ -x bin/open-parsec-probe ]; then echo 'Release binaries: available'; else echo 'Source checkout: Cargo is required to build the host'; fi
    # shellcheck disable=SC2086
    missing=$(pacman -T $deps || true)
    if [ -n "$missing" ]; then echo "Packages to install: $(echo "$missing" | tr '\n' ' ')"; else echo 'Packages: all present'; fi
    if command -v x-terminal-emulator >/dev/null; then echo "x-terminal-emulator: $(command -v x-terminal-emulator)"
    elif [ -n "$have_term" ]; then echo "x-terminal-emulator: will be created, using $have_term"
    else echo 'x-terminal-emulator: will be created, using xterm (to be installed)'; fi
    lspci 2>/dev/null | grep -qi nvidia && { command -v nvidia-modprobe >/dev/null && echo 'NVIDIA: nvidia-modprobe present' || echo 'NVIDIA: nvidia-modprobe missing (install nvidia-utils)'; }
    echo 'Preflight passed. No changes made.'
    exit 0
fi

printf '\nOpen Parsec setup (Arch)\nDependencies, application launcher and automatic hosting will be installed.\nDrivers, display modes and desktop automatic login are not changed.\n\n'
sudo -v
[ -n "$have_term" ] || deps="$deps xterm"
# shellcheck disable=SC2086
sudo pacman -S --needed --noconfirm $deps

if [ ! -x bin/open-parsecd ] || [ ! -x bin/open-parsec-probe ]; then
    command -v cargo >/dev/null || die 'Install Rust (sudo pacman -S rustup && rustup default stable), then run again. Release archives include binaries and do not need Rust.'
    sudo pacman -S --needed --noconfirm base-devel pkgconf
    sh scripts/build-openparsec.sh release
fi

# Debian's x-terminal-emulator is called as: x-terminal-emulator -e CMD ARGS...
if ! command -v x-terminal-emulator >/dev/null; then
    tmp=$(mktemp)
    cat >"$tmp" <<EOF
#!/bin/sh
$shim_marker: Debian-style x-terminal-emulator for Arch.
[ "\${1:-}" = -e ] && shift
for t in \${TERMINAL:-} $terms; do
    command -v "\$t" >/dev/null || continue
    case "\$t" in
        konsole|xterm|alacritty) [ \$# -gt 0 ] && exec "\$t" -e "\$@"; exec "\$t";;
        xfce4-terminal) exec "\$t" -x "\$@";;
        gnome-terminal|kgx|ptyxis) exec "\$t" -- "\$@";;
        wezterm) exec wezterm start -- "\$@";;
        *) exec "\$t" "\$@";;
    esac
done
echo 'x-terminal-emulator: no terminal emulator found' >&2; exit 1
EOF
    sudo install -m 755 "$tmp" "$shim"
    rm -f "$tmp"
fi

# The rest is the upstream flow, unchanged.
sudo sh scripts/install-openparsec.sh
systemctl --user daemon-reload
systemctl --user enable --now open-parsec-session.service
python3 scripts/setup-desktop.py
printf '\nSign in to your Parsec account. Credentials are entered only in this terminal.\n'
sudo open-parsec-login --install
sudo systemctl enable --now open-parsecd.service
printf '\nSetup complete. Hosting starts at boot; the panel indicator starts at desktop login.\nFor unattended desktop access, enable automatic login in your desktop settings.\n'
python3 /opt/open-parsec/apps/control/desktop_app.py --background >/dev/null 2>&1 &
