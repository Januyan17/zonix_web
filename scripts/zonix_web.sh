#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DIST="$ROOT/dist"

red() { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
bold() { printf '\033[1m%s\033[0m\n' "$*"; }

fail() {
  red "ERROR: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Zonix Admin helper

  ./scripts/zonix_web.sh web   <dev|qa|prod>   Run the admin portal in Chrome
  ./scripts/zonix_web.sh build <dev|qa|prod>   Build the web portal into dist/web-<env>
  ./scripts/zonix_web.sh apk   <dev|qa|prod>   Build the Android admin app APK
  ./scripts/zonix_web.sh status                Show branch and which settings files exist

Prod uses .env. Dev and QA use .env.dev and .env.qa.
Anything for prod asks you to type "prod" first.
EOF
}

check_env() {
  case "$1" in
    dev | qa) [ -f ".env.$1" ] || fail ".env.$1 is missing. Restore it from your backup." ;;
    prod) ;;
    *) fail "Unknown environment '$1'. Use dev, qa or prod." ;;
  esac
  [ -f .env ] || fail ".env is missing. Restore it from your backup (see .env.example)."
  # Prod Supabase settings are compiled in from .env, so regenerate them.
  dart run build_runner build >/dev/null || fail "Code generation failed. Run: dart run build_runner build"
}

confirm_prod() {
  bold "This is for PRODUCTION, the live admin portal: $1."
  printf 'Type prod to continue: '
  read -r answer
  [ "$answer" = "prod" ] || fail "Cancelled. Nothing was changed."
}

define_args() {
  if [ "$1" != "prod" ]; then
    echo "--dart-define-from-file=.env.$1"
  fi
}

app_version() {
  local full
  full="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}' | tr -d '\r')"
  VERSION_NAME="${full%%+*}"
  BUILD_NUMBER="${full##*+}"
  [ "$BUILD_NUMBER" = "$full" ] && BUILD_NUMBER=1
  return 0
}

run_web() {
  check_env "$1"
  [ "$1" = "prod" ] && bold "Running PROD: this uses the live data."
  flutter run -d chrome $(define_args "$1")
}

build_web() {
  check_env "$1"
  [ "$1" = "prod" ] && confirm_prod "web build"
  bold "Building $1 web portal ..."
  flutter build web --release $(define_args "$1")
  local out="$DIST/web-$1"
  rm -rf "$out"
  mkdir -p "$DIST"
  cp -R build/web "$out"
  green "Done: $out"
  bold "Upload the contents of that folder to your $1 hosting."
}

build_apk() {
  check_env "$1"
  app_version
  [ "$1" = "prod" ] && confirm_prod "Android admin APK"
  bold "Building $1 Android admin APK v$VERSION_NAME (build $BUILD_NUMBER) ..."
  flutter build apk --release --flavor "$1" $(define_args "$1")
  mkdir -p "$DIST"
  local out="$DIST/zonix-admin-$1-v$VERSION_NAME-build$BUILD_NUMBER.apk"
  cp "build/app/outputs/flutter-apk/app-$1-release.apk" "$out"
  green "Done: $out"
  if [ "$1" != "prod" ]; then
    bold "Only give this $1 APK to your own team. Never publish it."
  fi
}

show_status() {
  app_version
  bold "Branch:   $(git branch --show-current)"
  bold "Version:  $VERSION_NAME (build $BUILD_NUMBER)"
  echo
  echo "Firebase: dev=zonix-pos-dev  qa=zonix-pos-qa  prod=zonix-93c4a"
  echo
  for f in .env .env.dev .env.qa; do
    if [ -f "$f" ]; then green "  found    $f"; else red "  MISSING  $f"; fi
  done
}

command="${1:-help}"
target="${2:-}"

case "$command" in
  web) [ -n "$target" ] || fail "Use: web dev | web qa | web prod"; run_web "$target" ;;
  build) [ -n "$target" ] || fail "Use: build dev | build qa | build prod"; build_web "$target" ;;
  apk) [ -n "$target" ] || fail "Use: apk dev | apk qa | apk prod"; build_apk "$target" ;;
  status) show_status ;;
  help | -h | --help) usage ;;
  *) red "Unknown command: $command"; echo; usage; exit 1 ;;
esac
