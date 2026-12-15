# shellcheck shell=bash
# ./setup desktops: make SDDM the login screen, then, from a Niri session started by it, remove the desktops that were
# here before. Nothing goes without the full list and a yes; -y only prints the list.

# Package names (extended regex) by desktop, over apt, dnf and pacman names.
declare -gA DESKTOP_PACKAGES=(
    [GNOME]='gnome|gnome-core|task-gnome-desktop|ubuntu-desktop(-minimal)?|ubuntu-session|gnome-shell(-.*)?|gnome-session(-.*)?|gnome-control-center(-.*)?|gnome-initial-setup|gnome-remote-desktop|gnome-software(-.*)?|gnome-tour|gnome-tweaks|gnome-browser-connector|gnome-user-docs|gnome-user-share|gnome-classic-session|mutter|mutter-common(-bin)?'
    [KDE]='kde-full|kde-standard|kde-plasma-desktop|task-kde-desktop|kubuntu-desktop|plasma-meta|plasma-desktop(-.*)?|plasma-workspace(-.*)?|plasma-session-.*|plasma-discover(-.*)?|plasma-welcome|plasma-nm|plasma-pa|plasma-systemmonitor|plasma-vault|plasma-thunderbolt|plasma-firewall|plasma-disks|plasma-drkonqi|plasmashell|kwin|kwin-(wayland|x11|common|addons|data)|powerdevil(-.*)?|discover'
    [XFCE]='xfce4|xfce4-(goodies|session|panel|settings|notifyd|power-manager|appfinder|screensaver|pulseaudio-plugin|whiskermenu-plugin)|task-xfce-desktop|xubuntu-desktop|xfwm4|xfdesktop4?(-data|-common)?'
    [Cinnamon]='cinnamon|cinnamon-(core|common|session|desktop-environment|control-center|settings-daemon|screensaver)|task-cinnamon-desktop|muffin|muffin-common'
    [MATE]='mate|mate-desktop-environment(-.*)?|task-mate-desktop|ubuntu-mate-desktop|mate-(panel|session-manager|control-center|settings-daemon|screensaver)(-common)?|marco(-common)?'
    [LXQt]='lxqt|lxqt-(core|session|panel|config|runner|notificationd|powermanagement|globalkeys|policykit)|task-lxqt-desktop|lubuntu-desktop'
    [LXDE]='lxde|lxde-(core|common)|task-lxde-desktop|lxsession|lxpanel(-data)?'
    [Budgie]='budgie-desktop(-.*)?|budgie-core|ubuntu-budgie-desktop|budgie-(session|control-center)(-.*)?'
    [COSMIC]='cosmic|cosmic-(session|comp|panel|applets|settings|settings-daemon|launcher|applibrary|bg|notifications|osd|workspaces)|pop-desktop'
    [Pantheon]='elementary-desktop|pantheon|pantheon-shell|gala|wingpanel'
    [Deepin]='dde|deepin-desktop-environment(-.*)?|dde-(desktop|dock|session|shell|control-center|launcher)'
)
DESKTOP_LOGIN_PACKAGES='gdm3?|lightdm|lightdm-.*|(slick|unity|arctica)-greeter|lxdm|xdm|slim|wdm|plasma-login-manager|cosmic-greeter'
# Apps a desktop brings that stand alone: asked about separately.
DESKTOP_APP_PACKAGES='gnome-(calculator|calendar|characters|clocks|connections|contacts|font-viewer|logs|maps|music|snapshot|sound-recorder|system-monitor|weather|text-editor|console|terminal(-data)?|2048|chess|mahjongg|mines|nibbles|robots|sudoku|taquin|tetravex|klotski)|epiphany(-browser)?|totem|cheese|rhythmbox|shotwell|aisleriot|quadrapassel|swell-foop|simple-scan|showtime|yelp|kmail|kontact|korganizer|kaddressbook|akregator|dragonplayer|juk|k3b|konqueror|kmahjongg|kmines|kpat|ksudoku|kmouth|kmag|kwrite|elisa|systemsettings|kinfocenter|kmenuedit|khelpcenter|xfburn|parole|xfce4-(dict|taskmanager|terminal)|mousepad|ristretto'
# What the shell, or the person, needs whatever brought it; sdata/deps.toml adds the shell's own packages.
DESKTOP_KEEP='niri|sddm|quickshell.*|xorg|xorg-server|xserver-xorg(-core)?|xwayland|xorg-x11-server-(Xorg|Xwayland)|xwayland-satellite|sudo|systemd|dbus.*|polkitd?|policykit-1|pkexec|network-manager(-gnome)?|networkmanager|NetworkManager(-wifi|-wwan)?|nm-connection-editor|network-manager-applet|modemmanager|ModemManager|wpasupplicant|wpa_supplicant|bluez|blueman|gnome-keyring|libpam-gnome-keyring|gnome-keyring-pam|seahorse|libsecret-tools|xdg-desktop-portal(-.*)?|xdg-user-dirs|xdg-utils|nautilus|dolphin|thunar|nemo|evince|loupe|evolution|thunderbird|firefox.*|chromium.*|google-chrome.*|libreoffice(-core|-writer|-calc|-impress)?|pipewire(-.*)?|wireplumber|power-profiles-daemon|tuned|upower|fwupd|cups|fprintd|flatpak|kitty|foot|konsole|fish|git|jq|adwaita-icon-theme|gsettings-desktop-schemas|dconf-.*|gvfs(-.*)?|udisks2|linux-image-.*|linux|kernel(-core)?|grub.*'

_desktop_manager() {
    local m
    for m in apt-get dnf pacman; do command -v "$m" >/dev/null && { echo "$m"; return 0; }; done
    return 1
}
# INIR_TEST_DPKG_STATUS points apt at another package database, to try the planning without touching this one.
_desktop_apt() {
    LC_ALL=C apt-get ${INIR_TEST_DPKG_STATUS:+-o Dir::State::status="$INIR_TEST_DPKG_STATUS"} "$@"
}
_desktop_installed() {
    case "$1" in
        apt-get)
            if [[ -n "${INIR_TEST_DPKG_STATUS:-}" ]]; then
                awk '/^Package:/{p=$2} /^Status: install ok installed/{print p}' "$INIR_TEST_DPKG_STATUS"
            else
                dpkg-query -W -f='${db:Status-Status} ${Package}\n' | awk '$1=="installed"{print $2}'
            fi ;;
        dnf) rpm -qa --qf '%{NAME}\n' ;;
        pacman) pacman -Qq ;;
    esac | sort -u
}
# The shell's packages on this distro, as deps.toml names them.
_desktop_shell_packages() {
    local distro="$1"
    python3 - "$REPO_ROOT/sdata/deps.toml" "$distro" <<'PY' 2>/dev/null || true
import sys, tomllib
def names(v):
    if isinstance(v, str): yield v
    elif isinstance(v, list):
        for x in v: yield from names(x)
    elif isinstance(v, dict):
        for k in ("pkg", "first", "aur"): yield from names(v.get(k, []))
with open(sys.argv[1], "rb") as f:
    for dep in tomllib.load(f).get("dep", []): print(*names(dep.get(sys.argv[2], [])), sep="\n")
PY
}
# An empty package standing for the services the shell provides itself, so apt doesn't take nm-applet and blueman along
# with the desktop that provided them.
_desktop_provides_deb() {
    local dir="$1"
    mkdir -p "$dir/pkg/DEBIAN" || return 1
    cat >"$dir/pkg/DEBIAN/control" <<'CTL'
Package: inir-desktop-provides
Version: 1.0
Architecture: all
Maintainer: local <root@localhost>
Provides: polkit-1-auth-agent, notification-daemon
Section: misc
Priority: optional
Description: local marker: the shell provides a polkit agent and notifications
 Empty package for programs that ask for either.
CTL
    chmod 755 "$dir" "$dir/pkg" "$dir/pkg/DEBIAN"
    dpkg-deb --root-owner-group --build "$dir/pkg" "$dir/inir-desktop-provides.deb" >/dev/null && chmod 644 "$dir/inir-desktop-provides.deb"
}
# _desktop_plan MANAGER DEB PACKAGE...: every package that would go, or failure when the manager refuses.
_desktop_plan() {
    local manager="$1" deb="$2" out; shift 2
    case "$manager" in
        apt-get) out="$(_desktop_apt -s --no-install-recommends install ${deb:+"$deb"} "${@/%/-}")" || return 1
                 awk '$1=="Remv"||$1=="Purg"{print $2}' <<<"$out" ;;
        # --assumeno ends with an error even when the plan is good
        dnf) out="$(LC_ALL=C dnf --assumeno --setopt=clean_requirements_on_remove=False remove "$@" 2>/dev/null)" || true
             grep -q 'Remov' <<<"$out" || return 1
             awk '/^ [^ ]/ && NF>=5 && $1!="Package"{print $1}' <<<"$out" ;;
        pacman) pacman -Rc --print --print-format '%n' "$@" 2>/dev/null ;;
    esac | sort -u
}

# Fills DESKTOP_FOUND (names), DESKTOP_TARGETS (asked for), DESKTOP_GOING (everything that goes) and DESKTOP_SPARED.
desktop_cleanup_plan() {
    local manager="$1" deb="$2" with_apps="$3" distro name hits
    local -a installed=() keep=()
    DESKTOP_FOUND=() DESKTOP_TARGETS=() DESKTOP_GOING=() DESKTOP_SPARED=()
    mapfile -t installed < <(_desktop_installed "$manager")
    case "$manager" in apt-get) distro=debian ;; dnf) distro=fedora ;; *) distro=arch ;; esac
    mapfile -t keep < <({ printf '%s\n' "${installed[@]}" | grep -xE -- "$DESKTOP_KEEP"
        comm -12 <(printf '%s\n' "${installed[@]}") <(_desktop_shell_packages "$distro" | sort -u); } | sort -u)
    for name in "${!DESKTOP_PACKAGES[@]}"; do
        hits="$(printf '%s\n' "${installed[@]}" | grep -xE -- "${DESKTOP_PACKAGES[$name]}")" || continue
        DESKTOP_FOUND+=("$name")
        mapfile -t -O "${#DESKTOP_TARGETS[@]}" DESKTOP_TARGETS <<<"$hits"
    done
    hits="$(printf '%s\n' "${installed[@]}" | grep -xE -- "$DESKTOP_LOGIN_PACKAGES")" && mapfile -t -O "${#DESKTOP_TARGETS[@]}" DESKTOP_TARGETS <<<"$hits"
    if [[ "$with_apps" == yes ]]; then
        hits="$(printf '%s\n' "${installed[@]}" | grep -xE -- "$DESKTOP_APP_PACKAGES")" && mapfile -t -O "${#DESKTOP_TARGETS[@]}" DESKTOP_TARGETS <<<"$hits"
    fi
    mapfile -t DESKTOP_TARGETS < <(printf '%s\n' "${DESKTOP_TARGETS[@]}" | sed '/^$/d' | sort -u | grep -vxF -- "$(printf '%s\n' "${keep[@]}")")
    ((${#DESKTOP_TARGETS[@]})) || return 0

    local keep_list pkg plan
    keep_list="$(printf '%s\n' "${keep[@]}")"
    plan="$(_desktop_plan "$manager" "$deb" "${DESKTOP_TARGETS[@]}")" || return 1
    if grep -qxF -- "$keep_list" <<<"$plan"; then
        # One of them drags something to keep along: leave that one out.
        local -a fine=()
        for pkg in "${DESKTOP_TARGETS[@]}"; do
            if plan="$(_desktop_plan "$manager" "$deb" "$pkg")" && ! grep -qxF -- "$keep_list" <<<"$plan"; then
                fine+=("$pkg")
            else
                DESKTOP_SPARED+=("$pkg")
            fi
        done
        DESKTOP_TARGETS=("${fine[@]}")
        ((${#fine[@]})) || return 0
        plan="$(_desktop_plan "$manager" "$deb" "${fine[@]}")" || return 1
        # Together they may still reach what each alone did not.
        ! grep -qxF -- "$keep_list" <<<"$plan" || return 1
    fi
    mapfile -t DESKTOP_GOING <<<"$plan"
}

_desktop_login_screen() { basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service; }

# SDDM from the next boot on. The running login screen is left alone: stopping it ends the session.
desktop_switch_to_sddm() {
    local manager="$1" current
    if ! command -v sddm >/dev/null; then
        tui_info "Installing SDDM"
        case "$manager" in
            apt-get) sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y sddm ;;
            dnf) sudo dnf install -y sddm ;;
            pacman) sudo pacman -S --needed --noconfirm sddm ;;
        esac || return 1
    fi
    if ! compgen -G '/usr/share/wayland-sessions/niri*.desktop' >/dev/null && ! compgen -G '/usr/local/share/wayland-sessions/niri*.desktop' >/dev/null; then
        tui_error "No Niri session is installed for the login screen, so nothing was switched. Run ./setup install first"
        return 1
    fi
    extras_install_sddm_theme yes no || tui_warn "The login screen keeps SDDM's own look for now"
    current="$(_desktop_login_screen)"
    [[ ! -f /etc/X11/default-display-manager ]] || echo "$(command -v sddm)" | sudo tee /etc/X11/default-display-manager >/dev/null || return 1
    if ! sudo systemctl enable --force sddm.service; then
        [[ -z "$current" ]] || sudo systemctl enable --force "$current.service"
        return 1
    fi
    [[ "$(_desktop_login_screen)" == sddm ]]
}

run_desktops() {
    local manager deb="" work="" with_apps=no
    tui_title "Old desktops"
    manager="$(_desktop_manager)" || { tui_error "Only apt, dnf and pacman are supported"; return 1; }
    if ! command -v systemctl >/dev/null; then tui_error "This needs systemd"; return 1; fi

    if [[ "$(_desktop_login_screen)" != sddm ]]; then
        tui_info "Login screen now: $(_desktop_login_screen)"
        $ask || { tui_info "Run ./setup desktops without -y to switch to SDDM"; return 0; }
        tui_confirm "Use SDDM as the login screen from the next boot?" "yes" || return 0
        desktop_switch_to_sddm "$manager" || { tui_error "SDDM was not switched on"; return 1; }
        tui_success "SDDM starts at the next boot. Reboot, log in to Niri, then run ./setup desktops again to remove the old desktop"
        return 0
    fi
    if ! systemctl is-active --quiet sddm || [[ -z "${NIRI_SOCKET:-}" ]]; then
        tui_info "Log in to Niri through SDDM first, so it is known to work. Then run this again"
        return 0
    fi

    work="$(mktemp -d)" || return 1
    if [[ "$manager" == apt-get ]] && _desktop_provides_deb "$work"; then deb="$work/inir-desktop-provides.deb"; fi
    _run_desktops_removal "$manager" "$deb"
    local rc=$?
    rm -rf -- "$work"
    return "$rc"
}

_run_desktops_removal() {
    local manager="$1" deb="$2" with_apps=no
    if $ask && tui_confirm "Also remove the small apps they came with (calculator, maps, games…)?" "no"; then with_apps=yes; fi
    if ! desktop_cleanup_plan "$manager" "$deb" "$with_apps"; then
        tui_error "The package manager could not plan this without taking something the shell needs, so nothing was removed"
        return 1
    fi
    if ! ((${#DESKTOP_GOING[@]})); then
        tui_success "No old desktop to remove"
        return 0
    fi
    ((${#DESKTOP_FOUND[@]})) && tui_info "Found: ${DESKTOP_FOUND[*]}"
    tui_info "These ${#DESKTOP_GOING[@]} packages would be removed:"
    printf '%s\n' "${DESKTOP_GOING[@]}" | column -c "$(tput cols 2>/dev/null || echo 100)" | sed 's/^/  /'
    ((${#DESKTOP_SPARED[@]})) && tui_info "Left in place, something you use needs them: ${DESKTOP_SPARED[*]}"
    $ask || { tui_info "Nothing removed: run ./setup desktops without -y to do it"; return 0; }
    tui_confirm "Remove them?" "no" || return 0

    local -a keep=()
    case "$manager" in
        apt-get)
            # What stays must not be swept up by a later autoremove.
            mapfile -t keep < <(_desktop_installed apt-get | grep -xE -- "$DESKTOP_KEEP")
            sudo apt-mark manual "${keep[@]}" >/dev/null || return 1
            sudo apt-get --no-install-recommends -o APT::Get::Purge=true install ${deb:+"$deb"} "${DESKTOP_TARGETS[@]/%/-}" || return 1
            tui_info "Leftover libraries: check the list, then  sudo apt autoremove" ;;
        dnf) sudo dnf --setopt=clean_requirements_on_remove=False remove "${DESKTOP_TARGETS[@]}" || return 1
            tui_info "Leftover libraries: check the list, then  sudo dnf autoremove" ;;
        pacman) sudo pacman -Rc "${DESKTOP_TARGETS[@]}" || return 1
            tui_info "Leftover libraries:  pacman -Qdtq" ;;
    esac
    tui_success "Old desktop removed"
}

# After an install: switch to SDDM now, or say how to remove what is left.
desktop_cleanup_offer() {
    local manager name
    command -v systemctl >/dev/null && manager="$(_desktop_manager)" && ! is_packaged_setup || return 0
    if [[ "$(_desktop_login_screen)" != sddm ]]; then
        if $ask; then run_desktops || true; else tui_info "SDDM is not the login screen yet: ./setup desktops"; fi
        return 0
    fi
    for name in "${!DESKTOP_PACKAGES[@]}"; do
        if _desktop_installed "$manager" | grep -qxE -- "${DESKTOP_PACKAGES[$name]}"; then
            tui_info "$name is still installed. To remove it, log in to Niri through SDDM and run ./setup desktops"
        fi
    done
}
