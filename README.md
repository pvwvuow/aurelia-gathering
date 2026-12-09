# Aurelia: Gathering

A Herbalism and Mining helper for World of Warcraft. One addon, no data packs, no libraries.

- **Every spawn point, from the start.** All herb and ore spawn points of Classic, TBC and Wrath are built in
  (from the CMaNGOS world databases) and shown on the world map and the minimap with their icon.
- **Live state.** A point turns **green** when the node is up: point at its yellow Find Herbs / Find Minerals dot
  on the minimap, or at the node in the world, or start gathering it. It turns **gray** when it was gathered.
  (The game does not tell addons where the tracking dots are, so a point is green only once you have seen it.)
- **Guide lines at your feet.** Green to the most valuable node that is up, red to the nearest spawn point of the
  kind you track. Calm by design: they rest in cities, inns and dungeons, red lines are faint far away and fade
  while you stand still, and green ones end right on the node when the game marks it. `/agwhy` tells why they
  show what they show.
- **Bag watch.** A word when 2 bag slots are left for herbs or ore, one warning when the bags are full and
  "(bags full)" on the node. Never repeated until there is room again.
- **Routes.** One click builds a short closed loop through every usable spawn point of the zone (herbs, ore or both;
  only nodes that still give skill-ups if you want). Drawn on the world map and the minimap, with an arrow and the
  distance to the next stop, and the loop length and time on foot or mounted.
- **Skill guide.** Which nodes give a skill-up at your skill (orange, yellow, green, gray), the next new node,
  the best zones for your skill on your continent, and a note when you need the trainer. Hide any node kind.
- **World tooltips.** Point at a herb or a vein: the skill it needs, your skill and the skill-up chance.
- **Rare nodes.** Warning and sound when a Black Lotus (and other rare nodes) is up nearby.
- **Session panel.** Gathering time, nodes per hour, items, value and gold per hour (TSM or Auctionator prices when
  installed, else vendor price), skill-ups, a copyable report and the last ten sessions.
- **Find Herbs / Find Minerals** switch, nodes you find yourself are added to the map, every game language.

`/agather` window, `/agather hud` panel, `/agather herbs | ore | both` route for this zone, `/agather guide`.
Part of the Aurelia suite: one round minimap button for all Aurelia addons, `/aurelia test` checks them.

Clients: Classic Era, Anniversary, Titan Wrath, Mists Classic, Retail and WoW Forever. The built-in spawn points
are for the Classic world (Classic, TBC, Wrath clients); on Mists and Retail the map fills with what you find.

License: GPL-3.0-or-later. Spawn data: CMaNGOS classic-db, tbc-db, wotlk-db (GPL-3.0).
