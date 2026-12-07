# Changelog

## 0.11.1

- Minimap: spawn points are small open frames, so the game's yellow tracking dot stays visible inside,
  and they no longer catch the mouse: pointing at a yellow dot shows the game's tooltip, Aurelia reads
  it and the frame turns green. Moving to the next dot while the tooltip stays is read too.
- Guide lines lead only to nodes the game has shown you up (no more guessing). With several up, the
  most valuable one gets the green lines, the others a thin faint gray line each.
- Soft target: walking up to a node (clients with interact targeting) marks it up as well.
- Options: minimap frames or icons; guide lines also to spawn points (red).

## 0.11.0

- Guide lines at your feet: two lines lead to the nearest herb or ore. Green with the item when the
  node is up, red when only the spawn point is known. They shrink as you come closer, and the spot
  glows when you stand on it. /agather lines turns them on or off, /agather feet <offset> moves them.

## 0.10.1

- Spawn data fixed: points that can hold one of several nodes (copper or tin, fel iron or adamantite
  and so on) were missing, so Elwynn copper and all Outland ore had no points. They are all in now.
- New nodes: Netherdust Bush, Nethercite Deposit, Bloodthistle, Frozen Herb.

## 0.10.0

- Every herb and ore spawn point of Classic, TBC and Wrath built in (CMaNGOS data), on the world map and minimap.
- Live state: green when a node is up (seen on the minimap or in the world), gray when gathered.
- Routes: a short loop through the zone's spawn points, drawn on both maps, with an arrow to the next stop.
- Best zones for your skill, hide any node kind, warning for rare nodes.

## 0.9.0

- Test build. Node recording (world map + minimap), skill guide, world tooltips, session panel with
  items, value and gold per hour, Find Herbs / Find Minerals switch.
