#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
VERSION=${1:?укажите версию: bash deploy.sh 5.0}
PREFIX=motorkin-10
PORT=8030
REGISTRY=localhost:6010
IMAGE=$REGISTRY/$PREFIX/probe:$VERSION

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" != active ]; then
  docker swarm init --advertise-addr eth0 >/dev/null
  echo "Swarm: $(docker info --format '{{.Swarm.LocalNodeState}}')"
fi
if ! docker ps -a --format '{{.Names}}' | grep -qx "$PREFIX-registry"; then
  docker run -d --restart unless-stopped --name "$PREFIX-registry" \
    -p 6010:5000 -v "$PREFIX-registry:/var/lib/registry" registry:2
elif [ "$(docker inspect -f '{{.State.Running}}' "$PREFIX-registry")" != true ]; then
  docker start "$PREFIX-registry"
fi
SECONDS=0
until curl -sfm 2 "$REGISTRY/v2/" >/dev/null; do
  if [ "$SECONDS" -ge 60 ]; then echo "Реестр недоступен" >&2; exit 1; fi
  sleep 1
done
docker build --build-arg VERSION="$VERSION" -t "$IMAGE" .
docker push "$IMAGE"
VERSION="$VERSION" docker stack deploy --detach=false -c stack.yaml "$PREFIX"
SECONDS=0
until curl -sfm 2 "127.0.0.1:$PORT/notes" >/dev/null; do
  if [ "$SECONDS" -ge 90 ]; then echo "Приложение недоступно" >&2; exit 1; fi
  sleep 2
done
curl -fsS "127.0.0.1:$PORT/notes"
echo
