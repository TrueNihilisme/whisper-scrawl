#!/bin/bash
# Installs Scrawl + whisper-scrawl on an Apple silicon Mac in one go:
# Homebrew (if missing), Scrawl, whisper.cpp, this wrapper, the Whisper model (checked by SHA-256),
# and the two keys in ~/.config/scrawl/config.json. Safe to run again: finished steps are skipped.
#
# Run it so it keeps the terminal (Homebrew asks for the password):
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/TrueNihilisme/whisper-scrawl/main/install.sh)"
# Language: WHISPER_LANG=pl (any Whisper code, or auto); default uk.
set -euo pipefail

LANG_CODE="${WHISPER_LANG:-uk}"
WRAPPER_DIR="$HOME/whisper-scrawl"
WRAPPER_URL="https://raw.githubusercontent.com/TrueNihilisme/whisper-scrawl/main/whisper-scrawl"
MODEL_DIR="$HOME/.local/share/whisper-models"
MODEL="$MODEL_DIR/ggml-large-v3-turbo-q8_0.bin"
MODEL_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q8_0.bin"
MODEL_SHA="317eb69c11673c9de1e1f0d459b253999804ec71ac4c23c17ecf5fbe24e259a1"
BREW=/opt/homebrew/bin/brew

say()  { printf '\n\033[1;36m▶ %s\033[0m\n' "$1"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() { printf '\n\033[1;31m✗ %s\033[0m\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || fail "Цей встановлювач лише для Mac."
[ "$(uname -m)" = arm64 ]  || fail "Scrawl працює лише на Mac з процесором Apple (M1 і новіші)."

say "1/6 Homebrew"
if [ -x "$BREW" ]; then
  ok "вже встановлено"
else
  echo "  Зараз попросить пароль від Mac (символи не видно, це нормально) і натиснути Enter."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  [ -x "$BREW" ] || fail "Homebrew не встановився. Запустіть команду ще раз."
  # Homebrew's own "Next steps" for the default zsh: put brew on PATH in new terminals.
  if [ "${SHELL##*/}" = zsh ] && ! grep -qs 'brew shellenv' "$HOME/.zprofile"; then
    printf '\neval "$(%s shellenv zsh)"\n' "$BREW" >> "$HOME/.zprofile"
  fi
  ok "встановлено"
fi
eval "$("$BREW" shellenv bash)"

say "2/6 Scrawl"
if [ -d /Applications/Scrawl.app ]; then
  ok "вже встановлено"
else
  brew install --cask kitlangton/tap/scrawl
  ok "встановлено"
fi

say "3/6 whisper.cpp (розпізнавання мови)"
if command -v whisper-cli >/dev/null; then
  ok "вже встановлено"
else
  brew install whisper.cpp
  ok "встановлено"
fi

say "4/6 Обгортка whisper-scrawl"
mkdir -p "$WRAPPER_DIR"
curl -fsSL "$WRAPPER_URL" -o "$WRAPPER_DIR/whisper-scrawl.tmp"
mv "$WRAPPER_DIR/whisper-scrawl.tmp" "$WRAPPER_DIR/whisper-scrawl"
chmod +x "$WRAPPER_DIR/whisper-scrawl"
ok "$WRAPPER_DIR/whisper-scrawl"

say "5/6 Модель Whisper (874 МБ, кілька хвилин)"
mkdir -p "$MODEL_DIR"
sha_ok() { [ -f "$MODEL" ] && [ "$(shasum -a 256 "$MODEL" | cut -d' ' -f1)" = "$MODEL_SHA" ]; }
if sha_ok; then
  ok "вже завантажено"
else
  curl -fL --retry 3 -C - -o "$MODEL" "$MODEL_URL" || true
  if ! sha_ok; then
    rm -f "$MODEL"
    fail "Модель завантажилась пошкодженою. Перевірте інтернет і запустіть команду ще раз."
  fi
  ok "завантажено і перевірено"
fi

say "6/6 Налаштування Scrawl"
# Quit Scrawl while its config is edited; it is reopened below.
osascript -e 'quit app id "dev.kitlangton.scrawl"' >/dev/null 2>&1 || true
sleep 2
/usr/bin/python3 - "$WRAPPER_DIR/whisper-scrawl" "$MODEL" "$LANG_CODE" <<'EOF'
import json, os, sys
wrapper, model, lang = sys.argv[1:4]
path = os.path.expanduser("~/.config/scrawl/config.json")
cfg = {}
if os.path.exists(path):
    with open(path) as f:
        cfg = json.load(f)
cfg["transcriber"] = "command"
cfg["transcribeCommand"] = [wrapper, "--model", model, "--language", lang, "{audio}"]
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
EOF
ok "мова: $LANG_CODE"
open -b dev.kitlangton.scrawl

printf '\n\033[1;32mГотово!\033[0m Scrawl відкрито. Якщо він покаже вікно з дозволами, натисніть усі кнопки «Дозволити».\n'
printf 'Запис: ⌥⇧S (Option+Shift+S) — почати і закінчити. Вставити в чат агента: ⌥⇧V.\n\n'
