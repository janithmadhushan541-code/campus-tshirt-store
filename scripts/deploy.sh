#!/usr/bin/env bash
# Deploys one published version on the Azure VM and rolls back if it is unhealthy.
#
# Usage: deploy.sh VERSION      e.g. deploy.sh 31 uses tags client-31 and server-31
#
# If docker-compose.prod.yml.new exists it is deployed too, and a rollback also
# restores the previous Compose file.
#
# Tags must be unique per build: rolling back needs the previous tag to still
# point at the previous image. Database migrations are NOT undone by a rollback,
# so each migration must also work with the previous version of the server.
set -euo pipefail

APP_DIR="${APP_DIR:-$HOME/campus-store}"
HEALTH_ATTEMPTS="${HEALTH_ATTEMPTS:-20}"
HEALTH_DELAY="${HEALTH_DELAY:-3}"

VERSION="${1:-}"
if [[ ! "$VERSION" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$ ]]; then
  echo "Usage: $0 VERSION (letters, digits, '.', '_' and '-')" >&2
  exit 2
fi

cd "$APP_DIR"

exec 9>.deploy.lock
flock -n 9 || { echo "Another deployment is already running." >&2; exit 3; }

COMPOSE_FILE_NAME=docker-compose.prod.yml
compose() { docker compose -f "$COMPOSE_FILE_NAME" "$@"; }

restore_compose_file() { cp "$COMPOSE_FILE_NAME.previous" "$COMPOSE_FILE_NAME"; }

read_tag() { sed -n "s/^$1=//p" .env | tail -n 1; }

set_tags() {
  sed -i -e "s/^CLIENT_TAG=.*/CLIENT_TAG=$1/" -e "s/^SERVER_TAG=.*/SERVER_TAG=$2/" .env
}

# Checks the page, and the API through Nginx including a database read.
healthy() {
  local i
  for ((i = 1; i <= HEALTH_ATTEMPTS; i++)); do
    if curl -fsS --max-time 5 -o /dev/null http://localhost/ 2>/dev/null &&
      curl -fsS --max-time 5 -o /dev/null http://localhost/api/products 2>/dev/null; then
      return 0
    fi
    sleep "$HEALTH_DELAY"
  done
  return 1
}

NEW_CLIENT="client-$VERSION"
NEW_SERVER="server-$VERSION"
OLD_CLIENT="$(read_tag CLIENT_TAG)"
OLD_SERVER="$(read_tag SERVER_TAG)"
if [[ -z "$OLD_CLIENT" || -z "$OLD_SERVER" ]]; then
  echo "CLIENT_TAG and SERVER_TAG must be set in $APP_DIR/.env" >&2
  exit 2
fi

echo "Current: $OLD_CLIENT / $OLD_SERVER"
echo "New:     $NEW_CLIENT / $NEW_SERVER"

cp "$COMPOSE_FILE_NAME" "$COMPOSE_FILE_NAME.previous"
if [[ -f "$COMPOSE_FILE_NAME.new" ]]; then
  mv "$COMPOSE_FILE_NAME.new" "$COMPOSE_FILE_NAME"
fi

# Pull before restarting anything, so a missing image leaves the site as it is.
# Shell variables take precedence over the values in .env.
if ! CLIENT_TAG="$NEW_CLIENT" SERVER_TAG="$NEW_SERVER" compose pull --quiet client server; then
  restore_compose_file
  echo "Pull failed. The running version was not changed." >&2
  exit 1
fi

set_tags "$NEW_CLIENT" "$NEW_SERVER"
if compose up -d && healthy; then
  echo "Deployment successful: $VERSION"
  exit 0
fi

echo "Deployment of $VERSION failed. Recent logs:" >&2
compose logs --tail 40 migrate server client >&2 || true

echo "Rolling back to $OLD_CLIENT / $OLD_SERVER" >&2
restore_compose_file
set_tags "$OLD_CLIENT" "$OLD_SERVER"
if compose up -d && healthy; then
  echo "Rollback successful. The previous version is running." >&2
else
  echo "ROLLBACK FAILED. Manual action is needed on the VM." >&2
fi
exit 1
