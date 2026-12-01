#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
if [[ ! -f pubspec.yaml || ! -d android ]]; then
  echo 'Guardá este script en V370_apk, junto a pubspec.yaml.' >&2
  exit 1
fi

emulador="${1:-emulator-5554}"
if [[ $# -gt 1 || ! "$emulador" =~ ^emulator-[0-9]+$ ]]; then
  echo 'Uso: bash reiniciar_v370_emulador.sh [emulator-5554]' >&2
  exit 1
fi

if ! command -v flutter >/dev/null; then
  echo 'No se encontró Flutter en esta terminal.' >&2
  exit 1
fi

adb=''
if [[ -n "${LOCALAPPDATA:-}" ]] && command -v cygpath >/dev/null; then
  sdk_adb="$(cygpath -u "$LOCALAPPDATA")/Android/sdk/platform-tools/adb.exe"
  if [[ -x "$sdk_adb" ]]; then
    adb="$sdk_adb"
  fi
fi
if [[ -z "$adb" ]]; then
  adb="$(command -v adb || true)"
fi
if [[ -z "$adb" ]]; then
  echo 'No se encontró ADB. Abrí Git Bash con el SDK de Android configurado.' >&2
  exit 1
fi

estado="$("$adb" -s "$emulador" get-state 2>/dev/null || true)"
if [[ "${estado//$'\r'/}" != device ]]; then
  printf '%s no está listo. Abrí el emulador o indicá su ID al ejecutar el script.\n' "$emulador" >&2
  "$adb" devices -l
  exit 1
fi

printf 'Cerrando v370 en %s…\n' "$emulador"
"$adb" -s "$emulador" shell am force-stop com.example.v370_apk

echo 'Limpiando la compilación y restaurando dependencias…'
flutter clean
flutter pub get
printf 'Recompilando y abriendo v370 en %s…\n' "$emulador"
exec flutter run -d "$emulador"
