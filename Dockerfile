# syntax=docker/dockerfile:1
# Stufe 1 übersetzt, testet und packt; Stufe 2 ist der schlanke Container.
ARG DEBIAN=trixie-20261218-slim

FROM hexpm/elixir:1.20.5-erlang-28.5.0.11-debian-${DEBIAN} AS bau
RUN apt-get update -y && apt-get install -y --no-install-recommends build-essential git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
RUN mix deps.get --check-locked
COPY config config
RUN MIX_ENV=test mix deps.compile && MIX_ENV=prod mix deps.compile

COPY BILDNACHWEIS.md ./
COPY priv priv
COPY lib lib
COPY module module
COPY test test
# Schlägt ein Test fehl, entsteht kein Image
RUN MIX_ENV=test mix test --warnings-as-errors
RUN MIX_ENV=prod mix release

FROM debian:${DEBIAN}
RUN apt-get update -y && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 ca-certificates \
    && rm -rf /var/lib/apt/lists/*
ENV LANG=C.UTF-8 RELEASE_DISTRIBUTION=none RELEASE_TMP=/tmp HOME=/tmp DATEN=/data PORT=8090
ARG VERSION=lokal
ENV VERSION=${VERSION}
COPY --from=bau /app/_build/prod/rel/family_hub /app
RUN mkdir /data && chown 1000:1000 /data
VOLUME /data
EXPOSE 8090
USER 1000:1000
HEALTHCHECK --start-period=30s CMD bash -c "</dev/tcp/127.0.0.1/${PORT}"
LABEL org.opencontainers.image.title="FamilyHub" \
      org.opencontainers.image.source="https://github.com/digitaldex/FamilyHub" \
      org.opencontainers.image.licenses="AGPL-3.0-only"
CMD ["/app/bin/family_hub", "start"]
