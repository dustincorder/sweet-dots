#!/bin/sh
set -eu

sweet_dots_bootstrap() {
  bootstrap_dir="$(mktemp -d 2>/dev/null)" || bootstrap_dir=""
  if [ -z "$bootstrap_dir" ]; then
    printf 'Could not create a temporary directory / Не удалось создать временный каталог.\n' >&2
    exit 1
  fi
  trap 'rm -rf "$bootstrap_dir"' EXIT
  bootstrap_repo="$bootstrap_dir/repo"
  if command -v git >/dev/null 2>&1; then
    printf 'Downloading sweet-dots / Загрузка sweet-dots…\n'
    git clone --quiet --depth 1 https://github.com/dustincorder/sweet-dots.git "$bootstrap_repo" || true
  fi
  if [ ! -f "$bootstrap_repo/install.sh" ]; then
    bootstrap_archive="$bootstrap_dir/sweet-dots.tar.gz"
    if command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
      mkdir -p "$bootstrap_repo"
      if curl -fLsS --retry 2 -o "$bootstrap_archive" https://github.com/dustincorder/sweet-dots/archive/refs/heads/main.tar.gz && \
         tar -xzf "$bootstrap_archive" -C "$bootstrap_repo" --strip-components=1; then
        :
      fi
    fi
  fi
  if [ ! -f "$bootstrap_repo/install.sh" ]; then
    printf 'Could not download sweet-dots / Не удалось загрузить sweet-dots.\n' >&2
    exit 1
  fi
  bootstrap_status=0
  if ( : < /dev/tty ) 2>/dev/null; then
    SWEET_DOTS_BOOTSTRAPPED=1 sh "$bootstrap_repo/install.sh" "$@" < /dev/tty || bootstrap_status=$?
  else
    SWEET_DOTS_BOOTSTRAPPED=1 sh "$bootstrap_repo/install.sh" "$@" || bootstrap_status=$?
  fi
  exit "$bootstrap_status"
}

script_path=$0
repo_dir=""
if [ -n "$script_path" ] && [ -f "$script_path" ]; then
  candidate="$(CDPATH= cd -P "$(dirname "$script_path")" 2>/dev/null && pwd)" || candidate=""
  if [ -f "$candidate/install.sh" ] && [ -d "$candidate/dotfiles" ] && [ -d "$candidate/wallpapers" ]; then
    repo_dir="$candidate"
  fi
fi
if [ -z "$repo_dir" ]; then
  if [ "${SWEET_DOTS_BOOTSTRAPPED:-0}" = 1 ]; then
    printf 'Downloaded sweet-dots copy is incomplete / Загруженная копия sweet-dots неполная.\n' >&2
    exit 1
  fi
  sweet_dots_bootstrap "$@"
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/sweet-dots/backups/$timestamp"
assume_yes=false
check_updates=true
for argument in "$@"; do
  case "$argument" in
    --yes) assume_yes=true ;;
    --skip-update-check) check_updates=false ;;
    *) printf 'Usage: ./install.sh [--yes] [--skip-update-check]\n' >&2; exit 2 ;;
  esac
done
if [ "$(id -u)" = 0 ]; then
  printf 'Run as the desktop user: runuser -u <target-user> -- env HOME=<target-home> ./install.sh\n' >&2
  exit 1
fi
if ! command -v bash >/dev/null 2>&1; then
  printf 'Warning: desktop helper scripts require Bash at runtime / Внимание: скриптам рабочего стола нужен Bash.\n' >&2
fi
if ! command -v qs >/dev/null 2>&1; then
  printf 'Quickshell is optional for the new desktop shell; until installed, Waybar/SwayNC remain active.\n'
  printf 'Для нового shell: sudo pacman -S --needed quickshell (пока его нет, работает Waybar/SwayNC).\n'
fi
if command -v pacman >/dev/null 2>&1; then
  set -- \
    niri waybar rofi swaync wlogout kitty alacritty matugen awww hyprlock hypridle hyprpolkitagent \
    bash zsh fastfetch python-gobject python-cairo gtk3 gtk-layer-shell \
    dolphin kio-extras plasma-integration breeze breeze-icons grim slurp satty gpu-screen-recorder wl-clipboard cliphist imagemagick playerctl \
    networkmanager bluez pipewire pipewire-pulse libpulse wireplumber brightnessctl \
    network-manager-applet blueman pavucontrol xdg-user-dirs libnotify \
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-kde \
    inter-font ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols
  installed_names="$(LC_ALL=C pacman -Qq "$@" 2>/dev/null)" || true
  repo_names="$(LC_ALL=C pacman -Si "$@" 2>/dev/null | awk '/^Name/ {print $3}')" || true
  missing_repo=''
  missing_aur=''
  for package do
    if printf '%s\n' "$installed_names" | grep -qx "$package"; then
      continue
    fi
    if printf '%s\n' "$repo_names" | grep -qx "$package"; then
      missing_repo="$missing_repo $package"
    else
      missing_aur="$missing_aur $package"
    fi
  done
  if [ -z "$missing_repo$missing_aur" ]; then
    printf 'All required packages are installed / Все нужные пакеты установлены.\n'
  else
    printf 'Missing packages / Не хватает пакетов:%s%s\n' "$missing_repo" "$missing_aur"
    if [ -n "$missing_repo" ]; then
      printf 'Install with / Поставь через:\n  sudo pacman -S --needed%s\n' "$missing_repo"
    fi
    if [ -n "$missing_aur" ]; then
      printf 'Not in pacman repositories / Нет в репозиториях pacman:%s\n' "$missing_aur"
      if command -v yay >/dev/null 2>&1; then
        printf 'Install with / Поставь через:\n  yay -S%s\n' "$missing_aur"
      elif command -v paru >/dev/null 2>&1; then
        printf 'Install with / Поставь через:\n  paru -S%s\n' "$missing_aur"
      else
        printf 'Install them with your AUR helper / Поставь их через свой AUR helper.\n'
      fi
    fi
    printf 'Continuing without installing packages / Продолжаю без установки пакетов.\n'
  fi
else
  printf 'Package check skipped: pacman not found / Проверка пакетов пропущена: pacman не найден.\n'
fi
if $check_updates && [ "${SWEET_DOTS_BOOTSTRAPPED:-0}" = 1 ]; then
  printf 'Using a fresh GitHub main copy / Используется свежая копия GitHub main.\n'
elif $check_updates && command -v git >/dev/null && command -v timeout >/dev/null; then
  printf 'Checking GitHub / Проверка GitHub…\n'
  upstream="$(timeout 8 git ls-remote https://github.com/dustincorder/sweet-dots.git refs/heads/main 2>/dev/null | awk '{print $1}')" || upstream=''
  current="$(git -C "$repo_dir" rev-parse HEAD 2>/dev/null)" || current=''
  if [ -z "$upstream" ]; then
    printf 'Update check unavailable (offline?) / Проверка обновлений недоступна.\n'
  elif [ "$current" != "$upstream" ]; then
    if git -C "$repo_dir" merge-base --is-ancestor "$upstream" HEAD 2>/dev/null; then
      printf 'Local checkout includes changes beyond GitHub main / Локальная ветка содержит дополнительные изменения.\n'
    else
      printf 'GitHub main differs from this checkout; review updates before installing.\nGitHub main отличается от этой копии; проверь обновления перед установкой.\n'
    fi
  else
    printf 'GitHub main is current / Копия соответствует GitHub main.\n'
  fi
fi
printf 'This copies dotfiles into your home and replaces matching configs, scripts and shell settings.\nСкрипт заменит совпадающие конфиги, скрипты и настройки оболочки в домашней папке.\n'
printf 'Backups / Резервные копии: %s\n' "$backup_root"
printf 'Saved panel layout and shortcuts are preserved / Раскладка панели и свои сочетания сохраняются.\n'
if ! $assume_yes; then
  printf 'Continue / Продолжить? [y/N]: '
  read -r consent || consent=''
  case "$consent" in y|Y|yes|YES|да|Да) ;; *) exit 0 ;; esac
fi
printf 'Language / Язык [1 Русский, 2 English] (default 1): '
read -r language_choice || language_choice=''
case "$language_choice" in 2|en|EN) language="en" ;; *) language="ru" ;; esac
printf 'Number of workspaces [2/3/4] (default 2): '
read -r workspace_choice || workspace_choice=''
case "$workspace_choice" in 3|4) workspaces="$workspace_choice" ;; *) workspaces=2 ;; esac
mkdir -p "$backup_root"
python3 - "$repo_dir" "$backup_root" "$HOME" <<'PY'
import os
from pathlib import Path
import shutil
import sys

repo_dir = Path(sys.argv[1])
backup_root = Path(sys.argv[2])
home = Path(sys.argv[3])
skip = {
    '.config/niri/common.kdl',
    '.config/niri/bindings.kdl',
    '.config/niri/hyprlock.conf',
    '.config/waybar/niri/config.jsonc',
    '.config/niri/swaync/config.json',
    '.config/wlogout/layout',
    '.config/fastfetch/config.jsonc',
}


def backup(target, relative):
    backup_path = backup_root / relative
    backup_path.parent.mkdir(parents=True, exist_ok=True)
    if target.is_symlink():
        os.symlink(os.readlink(target), backup_path)
    elif target.is_dir():
        shutil.copytree(target, backup_path, symlinks=True)
    else:
        shutil.copy2(target, backup_path)


for source_file in sorted((repo_dir / 'dotfiles').rglob('*')):
    if not source_file.is_file():
        continue
    relative = source_file.relative_to(repo_dir / 'dotfiles').as_posix()
    if relative.endswith('.tmpl'):
        relative = relative[:-len('.tmpl')]
    if relative in skip:
        continue
    target = home / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() or target.is_symlink():
        backup(target, relative)
    temporary = target.parent / f'{target.name}.sweet-dots-tmp'
    temporary.write_bytes(source_file.read_bytes().replace(b'@HOME@', os.fsencode(str(home))))
    os.replace(temporary, target)
    if relative.startswith('.config/niri/scripts/'):
        target.chmod(0o755)

wallpaper_dir = home / '.local/share/niri/wallpapers'
wallpaper_dir.mkdir(parents=True, exist_ok=True)
for asset in sorted((repo_dir / 'wallpapers').iterdir()):
    if not asset.is_file() or asset.suffix.lower() not in {'.jpg', '.png'}:
        continue
    target = wallpaper_dir / asset.name
    if target.exists() or target.is_symlink():
        backup(target, target.relative_to(home))
    shutil.copyfile(asset, target)
PY
template_root="$HOME/.local/share/sweet-dots/templates"
mkdir -p "$template_root"
cp "$repo_dir/dotfiles/.config/niri/common.kdl.tmpl" "$template_root/common.kdl.tmpl"
cp "$repo_dir/dotfiles/.config/niri/bindings.kdl.tmpl" "$template_root/bindings.kdl.tmpl"
cp "$repo_dir/dotfiles/.config/waybar/niri/config.jsonc.tmpl" "$template_root/waybar-config.jsonc.tmpl"
cp "$repo_dir/dotfiles/.config/niri/swaync/config.json.tmpl" "$template_root/swaync-config.json.tmpl"
cp "$repo_dir/dotfiles/.config/wlogout/layout.tmpl" "$template_root/wlogout-layout.tmpl"
cp "$repo_dir/dotfiles/.config/wlogout/style.css.tmpl" "$template_root/wlogout-style.css.tmpl"
cp "$repo_dir/dotfiles/.config/rofi/themes/niri.rasi.tmpl" "$template_root/rofi-theme.rasi.tmpl"
cp "$repo_dir/dotfiles/.config/niri/hyprlock.template.conf.tmpl" "$template_root/hyprlock.template.conf.tmpl"
cp "$repo_dir/dotfiles/.config/fastfetch/config.jsonc" "$template_root/fastfetch-config.jsonc.tmpl"
printf 'Language / Язык: %s · workspaces / рабочих мест: %s\n' "$language" "$workspaces"
python3 "$HOME/.config/niri/scripts/settings.py" --setup --language "$language" --workspaces "$workspaces"
rm -f "$HOME/.local/share/sweet-dots/fastfetch-portrait.ansi" "$HOME/.local/share/sweet-dots/fastfetch-portrait.png"
if [ -n "${NIRI_SOCKET:-}" ]; then
  python3 "$HOME/.config/niri/scripts/wallpaper.py" --reapply-current
fi
printf 'Installed. Existing files were backed up to: %s\n' "$backup_root"
printf 'Bundled wallpapers installed; add more under ~/.local/share/niri/wallpapers.\n'
