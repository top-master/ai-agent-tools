#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
XD_DIR=${XD_DIR:-"$HOME/projects/xd"}
BH_ROOT=$ROOT
BH_SCRIPT_NAME=build.sh
. "$XD_DIR/tools/build-handler.sh"
bh_template_app "$ROOT/bridge.pro" "$@"
