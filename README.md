# Load the Truck

A warehouse, a pile of boxes, an empty truck. Walk the aisles in wireframe 3D, carry every box into the
truck until it is full, then close the doors.

A SPLORR!! game by TheGrumpyGameDev, made in Odin (`js_wasm32`, 2D canvas) by an AI agent (Claude Code) at
the author's direction. Font m5x7 by Daniel Linssen (CC0).

```bash
tools/test.sh
tools/build.sh
python3 -m http.server -d build/web 8063
tools/make_shots.sh    # screenshots and cover from the real build
```

On Amazon Fire TV it runs in the WebView wrapper in `../firetv-of-splorr` (`apps/load-the-truck`), which
loads `docs/index.html?remote`: the hints then name the remote's buttons, and the wasm export `back()` takes
the remote's Back key (to the title, or false on the title so the app exits).
