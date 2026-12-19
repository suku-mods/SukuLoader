# HUD panels (loader/hud_panels.gd)

How the loader makes the race HUD's panels fit their content. Game 4.7.1.

## The game's panels

The race HUD builds each corner panel once, at a fixed size: a Control with
a rounded-rectangle background (a Polygon2D named `PanelMist`, whose shader
takes the panel size, or `PanelFill`), an outline (Line2D `SoftBorder`) and
a short accent line on the top edge (`QuietHighlight`). Nothing resizes
them later, so text larger than the panel spills out. RankPanel also has
the map emblem (`SceneEmblem`) and its pulse bars (`ScenePulse`) in its
top-right corner, over anything long in the first line.

## What the loader does

- When a race HUD appears (`watch_nodes` on its script) the loader notes
  every panel (a Control with one of those backgrounds and an outline), its
  first size and the corner pieces' positions.
- Every frame, for every visible panel: the box around its visible children
  other than the drawn parts and the corner pieces. A label counts by its
  text (`get_minimum_size()`, placed by its alignment), not by its
  rectangle; an empty label counts as nothing.
- Children that already stick out of the panel as the game built it (the
  item slot's glow) are decoration and never measured.
- New size = that box plus a margin, and on the right enough room for the
  corner pieces (18 px gap), never less than the first size. The margin is
  14 x 10, or the game's own spacing where that is tighter (the item slot's
  icon sits 8 px from the edge), so a panel as the game laid it out never
  grows. When it changes,
  the background outline and border are rebuilt as a rounded rectangle
  (radius 12) of the new size, the shader gets the new size, and the corner
  pieces move by the added width.
- A panel on the right half of the screen grows to the left: it moves left
  and its content right by the added width. Untested: no right-side panel
  has needed it yet, and the HUD puts its panels back in place when the
  window is resized, which would undo the move.
