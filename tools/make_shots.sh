#!/usr/bin/env bash
# Renders the real build to assets/screenshots/*.png (960 by 600) with headless Chrome and tools/shot.html,
# then draws assets/cover.png (tools/make_cover.py). Needs google-chrome and python3 with PIL.
set -euo pipefail
cd "$(dirname "$0")/.."
tools/build.sh >/dev/null
tmp="$(mktemp -d)"
mkdir "$tmp/web"
trap 'kill $srv 2>/dev/null || true; rm -rf "$tmp"' EXIT
cp -r build/web/. "$tmp/web/"
cp tools/shot.html "$tmp/web/shot.html"
port=8797
python3 -m http.server -d "$tmp/web" $port >/dev/null 2>&1 &
srv=$!
sleep 1
mkdir -p assets/screenshots
shot() { # scene, output file
	timeout 30 google-chrome --headless=new --disable-gpu --hide-scrollbars --window-size=960,600 --user-data-dir="$tmp/profile-$1" \
		--virtual-time-budget=5000 --screenshot="$2" "http://localhost:$port/shot.html?scene=$1" >/dev/null 2>&1
}
n=1
jobs=()
for scene in title pile pick truck carry full loaded; do
	shot $scene "$PWD/assets/screenshots/0$n-$scene.png" &
	jobs+=($!)
	n=$((n + 1))
	if [ ${#jobs[@]} -eq 3 ]; then wait "${jobs[@]}"; jobs=(); fi # three at a time
done
shot cover "$tmp/cover.png" &
jobs+=($!)
wait "${jobs[@]}"
python3 tools/make_cover.py "$tmp/cover.png"
ls assets/screenshots
