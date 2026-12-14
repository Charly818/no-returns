#!/usr/bin/env bash
# Встановлює Godot і лише потрібні експортні шаблони (для CI та локально).
# Використання: tools/ci_install_godot.sh <шаблон-glob> [ще glob...]
#   напр.: tools/ci_install_godot.sh 'web_nothreads_*'
#          tools/ci_install_godot.sh 'android_*'
#          tools/ci_install_godot.sh 'ios.zip'
# Кладе бінарник у ~/.local/bin/godot (Linux) або ~/.local/bin/godot -> Godot.app (macOS).
set -euo pipefail

VER="${GODOT_VERSION:-4.7.1}"
TAG="${VER}-stable"
URL="https://github.com/godotengine/godot/releases/download/${TAG}"
WORK="${RUNNER_TEMP:-/tmp}/godot-dl"
mkdir -p "$WORK" "$HOME/.local/bin"

case "$(uname -s)" in
  Linux)
    TPL_DIR="$HOME/.local/share/godot/export_templates/${VER}.stable"
    if [ ! -x "$HOME/.local/bin/godot" ]; then
      curl -fsSL -o "$WORK/godot.zip" "$URL/Godot_v${TAG}_linux.x86_64.zip"
      unzip -q -o "$WORK/godot.zip" -d "$WORK"
      install -m 755 "$WORK/Godot_v${TAG}_linux.x86_64" "$HOME/.local/bin/godot"
    fi
    ;;
  Darwin)
    TPL_DIR="$HOME/Library/Application Support/Godot/export_templates/${VER}.stable"
    if [ ! -d "$HOME/.local/Godot.app" ]; then
      curl -fsSL -o "$WORK/godot.zip" "$URL/Godot_v${TAG}_macos.universal.zip"
      unzip -q -o "$WORK/godot.zip" -d "$HOME/.local"
    fi
    ln -sf "$HOME/.local/Godot.app/Contents/MacOS/Godot" "$HOME/.local/bin/godot"
    ;;
  *) echo "unsupported OS" >&2; exit 1 ;;
esac

mkdir -p "$TPL_DIR"
need=0
for g in "$@"; do
  compgen -G "$TPL_DIR/$g" >/dev/null || need=1
done
if [ "$need" = 1 ]; then
  # Повний .tpz (~1.3 ГБ): range-запити GitHub тут не працюють, тож качаємо цілком.
  curl -fsSL -o "$WORK/templates.tpz" "$URL/Godot_v${TAG}_export_templates.tpz"
  pats=("templates/version.txt")
  for g in "$@"; do pats+=("templates/$g"); done
  unzip -q -j -o "$WORK/templates.tpz" "${pats[@]}" -d "$TPL_DIR"
  rm -f "$WORK/templates.tpz"
fi

echo "$HOME/.local/bin" >> "${GITHUB_PATH:-/dev/null}"
"$HOME/.local/bin/godot" --version
ls -la "$TPL_DIR"
