#!/bin/sh
# See install/sets.json for harness roles and skill discovery roots.
set -eu
# Links are written through the path the installer was invoked through, not the physical
# directory, so ~/.agents/rstack may be a symlink that is switched between versions (hk 7811).
# The installer refuses a root that does not name this script's own checkout.
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
root=${PANEWIRE_ARTIFACT_DIR:-$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -L)}
RSTACK_ROOT=$root exec python3 "$here/scripts/install-skills.py" "$@"
