Worldmap Architecture & Design Decisions

Status: Work in Progress (Active Development on Mudlet feat/image-viewport)
Related Branch: NeoPinoKommt/Mudlet (feat/image-viewport)

1. Problem Statement & Motivation

The current Lua-only worldmap implementation in mudlet-batmud-ui renders the map by regenerating and assigning a background image one view at a time whenever the player moves or changes zoom levels.
This approach introduces two major bottlenecks:
• Full-Image Regeneration on Zoom/Pan: Every mouse-wheel zoom step rebuilds the entire map image from scratch in Lua using harvested BatMUD wilderness data, causing noticeable frame drops and sluggish gameplay.
• Lack of Hardware-Accelerated Viewport Controls: Mudlet's standard label background images do not natively support smooth panning, cursor-anchored zooming, or independent overlay layers.
To eliminate this lag and make the worldmap feel instantaneous, rendering and viewport manipulation are being moved into Mudlet's C++ layer using Qt6, while keeping BatMUD-specific game logic in Lua.

2. Core Architectural Decisions


A. Separation of Concerns (Generic C++ Viewport vs. BatMUD Lua Logic)

Rather than hardcoding BatMUD map rules into Mudlet, the C++ addition is designed as a general-purpose, game-agnostic TImageViewport widget:
• Mudlet C++ (feat/image-viewport): Handles Qt6 QGraphicsView / QGraphicsScene rendering, mouse-wheel zooming, drag panning, in-RAM pixel/tile painting, and scene-anchored marker overlays.
• mudlet-batmud-ui Lua: Handles BatMUD background protocol parsing (continent names such as laenor + (x, y) coordinates), tileset glyph mapping, continent switching, and JSON serialization.
• Zero Overhead When Unused: Because the widget is only instantiated when a script explicitly calls createImageViewport(), Mudlet profiles that do not use it incur zero memory or CPU cost, and no extra dependencies are introduced beyond Qt6 (already bundled with Mudlet).

B. Qt6 QGraphicsView + QGraphicsScene Rendering Pipeline

The viewport is built on Qt6's scene graph (QGraphicsView + QGraphicsScene):
• Smooth Panning & Cursor-Anchored Zooming: Uses QGraphicsView::ScrollHandDrag and QGraphicsView::AnchorUnderMouse so zooming scales directly toward the player's mouse cursor with minimal C++ boilerplate.
• Crisp Pixel Rendering: Uses nearest-neighbor scaling (Qt::FastTransformation) so zoomed-in wilderness glyphs stay sharp rather than blurry.
• Scene-Pinned Markers: Markers live as separate QGraphicsItem layers inside the same scene coordinate space as the map image. When zooming or panning, Qt automatically transforms the base map and markers together without recalculating coordinates in Lua or C++.

C. In-RAM Fog-of-War Tile Baking (PNG Format)

• Why PNG: PNG provides lossless compression (preserving exact pixel colors for terrain glyphs without JPEG artifacts), fast native QImage read/write support in Qt6, and compatibility with user-supplied map images.
• Copyright-Safe Fog-of-War Model: mudlet-batmud-ui does not distribute copyrighted game maps. Players can either supply their own continent PNGs or start with a blank black canvas in RAM where explored terrain glyphs are baked directly onto the map as they travel.
• Zero Runtime Disk I/O: The base map lives as a mutable QImage in RAM alongside a cached terrain tileset QImage. Stepping onto a new wilderness tile paints only that tile's rectangle onto the in-RAM QImage and updates the dirty region on screen—never touching the disk during normal movement.

D. RAM-First JSON Marker Storage

• Why Separate JSON Instead of PNG Metadata: Embedding markers inside PNG metadata chunks would require re-compressing and rewriting the entire image file whenever a marker is added or moved.
• Lifecycle:
	1. Startup / Continent Switch: Lua reads the active continent's marker JSON file once into a Lua table in RAM and populates the viewport markers.
	2. Active Gameplay: All marker additions, edits, and queries happen purely in RAM.
	3. Explicit Save: Both the modified map QImage (.png) and marker table (.json) are flushed to disk only when the worldmap closes, Mudlet exits (sysExitEvent), or the player explicitly runs mapsave / map save.

3. Proposed Mudlet C++ Lua API Surface

To keep the Mudlet integration clean, expressive, and reusable by any Mudlet package author, the C++ layer exposes a minimal set of functions registered via TMainConsole and TLuaInterpreter:

Function	Purpose
createImageViewport(name, x, y, width, height)
	Creates a zoomable, pannable TImageViewport widget in the main console.
setImageViewportSource(name, imagePath)
	Loads a continent PNG into RAM (or initializes a blank black canvas if none exists).
paintImageViewportTile(name, destX, destY, tilesetPath, srcX, srcY, w, h)
	Bakes a terrain glyph from a RAM-cached tileset directly onto the active map QImage without disk writes.
addImageViewportMarker(name, markerId, x, y, iconOrText)
	Places a marker item at exact map pixel coordinates (x, y) on an overlay layer above the terrain.
removeImageViewportMarker(name, markerId)
	Removes a marker item from the scene by ID.
centerImageViewport(name, x, y, [zoom])
	Centers the viewport camera on the player's current coordinates (and optional zoom level).
setImageViewportClickCallback(name, funcName)
	Registers a Lua callback receiving (markerId, mapX, mapY, button) on mouse click.
saveImageViewport(name, filePath)
	Flushes the in-RAM map QImage to disk as a PNG when explicitly requested.

3. Proposed Mudlet C++ Lua API SurfaceExport to Sheets
(Standard Mudlet window functions such as moveWindow, resizeWindow, showWindow, and hideWindow integrate via TMainConsole.)

4. Multi-Continent Flow (BatMUD Integration)

BatMUD's background data reports player location prefixed by continent name (e.g., laenor followed by coordinates):
1. When background data reports a continent change, Lua saves the current continent's in-RAM state (if dirty) and switches active context.
2. Lua calls setImageViewportSource("worldmap", "<profile>/maps/<continent>.png") and loads <continent>_markers.json into RAM.
3. Subsequent movement packets call paintImageViewportTile and centerImageViewport using that continent's coordinate grid.

5. Implementation Roadmap

• [x] Research & Prototyping: Benchmarked Lua background-image approach; evaluated Qt6 QGraphicsView vs. custom QWidget painting and verified TMainConsole widget registration in Mudlet.
• [x] Phase 1 — Mudlet C++ Widget (feat/image-viewport): Implement TImageViewport (QGraphicsView + QGraphicsScene) with mouse-wheel zoom, drag pan, and TMainConsole lifecycle management.
• [x] Phase 2 — In-RAM Painting & Markers: Add QImage tile blitting with tileset caching, saveImageViewport PNG export, marker overlay items, and click callbacks in TLuaInterpreter.
• [x] Phase 3 — mudlet-batmud-ui Integration: Replace the slow Lua map renderer with TImageViewport calls, wire up laenor and multi-continent switching, and implement RAM-cached JSON marker persistence on mapsave / exit.
• [ ] Phase 4 — Documentation & Upstream PR: Document the new ImageViewport Lua functions for the Mudlet Wiki and submit the PR upstream to Mudlet.
