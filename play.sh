#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p client/.godot
echo 'res://pool.gdextension' > client/.godot/extension_list.cfg
if [ -f runtime/godot ]; then
    chmod u+x runtime/godot
    exec ./runtime/godot --path client "$@"
fi
exec godot --path client "$@"
