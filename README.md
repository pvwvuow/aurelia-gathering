# Aurelia: Gathering

A Herbalism and Mining helper for World of Warcraft. One addon, no data packs, no libraries.

- **Every spawn point, from the start.** All herb and ore spawn points of Classic, TBC and Wrath are built in
  (from the CMaNGOS world databases) and shown on the world map and the minimap with their icon.
- **One button on the world map.** The Aurelia sigil in its top left corner: herbs, ore, world map and minimap
  pins, frames or icons, the pin size, routes and guide lines at one click; right-click turns every herb and ore
  on the maps off and on. A right-click on the Aurelia minimap button opens the same menu.
- **Live state.** A point turns **green** when the node is up: point at its yellow Find Herbs / Find Minerals dot
  on the minimap, or at the node in the world, or start gathering it. It turns **gray** when it was gathered.
  (The game does not tell addons where the tracking dots are, so a point is green only once you have seen it.)
- **Respawn times.** Learned from your own gathers: a gathered node tells when it is back.
- **Guide lines at your feet.** Green to the most valuable node that is up, red to the nearest spawn point of the
  kind you track. Calm by design: they rest in cities, inns and dungeons, red lines are faint far away and fade
  while you stand still, red ones avoid spots where you were attacked, and green ones end right on the node when
  the game marks it. `/agwhy` tells why they show what they show.
- **Bag watch.** A word when 2 bag slots are left for herbs or ore, one warning when the bags are full and
  "(bags full)" on the node. Never repeated until there is room again.
- **Live routes.** One click builds a short closed loop through every usable spawn point of the zone (herbs, ore
  or both; only nodes that still give skill-ups if you want; a gold route through the kinds worth the most; a goal
  route through your farm goal only). Stops whose nodes were all just gathered are skipped. Drawn on the world map
  and the minimap, with an arrow and the distance to the next stop.
- **Farm goal.** Right-click a node in the Guide tab: the panel counts it and tells you when you have enough.
- **Busy zones and your best zones.** When others take the nodes before you, the panel says so and the chat names
  your best other zone. The Zones tab keeps your nodes and gold per hour for every zone.
- **Skill guide.** Which nodes give a skill-up at your skill (orange, yellow, green, gray), about how many nodes
  to your cap, the next new node, the best zones for your skill on your continent, and when to see the trainer.
- **Group.** Other Aurelia users in your party share their gathers and the nodes they see up with you.
- **World tooltips.** Point at a herb or a vein: the skill it needs, your skill and the skill-up chance.
- **Rare nodes.** Warning and sound when a Black Lotus (and other rare nodes) is up nearby.
- **Session panel.** Gathering time, nodes per hour, items, value and gold per hour (TSM or Auctionator prices when
  installed, else vendor price), skill-ups, a copyable report and the last ten sessions.
- **Find Herbs / Find Minerals** switch (`/agather bind ctrl-t` gives it a key), nodes you find yourself are added
  to the map, every game language.

`/agather` window, `/agather menu` what the maps show, `/agather hud` panel, `/agather herbs | ore | both` route for
this zone, `/agather goal 20 peacebloom`, `/agather guide`.
Part of the Aurelia suite: one round minimap button for all Aurelia addons, `/aurelia test` checks them.

Clients: Classic Era, Anniversary, Titan Wrath, Mists Classic, Retail and WoW Forever. The built-in spawn points
are for the Classic world (Classic, TBC, Wrath clients); on Mists and Retail the map fills with what you find.

License: GPL-3.0-or-later. Spawn data: CMaNGOS classic-db, tbc-db, wotlk-db (GPL-3.0).
