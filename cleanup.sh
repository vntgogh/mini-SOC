#!/usr/bin/env bash
# Destroy the lab and remove everything it leaves behind: containers, the lab
# directory (clab-<name>/), and the management network.
#
# Usage: ./cleanup.sh [--images]
#   --images   also remove the locally built images (secres/*)
set -uo pipefail

cd "$(dirname "$(readlink -f "$0")")"

TOPO=lab.clab.yml
LOCAL_REPO=secres

RM_IMAGES=0
for arg in "$@"; do
    case "$arg" in
        --images) RM_IMAGES=1 ;;
        -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $arg" >&2; exit 1 ;;
    esac
done

info() { printf '\033[1;34m[cleanup]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[cleanup]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[cleanup]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[cleanup]\033[0m %s\n' "$*" >&2; exit 1; }

command -v docker >/dev/null || die "docker is not installed"
docker info >/dev/null 2>&1  || die "cannot reach the docker daemon"
[ -f "$TOPO" ]               || die "topology file $TOPO not found"

LAB_NAME=$(awk '/^name:/ {print $2; exit}' "$TOPO")
MGMT_NET=$(awk '/^mgmt:/ {m=1; next} m && /^[^[:space:]]/ {m=0} m && /network:/ {print $2; exit}' "$TOPO")
MGMT_NET=${MGMT_NET:-clab}
LAB_DIR="clab-$LAB_NAME"
[ -n "$LAB_NAME" ] || die "cannot read the lab name from $TOPO"

# --- 1. containerlab destroy --------------------------------------------------
if command -v containerlab >/dev/null; then
    info "destroying lab '$LAB_NAME'"
    containerlab destroy -t "$TOPO" --cleanup || warn "containerlab destroy failed, cleaning up manually"
else
    warn "containerlab not installed, cleaning up manually"
fi

# --- 2. leftover containers ---------------------------------------------------
leftovers=$(docker ps -aq --filter "label=containerlab=$LAB_NAME")
if [ -n "$leftovers" ]; then
    info "removing leftover containers"
    docker rm -f $leftovers >/dev/null || warn "could not remove some containers"
fi

# --- 3. lab directory ---------------------------------------------------------
if [ -e "$LAB_DIR" ]; then
    info "removing $LAB_DIR/"
    # The directory is created by containerlab (owned by root): if a plain rm
    # fails, remove it from a throw-away container instead of requiring sudo.
    rm -rf "$LAB_DIR" 2>/dev/null \
        || docker run --rm -v "$PWD:/work" alpine:latest rm -rf "/work/$LAB_DIR" \
        || warn "could not remove $LAB_DIR/ (try: sudo rm -rf $LAB_DIR)"
fi
rm -f ".$TOPO.bak" "$TOPO.bak"

# --- 4. management network ----------------------------------------------------
if docker network inspect "$MGMT_NET" >/dev/null 2>&1; then
    attached=$(docker network inspect -f '{{len .Containers}}' "$MGMT_NET")
    if [ "$attached" -eq 0 ]; then
        info "removing docker network $MGMT_NET"
        docker network rm "$MGMT_NET" >/dev/null || warn "could not remove network $MGMT_NET"
    else
        warn "network $MGMT_NET still has $attached container(s) attached, keeping it"
    fi
fi

# --- 5. images (optional) -----------------------------------------------------
if [ "$RM_IMAGES" -eq 1 ]; then
    images=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep "^$LOCAL_REPO/" || true)
    if [ -n "$images" ]; then
        info "removing images: $(echo $images)"
        docker rmi $images >/dev/null || warn "could not remove some images"
    fi
fi

ok "lab '$LAB_NAME' cleaned up"
