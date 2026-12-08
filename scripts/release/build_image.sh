#!/usr/bin/env bash
# Build the production container image (contracts/operations-cli.md, research R-14).
# Usage: scripts/release/build_image.sh [tag]
# Versions come from mise.toml. ELIXIR_IMAGE overrides the build base image
# (e.g. a debian image with mise when no hexpm tag exists for the exact OTP patch).
set -euo pipefail

cd "$(dirname "$0")/../.."

tag="${1:-$(git rev-parse --short HEAD 2>/dev/null || echo dev)}"

version_of() {
  sed -n "s/^$1[[:space:]]*=[[:space:]]*\"\(.*\)\"/\1/p" mise.toml | head -n 1
}

otp="$(version_of erlang)"
elixir="$(version_of elixir)"
elixir="${elixir%-otp-*}"

if [ -z "$otp" ] || [ -z "$elixir" ]; then
  echo "could not read erlang/elixir versions from mise.toml" >&2
  exit 1
fi

args=(--build-arg "ELIXIR_VERSION=$elixir" --build-arg "OTP_VERSION=$otp")
if [ -n "${ELIXIR_IMAGE:-}" ]; then
  args+=(--build-arg "ELIXIR_IMAGE=$ELIXIR_IMAGE")
fi
if [ -n "${DEBIAN_CODENAME:-}" ]; then
  args+=(--build-arg "DEBIAN_CODENAME=$DEBIAN_CODENAME")
fi

docker build "${args[@]}" -t "guitar-ritual:$tag" .

# FR-019: the simulated Google screen must not exist in the production image.
name="guitar-ritual-sim-check-$$"
port="${SIM_CHECK_PORT:-4099}"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$name" -p "127.0.0.1:$port:4000" \
  -e DATABASE_URL=ecto://postgres:postgres@127.0.0.1/unused -e DATABASE_SSL=false \
  -e SECRET_KEY_BASE="$(head -c 64 /dev/urandom | base64 | tr -d '\n=')" \
  -e PHX_HOST=localhost -e TRUST_FORWARDED_PROTO=true \
  "guitar-ritual:$tag" >/dev/null

status=000
for _ in $(seq 1 60); do
  status="$(curl -s -o /dev/null -w '%{http_code}' -H 'X-Forwarded-Proto: https' \
    "http://127.0.0.1:$port/__simulated_google/authorize" || true)"
  [ "$status" != "000" ] && break
  sleep 1
done

if [ "$status" != "404" ]; then
  echo "simulator check failed: GET /__simulated_google/authorize returned $status, expected 404" >&2
  exit 1
fi

echo "IMAGE OK guitar-ritual:$tag"
