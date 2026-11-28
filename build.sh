#!/usr/bin/env bash
set -e

MODE="${1:-all}"

install_deps() {
  local BUNDLER_VERSION
  BUNDLER_VERSION=$(grep -A 1 "BUNDLED WITH" Gemfile.lock | tail -n 1 | xargs)

  gem install bundler -v "${BUNDLER_VERSION}" --no-document

  bundle config set without "development test"
  bundle config set frozen "true"

  YARN_ENABLE_SCRIPTS=false yarn install --immutable
  bundle install -j4
}

compile_assets() {
  export TZ=$(cat /run/secrets/TZ)
  export RAILS_ENV=$(cat /run/secrets/RAILS_ENV)
  export NODE_ENV=$(cat /run/secrets/NODE_ENV)
  export RAILS_MASTER_KEY=$(cat /run/secrets/RAILS_MASTER_KEY)
  export RAILS_ASSET_HOST=$(cat /run/secrets/RAILS_ASSET_HOST)
  export DATABASE_URL="dummy://dummy"

  echo "Precompiling Assets..."
  bin/rails assets:precompile

  echo "Cleaning Assets..."
  bin/rails assets:clean

  echo "Precompiling Bootsnap..."
  bundle exec bootsnap precompile --gemfile app/ lib/

  rm -rf .yarn/cache tmp/pids/server.pid
}

case "$MODE" in
  --deps)
    install_deps
    ;;
  --assets)
    compile_assets
    ;;
  all)
    install_deps
    compile_assets
    ;;
  *)
    echo "Usage: $0 [--deps|--assets|all]"
    exit 1
    ;;
esac
