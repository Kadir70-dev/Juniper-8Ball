#!/usr/bin/env bash
# Exports the Android preset as a PCK (no SDK or export templates needed), then runs the localization test
# from the pack alone to prove fonts, strings and scripts ship in the export. Does not build or sign an APK.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
engine=${GODOT_BIN:-godot}
if [[ -z ${GODOT_BIN:-} && -x runtime/godot ]]; then engine="$PWD/runtime/godot"; fi
mkdir -p "$tmp/project" "$tmp/run" "$tmp/data"
cp -R client/. "$tmp/project/"
rm -rf "$tmp/project/.godot"
sed -i 's#^exclude_filter=.*#exclude_filter=""#; s#^export_path=.*#export_path=""#' "$tmp/project/export_presets.cfg"
(cd "$tmp/project" && timeout 180 "$engine" --headless --path . --export-pack "Android debug" "$tmp/test.pck" >"$tmp/export.log" 2>&1)
size=$(stat -c %s "$tmp/test.pck")
echo "pack bytes: $size"
if (( size < 1000000 )); then echo "Pack is too small to contain the fonts" >&2; exit 1; fi
cd "$tmp/run"
XDG_DATA_HOME="$tmp/data" timeout 90 "$engine" --headless --main-pack "$tmp/test.pck" -s res://i18n_test.gd 2>&1 | tee "$tmp/log" | grep -v 'libpool\|pool.gdextension\|^$\|at: ' || true
grep -Fq 'I18N fixture failures: 0' "$tmp/log"
# The cinematic asset is raw WebP bytes so source and export use the same decode path.
cat > "$tmp/run/premium_asset_probe.gd" <<'PROBE'
extends SceneTree
func _initialize():
	var im=Image.new()
	var rc=im.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://art/club_lounge.webp.bin"))
	var ok=rc==OK and im.get_width()>1000 and im.get_height()>500
	print("Packed cinematic asset: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
PROBE
XDG_DATA_HOME="$tmp/data" timeout 90 "$engine" --headless --main-pack "$tmp/test.pck" -s "$tmp/run/premium_asset_probe.gd" > "$tmp/premium.log" 2>&1
grep -F 'Packed cinematic asset: PASS' "$tmp/premium.log"
