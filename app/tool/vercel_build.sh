#!/usr/bin/env bash
# Builds the customer web app (the same Flutter app, for laptops and phone browsers) on Vercel.
# Vercel project: Root Directory = app. Environment variables (Vercel › Settings › Environment Variables):
#   SUPABASE_URL       the API address, the same as in the phone app's env.json
#   SUPABASE_ANON_KEY  the public anon key, the same as in the phone app's env.json
#   SENTRY_DSN         optional
# The admin panel's names (NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY) are accepted too.
set -euo pipefail

FLUTTER_VERSION="3.50.3"   # keep in step with .github/workflows/android-release.yml
SDK="${FLUTTER_HOME:-$HOME/.flutter-sdk}"

URL="${SUPABASE_URL:-${NEXT_PUBLIC_SUPABASE_URL:-}}"
KEY="${SUPABASE_ANON_KEY:-${NEXT_PUBLIC_SUPABASE_ANON_KEY:-}}"
if [ -z "$URL" ] || [ -z "$KEY" ]; then
  echo "Missing SUPABASE_URL / SUPABASE_ANON_KEY: add them in Vercel › Settings › Environment Variables, then redeploy." >&2
  exit 1
fi

# Flutter needs unzip to unpack its Dart SDK
if ! command -v unzip >/dev/null; then
  (dnf install -y -q unzip || yum install -y -q unzip || apt-get install -y -qq unzip) >/dev/null 2>&1 || true
fi

if [ ! -x "$SDK/bin/flutter" ]; then
  echo "Getting Flutter $FLUTTER_VERSION"
  rm -rf "$SDK"
  git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$SDK"
fi
export PATH="$SDK/bin:$PATH"
export FLUTTER_SUPPRESS_ANALYTICS=true CI=true
git config --global --add safe.directory "$SDK" || true
flutter config --no-analytics --enable-web >/dev/null
flutter --version

flutter pub get
flutter build web --release --no-wasm-dry-run \
  --dart-define=SUPABASE_URL="$URL" \
  --dart-define=SUPABASE_ANON_KEY="$KEY" \
  --dart-define=SENTRY_DSN="${SENTRY_DSN:-}"
echo "Built build/web"
