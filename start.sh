#!/usr/bin/env bash
# Check/build the images used by the lab, then deploy it with containerlab.
#
# Usage: ./start.sh [--rebuild] [--reconfigure]
#   --rebuild      force the rebuild of every local image (images/<name>/)
#   --reconfigure  redeploy the lab even if it is already running
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

TOPO=lab.clab.yml
IMAGES_DIR=images
LOCAL_REPO=secres          # images named secres/<name> are built from images/<name>/
READY_TIMEOUT=60

REBUILD=0
RECONFIGURE=0
for arg in "$@"; do
    case "$arg" in
        --rebuild)     REBUILD=1 ;;
        --reconfigure) RECONFIGURE=1 ;;
        -h|--help)     sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $arg" >&2; exit 1 ;;
    esac
done

info() { printf '\033[1;34m[start]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[start]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[start]\033[0m %s\n' "$*" >&2; exit 1; }

# --- prerequisites ------------------------------------------------------------
command -v docker      >/dev/null || die "docker is not installed"
command -v containerlab >/dev/null || die "containerlab is not installed"
docker info >/dev/null 2>&1        || die "cannot reach the docker daemon (is it running? are you in the docker group?)"
[ -f "$TOPO" ]                     || die "topology file $TOPO not found"

LAB_NAME=$(awk '/^name:/ {print $2; exit}' "$TOPO")
[ -n "$LAB_NAME" ] || die "cannot read the lab name from $TOPO"

# --- images -------------------------------------------------------------------
# Every non-commented `image:` line of the topology.
mapfile -t IMAGES < <(grep -E '^[[:space:]]*image:' "$TOPO" | awk '{print $2}' | tr -d '"'"'" | sort -u)
[ "${#IMAGES[@]}" -gt 0 ] || die "no image found in $TOPO"

# Newest modification time (epoch) of the files in a build context.
context_mtime() { find "$1" -type f -printf '%T@\n' | sort -n | tail -1 | cut -d. -f1; }
image_ctime()   { date -d "$(docker image inspect -f '{{.Created}}' "$1")" +%s; }

for image in "${IMAGES[@]}"; do
    repo=${image%%:*}
    name=${repo#"$LOCAL_REPO"/}
    context="$IMAGES_DIR/$name"

    if [ "$repo" != "$name" ] && [ -f "$context/Dockerfile" ]; then
        # Locally built image.
        reason=""
        if [ "$REBUILD" -eq 1 ]; then
            reason="rebuild requested"
        elif ! docker image inspect "$image" >/dev/null 2>&1; then
            reason="image missing"
        elif [ "$(context_mtime "$context")" -gt "$(image_ctime "$image")" ]; then
            reason="sources in $context changed"
        fi
        if [ -n "$reason" ]; then
            info "building $image ($reason)"
            docker build -t "$image" "$context"
        else
            ok "$image is up to date"
        fi
    else
        # Upstream image.
        if docker image inspect "$image" >/dev/null 2>&1; then
            ok "$image is present"
        else
            info "pulling $image"
            docker pull "$image"
        fi
    fi
done

# --- deploy -------------------------------------------------------------------
running=$(docker ps -q --filter "label=containerlab=$LAB_NAME")
if [ -n "$running" ] && [ "$RECONFIGURE" -eq 0 ]; then
    die "lab '$LAB_NAME' is already running (use --reconfigure to redeploy, or ./cleanup.sh)"
fi

info "deploying lab '$LAB_NAME'"
deploy_args=(-t "$TOPO")
[ "$RECONFIGURE" -eq 1 ] && deploy_args+=(--reconfigure)
containerlab deploy "${deploy_args[@]}"

# --- wait for the switches to be configured -----------------------------------
mapfile -t SWITCHES < <(docker ps --filter "label=containerlab=$LAB_NAME" \
                                  --filter "ancestor=$LOCAL_REPO/ovs-switch:latest" \
                                  --format '{{.Names}}')
for sw in "${SWITCHES[@]}"; do
    info "waiting for $sw to be ready"
    for ((i = 0; i < READY_TIMEOUT; i++)); do
        docker logs "$sw" 2>&1 | grep -q '\[ovs-entrypoint\] ready' && break
        [ "$(docker inspect -f '{{.State.Running}}' "$sw")" = true ] \
            || die "$sw stopped, see: docker logs $sw"
        sleep 1
    done
    [ "$i" -lt "$READY_TIMEOUT" ] || die "$sw not ready after ${READY_TIMEOUT}s, see: docker logs $sw"
    ok "$sw ready ($(docker exec "$sw" sh -c 'ovs-ofctl dump-flows $OVS_BRIDGE --no-stats | wc -l') flow(s) installed)"
done

ok "lab '$LAB_NAME' deployed"
