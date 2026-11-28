FROM ruby:4.0.10-slim-trixie AS build-env
ADD --checksum=sha256:4b735bb6ffba89e2965fa4219ec24c598b19d7ca63796ff6afaa324583333384 \
  https://deb.nodesource.com/setup_lts.x /tmp/setup_lts.x

ENV BUNDLE_PATH=/gems
ENV NODE_VERSION=26.13.1
ENV BUNDLE_BIN="${BUNDLE_PATH}/bin"
ENV PATH="${BUNDLE_BIN}:${PATH}"

RUN apt-get update && apt-get install -yq --no-install-recommends \
  build-essential \
  curl \
  git \
  libffi-dev \
  libyaml-dev \
  ruby-dev \
  tar \
  wget \
  && bash /tmp/setup_lts.x "${NODE_VERSION}" \
  && apt-get install -yq --no-install-recommends nodejs="${NODE_VERSION}-1nodesource1" \
  && npm install -g --ignore-scripts corepack@0.36.0  \
  && corepack enable \
  && corepack prepare yarn@stable --activate \
  && apt-get clean \
  && apt-get autoremove

WORKDIR /usr/src/app

# 1. Copy lockfiles + build.sh and install dependencies (cached layer!)
COPY Gemfile Gemfile.lock package.json yarn.lock .yarnrc.yml* build.sh ./
RUN chmod +x ./build.sh && bash ./build.sh --deps

# 2. Copy the rest of the app and compile assets
COPY . .
RUN --mount=type=secret,id=TZ \
  --mount=type=secret,id=RAILS_ENV \
  --mount=type=secret,id=NODE_ENV \
  --mount=type=secret,id=RAILS_MASTER_KEY \
  --mount=type=secret,id=RAILS_ASSET_HOST \
  chmod -R 755 ./bin/* ./entrypoint.sh ./entrypoint-sidekiq.sh \
  && bash ./build.sh --assets

#==============================================
FROM ruby:4.0.10-slim-trixie

ENV BUNDLE_PATH=/gems
ENV BUNDLE_BIN="${BUNDLE_PATH}/bin"
ENV PATH="${BUNDLE_BIN}:${PATH}"

# Install MS Edge for Ferrum
# && wget --quiet --output-document=- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > /etc/apt/trusted.gpg.d/microsoft-edge-beta.gpg \
# && bash -c 'echo "deb [arch=amd64] https://packages.microsoft.com/repos/edge stable main" >> /etc/apt/sources.list.d/microsoft-edge-beta.list' \
# && apt get install microsoft-edge-beta

RUN apt-get update -yq \
  && apt-get install -yq --no-install-recommends \
  gnupg \
  libjemalloc2 \
  patchelf \
  tzdata \
  wget \
  && patchelf --add-needed libjemalloc.so.2 /usr/local/bin/ruby \
  && rm -rf /var/lib/apt/lists/* /usr/share/doc /usr/share/man \
  && apt-get purge patchelf -y \
  && apt-get clean \
  && apt-get autoremove

WORKDIR /usr/src/app

RUN groupadd -r docker \
  && useradd -m -r -g docker docker

COPY --from=build-env /usr/src/app .
COPY --from=build-env /usr/local/bundle /usr/local/bundle
COPY --from=build-env /gems /gems

# Configure jemalloc
ENV MALLOC_CONF='narenas:2,background_thread:true,thp:never,dirty_decay_ms:1000,muzzy_decay_ms:0'

# Add a script to be executed every time the container starts.
RUN chmod 755 ./entrypoint.sh ./entrypoint-sidekiq.sh \
  && mkdir -p tmp log storage \
  && chown -R docker:docker tmp log storage

USER docker
ENTRYPOINT ["/usr/src/app/entrypoint.sh"]
EXPOSE 3000

HEALTHCHECK --interval=5m --timeout=10s --retries=5 --start-period=10s  \
  CMD ["wget", "--no-verbose", "--tries=1", "--spider", "http://web:3000/ping"]

# Configure the main process to run when running the image
CMD ["bin/rails", "s", "-b", "0.0.0.0"]
