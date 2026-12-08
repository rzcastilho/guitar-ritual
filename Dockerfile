# Production image (research R-14). Versions come from mise.toml through
# scripts/release/build_image.sh; the defaults below are only a fallback.
ARG ELIXIR_VERSION=1.20.5
ARG OTP_VERSION=28.5.0.9
ARG DEBIAN_CODENAME=bookworm
ARG ELIXIR_IMAGE=hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_CODENAME}-20261123-slim
ARG RUNTIME_IMAGE=debian:${DEBIAN_CODENAME}-slim

FROM ${ELIXIR_IMAGE} AS build

RUN apt-get update -y \
    && apt-get install -y --no-install-recommends build-essential git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod
RUN mkdir config
COPY config/config.exs config/prod.exs config/
RUN mix deps.compile

COPY priv priv
COPY lib lib
COPY assets assets

# Standalone esbuild/tailwind binaries bundle the assets; Node is not needed.
RUN mix compile
RUN mix assets.setup
RUN mix assets.deploy

COPY config/runtime.exs config/
COPY rel rel
RUN mix release

FROM ${RUNTIME_IMAGE} AS runtime

RUN apt-get update -y \
    && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen

ENV LANG=en_US.UTF-8 LANGUAGE=en_US:en LC_ALL=en_US.UTF-8
ENV MIX_ENV=prod

WORKDIR /app
RUN useradd --system --create-home --uid 10001 app && chown app /app
COPY --from=build --chown=app:root /app/_build/prod/rel/guitar_ritual ./
USER app

EXPOSE 4000
ENTRYPOINT ["/app/bin/server"]
