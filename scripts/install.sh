#!/bin/zsh
# Buduje MacSweep ze źródeł (Release, universal) i instaluje w /Applications.
# Użycie: ./scripts/install.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if ! xcode-select -p >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  echo "❌ Potrzebny jest Xcode (z App Store). Po instalacji uruchom: sudo xcode-select -s /Applications/Xcode.app"
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "➜ Instaluję XcodeGen przez Homebrew…"
    brew install xcodegen
  else
    echo "❌ Brak XcodeGen i Homebrew. Zainstaluj Homebrew (https://brew.sh), a potem: brew install xcodegen"
    exit 1
  fi
fi

echo "➜ Generuję projekt…"
xcodegen generate --quiet

echo "➜ Buduję MacSweep (Release)…"
xcodebuild -scheme MacSweep -configuration Release -destination 'generic/platform=macOS' build -quiet

APP="build/Release/MacSweep.app"
DEST="/Applications"
if [[ ! -w "$DEST" ]]; then
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
fi

osascript -e 'quit app "MacSweep"' >/dev/null 2>&1 || true
rm -rf "$DEST/MacSweep.app"
cp -R "$APP" "$DEST/"
echo "✅ Zainstalowano: $DEST/MacSweep.app"
echo "   Nadaj „Pełny dostęp do dysku”: Ustawienia systemowe → Prywatność i ochrona → Pełny dostęp do dysku."
open "$DEST/MacSweep.app"
