# This file is based on these images:
#
#   - https://hub.docker.com/r/hexpm/elixir/tags - for the builder image
#     E.g.: docker.io/hexpm/elixir:1.20.4-erlang-28.5.0.7-debian-trixie-20261005-slim
#   - https://hub.docker.com/_/debian/tags?name=trixie-20261005-slim - for the runner image
#     E.g.: docker.io/debian:trixie-20261005-slim
#
# Find builder and runner images on Docker Hub or on Hex's Build Server (Bob).
# We recommend using Bob's Web UI to find recent tags:
#
#   - https://bob.hex.pm/docker?repo=hexpm/elixir&os=debian&sort=elixir_version,erlang_version,os_version
#
# We suggest using the same Debian version for both the builder and runner images.
#
# We suggest Debian/Ubuntu instead of Alpine to avoid production compatibility issues
# (such as DNS resolution failures, and dynamically linked NIFs/precompiled binaries).
#
# For finding packages in Debian, search on https://packages.debian.org/.

ARG ELIXIR_VERSION=1.20.4
ARG OTP_VERSION=28.5.0.7
ARG DEBIAN_VERSION=trixie-20261005-slim

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

# install build dependencies
RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git curl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# prepare build dir
WORKDIR /app

# install hex + rebar
RUN mix local.hex --force \
  && mix local.rebar --force

# set build ENV
ENV MIX_ENV="prod"

# install mix dependencies
COPY mix.exs mix.lock ./
# eh_os_contract and ehos_design are read from private repositories, with a GitHub token
# passed as the build secret `github_token`. It reaches this step alone and no layer of
# the image:
#
#     docker build --secret id=github_token,env=GITHUB_TOKEN .
RUN --mount=type=secret,id=github_token,required=true \
  GIT_CONFIG_COUNT=2 \
  GIT_CONFIG_KEY_0="url.https://x-access-token:$(cat /run/secrets/github_token)@github.com/EmpoweredHouse/eh-os-contract.insteadOf" \
  GIT_CONFIG_VALUE_0="https://github.com/EmpoweredHouse/eh-os-contract" \
  GIT_CONFIG_KEY_1="url.https://x-access-token:$(cat /run/secrets/github_token)@github.com/EmpoweredHouse/ehos-tools.insteadOf" \
  GIT_CONFIG_VALUE_1="https://github.com/EmpoweredHouse/ehos-tools" \
  mix deps.get --only $MIX_ENV
RUN mkdir config

# copy compile-time config files before we compile dependencies
# to ensure any relevant config change will trigger the dependencies
# to be re-compiled.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

# The tailwind package downloads its executable with Erlang's :httpc, whose 10 KiB limit on
# a response's headers GitHub's release redirect passes since 23 October 2026, so a build
# without this layer cached fails (EmpoweredHouse/eh-os#973). curl fetches it instead, for
# the architecture being built, checked against the release's own sha256sums.txt, into the
# path the package looks in; `mix assets.setup` then finds it and downloads nothing.
RUN version="$(mix run --no-start --no-compile -e 'IO.write(Tailwind.configured_version())')" \
  && target="$(mix run --no-start --no-compile -e 'IO.write(Tailwind.configured_target())')" \
  && bin="$(mix run --no-start --no-compile -e 'IO.write(Tailwind.bin_path())')" \
  && base="https://github.com/tailwindlabs/tailwindcss/releases/download/v${version}" \
  && mkdir -p "$(dirname "$bin")" \
  && curl -fsSL --retry 3 --retry-all-errors -o "$bin" "$base/tailwindcss-$target" \
  && curl -fsSL --retry 3 --retry-all-errors -o /tmp/tailwind.sums "$base/sha256sums.txt" \
  && sed -n "s# ./tailwindcss-$target\$# $bin#p" /tmp/tailwind.sums > /tmp/tailwind.check \
  && sha256sum -c /tmp/tailwind.check \
  && rm /tmp/tailwind.sums /tmp/tailwind.check \
  && chmod +x "$bin"

RUN mix assets.setup

COPY priv priv

COPY lib lib

# Compile the release
RUN mix compile

COPY assets assets

# compile assets
RUN mix assets.deploy

# Changes to config/runtime.exs don't require recompiling the code
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

# start a new build stage so that the final image will only contain
# the compiled release and other runtime necessities
FROM ${RUNNER_IMAGE} AS final

RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# Set the locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
  && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR "/app"
RUN chown nobody /app

# set runner ENV
ENV MIX_ENV="prod"

# Only copy the final release from the build stage
COPY --from=builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/kestrow_field_service ./

USER nobody

# If using an environment that doesn't automatically reap zombie processes, it is
# advised to add an init process such as tini via `apt-get install`
# above and adding an entrypoint. See https://github.com/krallin/tini for details
# ENTRYPOINT ["/tini", "--"]

CMD ["/app/bin/server"]
