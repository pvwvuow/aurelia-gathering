# Changelog

## 0.15.0

- A button on the world map (top left, the Aurelia sigil): click it for a small menu of what the
  maps show: herbs, ore, nodes on the world map and on the minimap, frames or icons, nodes with no
  skill-up left, the pin size (- / +), the routes, the guide lines, the session panel. "Hide all"
  turns every herb and ore on the maps off and on again; a right-click on the button does the
  same. The sigil is gray while they are off. Right-click on the Aurelia minimap button (or
  /agather menu) opens the same menu.
- Live route: a stop whose nodes were all just gathered (by you or your group, or found gone) is
  skipped, and the arrow says how many it skipped.
- Gold route: through the kinds of the zone that are worth the most, the cheapest third left out.
- Farm goal: right-click a node in the Guide tab (or /agather goal 40 peacebloom). The panel counts
  it ("Goal: Peacebloom 23/40"), one warning when it is reached, and the Goal button of the Route tab
  builds a route through that node only. /agather goal off clears it.
- Respawn times: the addon learns how long each kind of node takes to come back (from the nodes
  you gathered and saw up again). The map tooltip of a gathered node says when it is back.
- Busy zones: a green node you came to and found gone was taken by someone else. When that is 40%
  of your last nodes there, the panel says so and the chat names your best other zone, once.
- Your zones: nodes and gold per hour for every zone you gathered in, in the Zones tab, and your
  best zones on top.
- Danger: a fight or a death while you are out gathering marks the spot (7 days). Red lines prefer
  other spots, the label says "(danger)" and the map tooltip how often.
- Skill: the panel tells about how many nodes are left to your skill cap, and the chat says once
  when it is time for the trainer.
- Group: other Aurelia users in your party or raid get your gathers (gray for them) and the nodes
  you see up on the minimap (green for them). Not in dungeons. Option "Share gathers and nodes
  seen up with my group".
- /agather bind ctrl-t (any key): that key switches Find Herbs / Find Minerals.

## 0.14.0

- Calm guide lines: they rest in cities, inns and dungeons, where nothing grows (option "Guide
  lines rest in cities, inns and dungeons").
- Red lines (a spawn point not seen up) follow your tracking: with Find Herbs on they lead to herbs
  only, with Find Minerals to ore only, the kind whose yellow dots you can check. Farther than 120
  yards they are thinner and fainter, and when you stand still for 8 seconds (talking, trading,
  waiting) they fade. Green lines stay as bright as before: that node is there.
- Bag watch: a word in the chat when 2 bag slots are left for herbs or ore (herb and mining bags
  count, and the reagent bag on Retail), one warning when they are full, and "(bags full)" beside
  the green node. Never said again until there is room (option "Tell me before my bags are full").
- /agwhy shows whether you are in a quiet place, the tracking the red lines follow and your free
  bag slots.

## 0.13.0

- The addon learns your server: a spawn point found empty three times where you never gathered is
  left out of the red lines (saved, so it stays out). Seen up or gathered once, it is back.
- A spot you gathered at before wins over a nearer one that was never seen up.
- /agwhy shows how many spawn points are left out.

## 0.12.5

- The name plate of the node the game picks is also read from its inner frame, and /agwhy says
  why a name plate that was found could not be used (locked by the game, or no place yet).

## 0.12.4

- The lines no longer depend on where the character faces when the node is on the screen: they
  end on the node itself, at its name plate (the game now puts one on the node it picks) or at
  the mouse when you point at the node in the world. The camera can look anywhere.
- A green node that is only a guess (the game named it, not its place) says so: "~14 yd (guess)".
- /agwhy tells whether the lines were aimed at the name plate or the mouse.

## 0.12.3

- Red lines are back, as in the first versions: when nothing is green, the lines lead to the
  nearest spawn point you can gather (red, "spawn point"). When the game shows the node is up
  (its yellow dot under your mouse, its tooltip, or the icon above it as you come near), the
  lines turn green. On for everyone once; the option "red to spawn points" turns it off.
- At a red spawn point the game names nothing within 11 yards for 3 seconds: the node is not up.
  The spot is grayed out (every kind that spawns there) and the lines go on to the next one.

## 0.12.2

- The game picks a node by itself only from about 16 yards (its limit, whatever the range is set
  to). At that distance the guide lines were 17 pixels long: there, but not to be seen. They are
  never shorter than 44 pixels now and thicker.
- Herbs and veins the data does not know (a server's own, like Frilled Lichen): once you gathered
  one, its name is a node. Its dot on the minimap, its tooltip and the interact target turn its
  spot green and the lines lead there. Before, such a node never turned green.
- Pointing at a node in the world from afar: its spawn point turns green when it is the only one
  of that kind within 120 yards that is not gathered (or clearly the nearest). Before, only
  within 45 yards.
- A green node with no skill-up left is led to (it was left out when gray nodes are hidden).
- /agwhy: every change of what the guide lines show is in the log, with the interact target and
  whether its name plate was found, and world tooltips that are no node. 40 entries.

## 0.12.1

- A mark above the node the game has picked near you: the item it gives in a square frame,
  right above the game's own icon, so the node is seen from afar. The guide lines end on it.
- A node you cannot gather yet (skill too low) is no longer passed over in silence: it gets thin
  gray lines and the label says what it needs ("needs Herbalism 70, you have 64"). The same
  thin gray line when a more valuable node is up elsewhere.
- A node with no skill-up left was hidden from the guide lines when the game picked it. It is
  led to now: it is right there.
- The name plate of the picked node is found in the list of name plates too, and its name is
  read from the plate when the game gives no name. A picked node that is behind you is named
  under your feet ("close by, turn around").
- /agwhy tells much more: what the game's interact target is (name and object id), whether it
  is a herb or vein, its name plate, the interact settings, your skills, and the last 20 things
  the game told the addon (minimap dots you pointed at, tooltips, interact targets) with what
  was done with each.

## 0.12.0

- The node you just gathered no longer turns green again. It lingers while you loot it and still
  named itself (soft target, tooltip, a second click that fails): for 30 seconds after a gather
  that spot stays gray. A second click during the loot no longer loses the gather either.
- A yellow dot that is on no built-in spawn point gets its own green frame right on the dot, and
  the guide lines lead there. Before, the frame beside it stayed as it was and nothing turned
  green. When you gather it, the frame moves to the exact place.
- Soft target and world tooltip only tell that a node is near, not where: the point they turn
  green is a guess. It lasts 4 minutes instead of 7 and goes gray with any gather of that kind
  within 60 yards, so no green ghost stays behind. The soft target reaches 45 yards now.
- Exact guide lines: when the game puts its icon above a herb or vein in reach, the lines end
  right on it on the screen (also for a node on no known point).
- The tooltip of another addon's map pin no longer marks a node up. /agwhy shows how each green
  node was seen and how long ago. Minimap view radius fixed for clients without the radius API.

## 0.11.3

- /agwhy: a copyable report of what the guide lines see (green nodes near you, why one is not
  led to, facing, combat), to find out at once why there are no lines.
- Clients with interact targeting: the game is set to pick up herbs and veins all around you
  (as far as it allows), so nodes you pass turn green by themselves.

## 0.11.2

- No more green ghosts. Starting to gather no longer marks a guessed point green (the point nearest
  to you could be another one, which stayed green after the real one turned gray). Gathering now
  grays every point of that spot, the built-in one and your own.
- A world tooltip marks a node up only when one point of that kind is near you; the minimap tooltip
  only matches points within a few pixels of the cursor.
- When you stand on a green node for 4 seconds and gather nothing, it is taken as gone and the
  guide lines move on to the next one. Green lasts 7 minutes (others may take the node).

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
