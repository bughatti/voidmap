# VoidMap Changelog

## 0.4.7 — 2026-12-14
- **WoW Forever, fixed: a "blocked action" error from VoidNet during fights.** When the game turned you away from the Void sharing channel and the retry landed in a fight, the addon tried to leave the channel mid-combat, which the game blocks (BugSack showed `LeaveChannelByName`). It now waits until the fight is over, then rejoins.

## 0.4.6 — 2026-12-12
- **WoW Forever, fixed: a stray "You aren't in a party." in chat.** When a layer hop didn't go through (you accepted the helper's invite but the group never formed), VoidLayer still tried to leave the group as it moved on, and the game answered "You aren't in a party." at what looked like random moments. Now it only leaves a group you're really in. The fix reaches every Void addon you run.
- **WoW Forever, fixed: the players box could say "rejoining..." for minutes after you were back in.** When the game turns you away from the Void sharing channel for a moment (it does that after some loading screens), VoidNet tries again and gets back in, but the box only showed your numbers again at its next 5-minute check. Now it reads the channel as soon as you're back in, so the numbers return within seconds.

## 0.4.5 — 2026-12-10

- **WoW Forever: the new raids' entrances get learned.** Walk into Hyjal Summit or The Barrow Deeps and the dungeon map notes the entrance where you walked in, then shares it with other Void players (it shows for everyone once 2 players agree). Hyjal Summit was missed before because the game calls the raid by a different name than our list. VoidGPS then routes to those entrances too.

## 0.4.4 — 2026-12-09

- **WoW Forever, fixed: Void addons no longer take your low chat channel numbers.** The Void sharing channels used to be joined before the game's own, so General or Trade had a different number for you than for everyone else (ask a guildie "what number is General?" and yours didn't match). Now the Void channels are moved behind the game's channels and any you joined yourself, keeping their order, so /1, /2 and the rest match everyone else's. It happens by itself a few seconds after you log in, never in combat or in a battleground.

## 0.4.3 — 2026-12-08

- **WoW Forever, fixed: Void sharing no longer shows "blocked" after a loading screen.** Right after a loading screen (entering a dungeon, a battleground, a /reload) the game can turn you away from the sharing channel for a moment. VoidNet read that as a ban and used up every backup channel in seconds, so sharing stayed "blocked" for up to an hour. Now it tries the same channel again (after 20, 40 and 80 seconds) and only moves on if it keeps being refused; a real ban or a changed password still moves on at once. While it tries again, the Players online box says "rejoining..." instead of "blocked".

## 0.4.2 — 2026-12-07

- **WoW Forever: hijackers of the sharing channel are kept out, without hurting innocent players.** Only an act the game itself names (someone kicking or banning a player, or changing the channel password) can mark a player as a hijacker, and only after they were asked and never answered as a Void player over about half an hour; a Void player heard from in the last hour is never marked. Such a mark is shared with other Void players (it counts once 3 of them saw it), and a Void player who owns the channel bans marked hijackers from it. What is only suspected (someone handed moderator powers by hand, a refusal right after someone gained power) stays on your client: that player just isn't handed the channel.
- **WoW Forever, fixed: sharing no longer gets stuck on "blocked".** When VoidNet moved to a backup channel, it joined the new channel before the game had let go of the old one; the game refused that join, it was read as a ban, and every backup of the hour went in seconds: the players box said "blocked" until a /reload. It now leaves first and joins once the old channel is gone, and tries a refused join once more before it counts. When every backup refuses you (someone can take them over, since the names come from public code), it falls back to one of the hour's channels that still lets you in and stays there, instead of showing "blocked" for the rest of the hour; only if all four refuse you does it show "blocked", and it tries again every 5 minutes. A channel owner who doesn't answer now gets 5 checks a minute apart (was 3, 30 seconds apart) before everyone moves, so a Void player busy in a long boss fight isn't taken for a hijacker.

## 0.4.1 — 2026-12-05

- **VoidHub window, calendar pages (with VoidCalendar):** with "My time" on, events sit on their date in your time (a 12 AM raid showed a day late). The month view's "+N more" no longer hides under the third event. The Start page's next event shows its time, skips events that already started, and says "Running now" for holidays under way.

## 0.4.0 — 2026-12-02

- **VoidDungeon is part of VoidMap now (WoW Forever).** The dungeon guide (dungeon maps with every boss numbered, your quests and the quests before them, boss loot with drop chances, the path and best routes, boss tips and the boss card, soft reserve, the BoE list and the marking board) comes with VoidMap. It works and looks the same: open your map inside a dungeon, or the **Dungeons** button in the title bar. One addon to install instead of two: VoidDungeon on its own never loaded without VoidMap, and nothing said so.
- **Your VoidDungeon data moves over by itself:** pins, runs, marks, learned mobs, settings and your BoE list (per character: log in once on each character that used it). It needs VoidDungeon 1.0, a small last version that only keeps that data readable; then you can remove VoidDungeon. While an older VoidDungeon is still installed, it keeps running the guide as before and VoidMap waits, so nothing runs twice.
- **Retail:** none of the WoW Forever part loads there (no dungeon data, no Void network).
- **New on retail: the dungeon guide.** The **Dungeons** button in the title bar opens any dungeon or raid beside the game's own map of it (with its boss pins), and the bar above the map becomes the dungeon's own ("< World map", the dungeon picker, its floors); inside a dungeon or raid it opens on that one by itself. **Bosses**: every boss, the killed ones marked, and the Adventure Guide's tips for your role first (click a boss and the map turns to its floor). **Quests**: your quests for it from your quest log, and any the game offers you on its map. **Loot**: what drops for your spec, boss by boss, at the difficulty you pick, or for every class. **Keys** (this season's Mythic+ dungeons): the time limit, your best run, your rating there and this week's affixes. **Entrance**: a pin on the door, and a VoidGPS route when you have it. All from the game's own Adventure Guide and Mythic+ data; none of it loads on WoW Forever.
- WoW Forever, the dungeon guide's Quests tab: when you've done every quest of a dungeon it now says so, instead of only "In your log: none".
- Fixed: the map could hang the game on a map that is its own parent (a guard on the climb to the continent; seen on retail).

## 0.3.8 — 2026-11-30

- **VoidHub window (WoW Forever): no more redrawing over and over.** Its pages redraw only when something they're waiting for arrives. The Quest Book page used to redraw whenever any item loaded anywhere in the game (tooltips, the Auction House), and the gear upgrade pages could redraw every second with a short pause.

## 0.3.7 — 2026-11-30

- **Fixed: the title bar buttons did nothing with some other addons.** With an addon that lets you drag windows by their title (OneForAll's "move windows"), Dungeons, Explore, Big, Settings and Quests showed their tooltip but a click did nothing: the invisible title strip of Blizzard's map took it. VoidMap's title bar now lies on top. (Thanks to the GitHub report.)

## 0.3.6 — 2026-11-29

- **VoidHub window, Start page:** the weather where you are, next to your zone, with an animated sky behind your name: rain, snow, a sandstorm, the sun by day, or the moon and stars on a clear night.
- **VoidHub window:** new pictures for VoidHonor (the battleground box with its capture timers) and VoidChat (the Trade board) on the pages of Void addons you don't have yet.

## 0.3.5 — 2026-11-25

- **VoidHub window (WoW Forever):** right-click the VoidHub minimap button (or type /vhub) for every Void addon in one window: quests, layers, gear, gold, professions, combat, dungeons and more, each drawn from its own addon, with a Start page for what to do right now. Addons you don't have show a screenshot and how to get them. Shift + right-click opens Copy settings from another character. It comes inside every Void addon: nothing extra to install.

## 0.3.4 — 2026-11-21

- **Fixed on WoW Forever: per-character settings.** The game stopped telling addons your realm's name, so your character's own settings were no longer loaded or saved. They are again, from where they were saved before.

## 0.3.3 — 2026-11-21

- **Works next to Questie.** The "place a map pin" button stays in VoidMap's toolbar (Questie's map buttons kept moving it onto the title bar), and VoidMap's fix for map-pin errors in combat no longer touches Questie's own pins.

## 0.3.2 — 2026-11-20

- Area names updated with WoW Forever's newest data.

## 0.3.1 — 2026-11-19

- **The quest list stays in one order.** It used to rearrange itself for whatever map you were looking at, so quests jumped between headings after you clicked one. Now it always shows your quest log's headings A to Z, quests by level; quests on the map you're looking at just get a small dot.

## 0.3.0 — 2026-11-15

- **Licence: VoidMap is now GPL-3.0** (was MIT), because it ships WoW Forever area data from VoidDB, which includes GPL-3.0 open data. Credits in the README and in NOTICE.txt.

## 0.2.9 — 2026-11-13

- **Fixed: "Interface action failed because of an AddOn" when you open the map in a fight.** After the map had been moved to another zone by an add-on (a quest list, a search box, Big / Small, the zoom buttons), opening it in combat made the game block part of placing each quest pin and name VoidMap (or another add-on) as the cause. VoidMap now keeps map pins from doing that in combat, whichever add-on touched the map first, and simply opening the map no longer leaves that trace in the first place.

## 0.2.8 — 2026-11-12

- **Fixed: a side of a box could be missing**, e.g. the right line of the recipes box and its buttons when the game window is an odd number of pixels wide. Every Void box now always shows all four border lines.

## 0.2.7 — 2026-11-12

- **With VoidQuest on WoW Forever: the quest page says when an item comes from another quest** (Catch of the Day: the Bloodbelly Fish come from Jinar'Zillen's "Fish in a Bucket").
- **WoW Forever: Explore view.** The new **Explore** button in the title bar shows your progress toward **Explore Azeroth** (a Legacy point): zones explored per continent, the zone you're looking at with the areas you haven't discovered (click one for the way there), and every zone of the continent with its count (click to open its map). While it's open, the map marks each area you haven't discovered.
- **The settings window can be dragged and stays where you put it**, even after a restart.
- The Void hub's info window now stays where you put it.

## 0.2.6

- **Quest rewards show their tooltip.** On a quest's page, hover a reward item to see what it is, with your equipped item beside it to compare. Shift-click links it in chat, Ctrl-click tries it on. Reward names are colored by quality.
- **The Void hub button on the minimap opens one panel now:** every Void addon you have, by name, grouped by what it helps with, with its on/off switches right under it. A **Background** slider makes the panel see-through. On WoW Forever, Void addons that do nothing there are left out.

## 0.2.5

- **Fixed: right-clicking another quest in VoidQuest now moves the map too.** With the map already open, the quest's page changed but the map stayed on the first quest's zone.

## 0.2.4

- **Fixed: box borders missing a side.** Depending on where a window sat on screen, its left, right or bottom line could vanish. Borders are now exactly one screen pixel and can't round away.

## 0.2.3

- **Room for plug-ins:** another Void addon can now add a button to VoidMap's title bar and use the side area beside the map. The first one is VoidDungeon (coming soon): dungeon maps, quests, loot and boss tips for WoW Forever, right inside VoidMap. Nothing changes if you don't have it.

## 0.2.2

- **Fixed: abandoning a quest from its page.** The page now goes back to your quest list once the quest is gone (it used to sit on "no longer in your log"), and opening another quest right after works without closing the map. Abandon also warns about the quest's items, like the game's own button.

## 0.2.1

- **Fixed:** a flood of Lua errors from trail recording during fights, when the game hides your movement speed. VoidMap now pauses recording until it can read it again.

## 0.2.0

The map gets a window of its own.

- **New window, same map.** VoidMap now has its own window, title bar, toolbar and footer. Inside it is the full world map with every pin, from Blizzard and from your other addons.
- **World / Continent / Zone navigation** with a menu at each level to pick another map, plus a **Floor** picker on maps with levels.
- **Filter and Pin**: Blizzard's map filters and map-pin button, in VoidMap's toolbar. **Zoom** buttons.
- **Your quests beside the map**, the ones on the map you're looking at first. Hover for objectives (the quest lights up on the map), shift-click to link it, right-click to stop tracking it. Replaces Blizzard's quest log panel. **L** opens the map with the list.
- **Read the whole quest:** click a quest in the list for its objectives, full text and rewards, with Track, Share and Abandon. Ctrl-click tracks it straight away.
- **Fold the quest list away** with the arrow tab on the map's right edge (or the Quests button), like Blizzard's map.
- **Drag the corner to size the window.** The map keeps its shape. **Big / Small** switch.
- **Coordinates** for you and the cursor at the bottom. With TomTom installed, TomTom's map coordinates are hidden because they'd show twice.
- **Trails:** VoidMap records the paths you walk, for VoidGPS's walking routes. Count at the bottom right; you can turn it off in Settings.

## 0.1.0

First version (not released): moved and sized Blizzard's map window.
