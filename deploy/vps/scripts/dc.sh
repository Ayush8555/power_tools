#!/usr/bin/env bash
# docker compose with the right settings, for looking around:
#   sudo bash deploy/vps/scripts/dc.sh ps
#   sudo bash deploy/vps/scripts/dc.sh logs -f --tail 100 functions
#   sudo bash deploy/vps/scripts/dc.sh restart functions
source "$(dirname "$0")/common.sh"
need_root
dc "$@"
