#!/usr/bin/env bash
# Start a production-mode release for the Playwright suite (contracts/operations-cli.md).
# HTTPS on 4443 with a self-signed certificate, redirecting HTTP on 4080,
# database fretmonk_e2e in the compose `db` service. Runs in the foreground
# (Playwright's webServer owns the process); ready when /health returns `up`.
set -euo pipefail

cd "$(dirname "$0")/../.."

export MIX_ENV=e2e
runner=()
if command -v mise >/dev/null 2>&1; then
  runner=(mise exec --)
fi

docker compose up -d --wait db

db="${E2E_DB:-fretmonk_e2e}"
if ! docker compose exec -T db psql -U postgres -d postgres -tAc \
  "SELECT 1 FROM pg_database WHERE datname = '$db'" | grep -q 1; then
  docker compose exec -T db psql -U postgres -d postgres -c "CREATE DATABASE $db" >/dev/null
fi

cert_dir="$PWD/tmp/e2e-cert"
mkdir -p "$cert_dir"
if [ ! -f "$cert_dir/cert.pem" ] || [ ! -f "$cert_dir/key.pem" ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 30 \
    -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" \
    -keyout "$cert_dir/key.pem" -out "$cert_dir/cert.pem" >/dev/null 2>&1
fi

# Build secret only for this throwaway local release.
export SECRET_KEY_BASE="${SECRET_KEY_BASE:-$(openssl rand -base64 64 | tr -d '\n')}"
export DATABASE_URL="ecto://postgres:postgres@localhost:5432/$db"
export DATABASE_SSL=false
export PHX_HOST=localhost
export PORT="${E2E_HTTP_PORT:-4080}"
export HTTPS_PORT="${E2E_HTTPS_PORT:-4443}"
# E2E_NODE lets a second checkout run its release beside one that holds the default node name.
if [ -n "${E2E_NODE:-}" ]; then export RELEASE_NODE="$E2E_NODE"; fi
export TLS_CERT_PATH="$cert_dir/cert.pem"
export TLS_KEY_PATH="$cert_dir/key.pem"
export PHX_SERVER=true
# Lets a spec give each test its own client address (spec 059 limit cases).
export CLIENT_IP_HEADER=x-e2e-client-ip

"${runner[@]}" mix deps.get --only prod >&2
"${runner[@]}" mix compile >&2
"${runner[@]}" mix assets.setup >&2
"${runner[@]}" mix assets.deploy >&2
"${runner[@]}" mix release --overwrite >&2

release=_build/e2e/rel/fretmonk/bin
"$release/fretmonk" eval Fretmonk.Release.migrate >&2

exec "$release/fretmonk" start
