Worldmap Architecture & Design Decisions

Status: Implemented & Upstream PR Submitted (Mudlet/Mudlet#13427)
Related Branch: NeoPinoKommt/Mudlet (feat/label-canvas)

1. Problem Statement & Motivation

The original Lua-only worldmap implementation in mudlet-batmud-ui rendered the overworld map by regenerating and assigning a full background image one view at a time whenever the player moved or changed zoom levels. That approach introduced two major bottlenecks:
• Full-Image Regeneration on Zoom/Pan: Every mouse-wheel zoom step rebuilt the entire map image from scratch in Lua using harvested BatMUD wilderness data, causing noticeable frame drops and sluggish gameplay.
• Lack of Native Viewport Controls: Standard label background images did not natively support sub-rectangle panning, nearest-neighbor zooming, or fast incremental tile updates without disk round-trips.
To eliminate this lag while keeping Mudlet's UI architecture cohesive, rendering and camera viewport scaling were moved into Mudlet's existing TLabel widget in C++ (PR #13427), while keeping all BatMUD-specific game logic, Geyser window management, and marker overlays in Lua.

2. Core Architectural Decisions


A. Extending TLabel Instead of Introducing a Separate Widget

Following upstream Mudlet maintainer review feedback on an early TImageViewport (QGraphicsView/QGraphicsScene) prototype, the C++ implementation was redesigned directly onto TLabel:
• Why TLabel Won Over a Custom Widget:
	• Zero Duplicate Infrastructure: TLabel already integrates with TWindowRegistry, TMainConsole, TNullConsoleFrontend (headless testing), Geyser containers, stylesheets, z-order stacking, and screen-reader accessibility.
	• Native Mouse & Wheel Callbacks: Geyser.Label already provides setClickCallback, setMoveCallback, setReleaseCallback, and setWheelCallback—allowing Lua to drive smooth drag-panning, mouse-wheel zooming, and double-click pin placement without bespoke C++ event plumbing.
	• Child Geyser.Label Marker Overlays: Instead of a custom scene-graph marker layer in C++, POI pins (◆ Name) and the player indicator (@) are standard child Geyser.Label widgets positioned over the canvas using getLabelCanvasCoord / camera projection, supporting rich HTML styling and independent click callbacks.
	• Zero Overhead When Unused: Profiles that do not call setLabelCanvas() keep mCanvasImage null (0 bytes allocated) and follow TLabel's standard paint path.

B. In-RAM QImage Canvas & Crisp Nearest-Neighbor Viewport Rendering

• Mutable In-RAM QImage: setLabelCanvas() allocates a transparent QImage (Format_ARGB32_Premultiplied) in RAM (or loads an existing PNG into RAM).
• Sub-Rectangle Camera Viewport: setLabelCanvasView(name, centerX, centerY, zoom) stores the active camera center and zoom multiplier, painting only the visible source rectangle inside TLabel::paintEvent() (contentsRect()) with nearest-neighbor scaling (SmoothPixmapTransform disabled) so 8×8 wilderness glyphs stay sharp at any zoom level.
• Rate-Limited Tileset Caching: Host::blitLabelTile() caches up to 16 loaded tileset QImages in RAM per profile (checking file modification timestamps at most once every 2 seconds) and blits individual tile rectangles via QPainter::CompositionMode_Source—eliminating per-frame disk I/O during movement and zoom.

C. Copyright-Safe Fog-of-War & Deferred Persistence

• No Bundled Game Maps: mudlet-batmud-ui does not distribute copyrighted BatMUD world maps. Players can drop custom continent PNGs into <profile>/BatMUD_UI_data/maps/<continent>.png or start with a blank canvas in RAM where explored 8×8 terrain glyphs are baked live as they travel.
• Deferred Disk Flushes: During active travel and zooming, all tile blits (blitLabelTile) and POI edits happen strictly in RAM. The canvas PNG (saveLabelCanvas) and Lua data tables (world_tiles.lua, world_pois.lua) are flushed to disk on a debounced timer, when closing the map window, or on profile exit.

3. Mudlet C++ & Geyser Lua API Surface (PR #13427)

Mudlet exposes 5 general-purpose global functions (with matching Geyser.Label methods and script editor autocompletion in src/lua-function-list.json):

Global Function (Geyser.Label Method)	Purpose
setLabelCanvas(name, width, height)
setLabelCanvas(name, imagePath)
(or label:setLabelCanvas(...))
	Allocates a transparent in-RAM pixel canvas or loads an existing image into RAM, clearing any prior SVG, movie, or raster layer while keeping overlay text.
blitLabelTile(name, destX, destY, tilesetPath, srcX, srcY, w, h)
(or label:blitLabelTile(...))
	Blits a tile rectangle from a RAM-cached tileset directly onto the label's canvas without per-frame disk I/O.
setLabelCanvasView(name, centerX, centerY[, zoom])
(or label:setLabelCanvasView(...))
	Sets the camera center and zoom multiplier for nearest-neighbor sub-rectangle rendering.
getLabelCanvasCoord(name, labelX, labelY)
(or label:getLabelCanvasCoord(...))
	Converts widget-local label coordinates (accounting for stylesheet borders/padding and active camera pan/zoom) into canvas pixel coordinates.
saveLabelCanvas(name, filePath)
(or label:saveLabelCanvas(...))
	Exports the label's current in-RAM canvas to disk as a PNG image.

3. Mudlet C++ & Geyser Lua API Surface (PR #13427)Export to Sheets

4. Multi-Continent Flow (worldlet.lua / worldmap.lua)

1. Startup / Continent Switch: When BatMUD background protocol reports a continent change (e.g., laenor, lucentium, desolathya), flushActiveCanvasPng() saves the previous continent's dirty canvas if needed, then loadContinentIntoCanvas() loads either a user-supplied <continent>.png, a cached fog-of-war world_<continent>.png, or bakes explored tiles from world_tiles.lua using the generated 8×8 glyph atlas (world_tileset.png).
2. **Live Harvesting & Camera Follow:** Movement packets paint newly discovered tiles live via `blitLabelTile()`, update the zoom-scaled `*` player marker, and re-center the camera via `setLabelCanvasView()`.
3. **Interactive Pan, Zoom & Pins:** Left-dragging pans the camera smoothly; mouse-wheel scrolling zooms between `0.12x` (full-continent overview) and `16x` (keeping POI labels visible across the full zoom range in `auto` mode); double-clicking places or removes manual `◆ Pin (x, y)` markers converted via `getLabelCanvasCoord()`.
4. **POI Label Border & Right-Overflow Design:** Marker visibility is gated strictly by the `◆` anchor's pixel position (`lx >= 5`, `ly >= 9`, `lx <= cw - 8`, `ly <= ch - 12`) so Geyser `move()` never receives negative offsets (which wrap labels to the opposite border). Once a `◆` anchor is inside the canvas, its full place name is intentionally allowed to extend past the right edge of the compact `worldmap` window rather than truncating names because the names dont bother in mud setting where there is mostly allready read text underneath.

5. Implementation Roadmap

• [x] Research & Prototyping: Benchmarked Lua background-image regeneration vs. native Qt6 rendering; evaluated TImageViewport (QGraphicsView) and pivoted to extending TLabel directly per upstream maintainer feedback.
• [x] Phase 1 — Mudlet C++ TLabel Canvas (feat/label-canvas): Implemented mCanvasImage, blitTile, setCanvasView, canvasCoordFromLabelPos, and saveCanvas on TLabel with TMainConsole, TNullConsoleFrontend, and Host tileset caching.
• [x] Phase 2 — Lua API, Geyser Wrappers & Tests: Registered the 5 global Lua functions (safe against lua_error() longjmp leaks), added Geyser.Label wrappers, script editor autocomplete entries, C++ pixel-grab functional tests (LabelCanvasTest), and Busted specs (GeyserLabel_spec.lua).
• [x] Phase 3 — mudlet-batmud-ui Integration: Migrated worldmap.lua onto Geyser.Label canvas rendering with multi-continent switching, drag-pan, wheel-zoom, debounced PNG caching, and double-click POI pins.
• [x] Phase 4 — Documentation & Upstream PR: Posted MediaWiki API documentation and submitted upstream PR Mudlet/Mudlet#13427.
