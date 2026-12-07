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

echo "IMAGE OK guitar-ritual:$tag"
