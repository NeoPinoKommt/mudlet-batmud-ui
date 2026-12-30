mpackage = "BatMUD_UI"
author = "Borsio"
title = "BatMUD UI"
description = "Custom UI for BatMUD"
version = "1.0.0"
created = "2026-12-15T17:00:00+0200"

BatUI = BatUI or {}

-- World map zoom limits (multiplier: e.g. 0.12 = full continent, 3.0 = default, 16 = max zoom in)
BatUI.worldmapMinZoom = 0.12
BatUI.worldmapMaxZoom = 16

-- Zoom threshold where the low-zoom overview layer activates (range: 0.12 - 1.0, or 0 to disable overview)
BatUI.worldmapOverviewZoom = 0.25

-- Overview visual style when zoomed out past worldmapOverviewZoom:
--   "solid" = continuous solid terrain regions with dark roads (default, no vertical glyph lines)
--   "glyph" = quarter-scale terrain character glyphs (classic ASCII look)
BatUI.worldmapOverviewStyle = "solid"
