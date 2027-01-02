# VoidMap Changelog

## 0.9.1 — 2027-01-02

- **Search finds far more:** every hostile NPC and named object the map data places, not just the kinds we thought of. That's about 4,300 more NPCs (Hogger, Goldtooth, Old Murk-Eye, Qiaga the Keeper) and about 4,500 objects (the Gong of Zul'Farrak, altars, quest chests). NPCs show their level and whether they're elite.
- **Search by a drop:** type an item a named NPC or rare drops at least a quarter of the time (Sacred Mallet) and it takes you to that NPC.
- Towns, trainers, quests and friendly NPCs still come first for the same words: "mining" is the trainer, not a book called Mining.

## 0.9.0 — 2027-01-01

- **One look everywhere:** every VoidMap window now has the same rounded navy Void look as the map window. That covers the quest guide (Quest Book, zone lists, settings, route plan, weekly keys, quest LFG), the GPS box, search and cards, the dungeon guide (boss cards, loot roll and loot windows, BoE handout, import, the marking board) and the retail cheat sheets.
- Lists scroll with a slim bar; edit boxes let go when you press Escape.

## 0.8.0 — 2027-01-01

- **One quest page:** click any quest (beside the map, in the Quest Book, the zone lists or a search) for its page: what to do, where it starts, what comes first, worth it or not, the rewards, other VoidMap players on it, and a gold **Show the way**. It opens right over the list you clicked; right-click a quest to go straight to the way there.
- **One search box** on the map for everything: people and places, quests and items, grouped under headings.
- **One Settings:** a Settings button with every part's switches in one place (Parts, World map, Quest guide, GPS, Dungeon guide, Minimap and keys).
- **One name:** everything you see says VoidMap now (no more VoidQuest or VoidGPS in messages and tooltips), Key Bindings has one VoidMap section with each key named after its part, and `/vmap` reaches every part (`/vmap help`). The old commands still work.
- The old quest and cheat-sheet minimap buttons are gone: the Void hub button has them.
- **Fresh player data:** quest givers (2,811 seen by players, over half), mob spots, 1,098 dungeon mobs proven in real fights, NPC spots, with Alliance players' finds in too.

## 0.7.1 — 2026-12-31

- **Retail: the way to another continent.** "Show the way" to a place across the ocean now starts at the right portal or boat: the portal rooms in Stormwind and Orgrimmar, Silvermoon's portals and rootways, and the boats and zeppelins the game shows on the map. It never sends you to the other faction's. Inside one continent the arrow still points straight there, since you fly.
- **Void hub laid out by the six groupings:** Questing and travel, Layers and gathering, Bags gold and professions, Combat, PvP, Groups and raids. Each opens on its main addon, and Shift + right-click on the hub button lists the main addons with what each one includes.

## 0.7.0 — 2026-12-31

- **The cheat sheets are part of VoidMap now (was VoidCheatSheet).** On retail, every boss in the dungeon guide shows our short version and the tip for your role under the Adventure Guide's, with a link to the whole sheet. The sheet still pops up on pull in raids, the Mythic+ pool and delves, `/cs` still opens it, and your sheet settings move over by themselves. Updating VoidCheatSheet installs VoidMap.
- **The Quest Book on retail.** Every quest in every zone, grouped by continent: what you've done, what's in your log, what you can do now and what comes later, with search by quest, zone or reward item. "Can do now" is what the game offers this character right now (checked on the zone maps while the book is open). Open it with **Book** at the bottom of the quest guide or `/vq book`.
- Clicking a quest takes you to where it starts: where any of your characters saw it offered, or, on retail, where the game shows it on the map.
- **GPS search on retail learns as you play:** what each vendor sells, and the name, title and spot of NPCs you talk to, so "innkeeper", "cooking trainer" or an item name finds them. It starts empty and stays on your PC.

## 0.6.1 — 2026-12-31

- **Player data wins:** where Void players saw something themselves (you, or 2+ players agreeing), that now beats the open game data we ship to fill the gaps.
- **Fresh game data:** the newest WoW Forever quest, NPC and item data (open data and Blizzard's), and the game's own tables from the newest build.
- Quest givers: where 2+ players saw a giver now beats the shipped spot (it took 3); the GPS search uses those spots too.
- Quest items: where players actually looted each quest item comes first, also from mobs the open data never listed.
- Quest rewards: items the quest window showed that Blizzard's list lacked are added; reputation follows what was really paid (bonuses and maxed factions left out).
- Dungeon marks: names our fights proved stand even when the old mob list doesn't have them (WoW Forever changed some mobs); about 1,000 proven looks ship now.
- GPS: vendors list what players saw them sell, at the spot they stand; rares and NPCs stand where players saw them; farm spots for materials follow where players saw the mobs.

## 0.6.0 — 2026-12-30

- **M opens VoidMap with the map in it:** the same tabs sit on the map, and M again closes it.
- **Now:** your one next stop, the nearest quest stop you can use right now. Nothing moves until you press Go; right-click for not now. Turn-ins show only once a quest is finished.
- **One switch on the map: Quests | Dungeons | Explore.** In Dungeons the dungeon's card sits beside its map; a cleaner Explore panel.
- **Cleaner Dungeons and Quest Book pages:** For you now plus one card (quests, loot you can use, bosses; group tools only in a group); the Quest Book shows what's near you first.
- **Dungeon GPS (WoW Forever):** Next boss in every live dungeon; the route takes real fights only (wanderers optional, event bosses last); the card's gold button leads to the next boss. The live box stays on screen when the game UI is hidden; friendly NPCs are small dots and dead bosses grey.
- Quests: a how-to line on each quest, and routes never lead through the other faction's capital.
- **Help layer hopping only while you're AFK:** a new switch right under Help Void layer hopping, for players who only want to help while away (WoW Forever). Also in the quest guide's settings.
- **Resize any Void box: hold Ctrl + Alt and roll the mouse wheel over it.** It keeps its size and its spot after a reload; the plain wheel stays the camera's.
- Thin borders and rounded edges no longer get cut off or vanish at some screen sizes, and every Void window has the same rounded Void look.
- Our lines on the game's tooltips go one under the other and wrap, so tooltips stay thin.
- Lighter: one copy of the quest, trainer, area, reputation and bag data instead of one per part.

## 0.5.2 — 2026-12-26
- **The Void addons panel (minimap button) is tidier:** VoidMap is one entry, Map & quests, with World map, Quest guide and GPS listed under it; the old separate Quests and GPS entries are gone. Each line opens that tab of the VoidMap window.
- The Void hub window says what's in VoidMap now: the world map, the quest guide, the GPS and the dungeon guide.

## 0.5.1 — 2026-12-26
- **WoW Forever: the Void network now keeps its trusted keepers up to date by itself.** Players who have shared confirmed data for a month become keepers, and keepers who stop playing drop out, so finding a helper on another layer keeps working as the network grows. Contributions are only recorded on each player's own PC.
- **WoW Forever: zone keepers now work for the Alliance too.**

## 0.5.0 — 2026-12-26
- **WoW Forever: everything you share now also travels over the Void swarm,** not only the shared channel: herb, ore and skinning spots, quest and dungeon finds, rares, layers and the rest. The swarm has no size limit and no channel a griefer can take over, so sharing keeps working as more players join. Each kind of data only goes to players who share that kind (quest data never reaches someone without a quest addon), and a spot still only counts once several different players report it.
- **WoW Forever: layer hops between Void players work much better.** VoidMap carries the Void layer engine, which now finds helpers through each zone's *keepers*: long-time Void players who know which Void players are on which layer. With Help others change layer on (as before), other Void players can find you.
- Fixed (WoW Forever dungeons): the live map could stop with an error when the game window changed size, the UI scale changed or the camera's field of view changed while it was working out where you stand.
- WoW Forever: while you hold a random hourly channel, the Players online count also counts the players in your half's usual channel, so it shows the whole network again instead of only you.
- WoW Forever, fixed (the random hourly channels from December 31): the known Void player who picks the next hour's channel no longer picks a second one after a /reload in the last minutes of the hour. The channel already picked is kept, also when the reload ends after the hour.
- WoW Forever, fixed: right after logging in, the channel a picker had just made could be dropped because the game hadn't shown its member list yet. It now looks again for a few seconds first.
- **WoW Forever: the Void sharing network gets much harder to grief.** From December 31 each hour's channel gets a random name, picked by a known Void player who joins it first (so they own it and nobody can ban others there), and the name is passed to every Void player over hidden whispers. Until now anyone could work out the channel names from the public code, sit in them ahead of time and keep players out. Until the 31st nothing changes. After it, older versions stay on the old channels and share with fewer players: update every Void addon.
- A channel name sent by players the addon doesn't know yet is checked before you stay (is its owner a known Void player?), and players who send fake names are ignored for the rest of the hour. Bursts of fake whispers can't pile up or make you hop channels.
- Fixed: on WoW Forever the network read only your first name. It now uses your first name and surname, the way other players see you.
- Shared spots (WoW Forever): a player only earns trust for a spot that another player saw too, once per spot, so two alts can't build trust by confirming each other.
- **WoW Forever: the Void sharing network is now two halves.** The shared channel had grown to about 240 players, and the game started turning late joiners away ("blocked" right after logging in, or after the network moved channels). Each player now uses one of two channels, picked from their name, and the two halves tell each other how many are on the other side and who, so the Players online count still covers everyone and shared data still crosses over. Older versions all stay in the first half: update every Void addon.
- **WoW Forever, fixed: kept out of the channel for the rest of the hour.** When the channel won't let you in, the addon now tries again every 5 minutes, and a /reload tries again straight away. The status line no longer says you were banned: the game only says "not allowed", and a full channel is the likely reason.
- **New: VoidQuest is part of VoidMap.** The quest guide (your next step and the guide box, where quests start, the Quest Book, quest-giver pins, the leveling coach, Legacy, shared quest-giver spots) now comes with VoidMap; /vq works as before. Your learned quest givers, settings and goals move over the first time you log in, on each character. VoidQuest turns into a small file that only hands its data over; you can remove it once every character that used it has logged in.
- **New: VoidGPS is part of VoidMap.** The GPS (search a place, an NPC, a service or an item, a route there through zones, rare alerts, errands, flight paths on the map) now comes with VoidMap. Your recent searches, errands, costs and rare log come with it the first time you log in. VoidGPS turns into a small file that only hands its data over; you can remove it after that.
- **New: Parts.** VoidMap's settings (and its page in the Void hub) list its parts: World map, Dungeon guide, Quest guide and GPS. Uncheck what you don't want: a part that's off runs nothing, and its settings are kept. A change takes a reload.
- **WoW Forever: shift-click a quest in the map's list to put it into VoidLFG's or VoidQuest's LFG post,** not only into chat.
- **WoW Forever, new: loot rolls with one click.** The group leader, an assistant or the master looter gets a window with what dropped; click Roll and everyone sees a raid warning, and everyone with VoidMap gets a box with Main spec, Off spec and Pass buttons (they roll 1-100). The window shows the rolls in order and who won, and the master looter hands it over with one more click. You set the rules: main spec over off spec, +1 / +2 (who won before goes last), the time to roll. Soft reserves count, items can be hard reserved, and a tie rolls again. Drop an item from your bags in the window to roll that out too. Players without VoidMap just type /roll (or /roll 99 for off spec). Open it from the dungeon guide's Reserve tab; on master loot it opens by itself when you loot. Nothing rolls, passes or gives loot by itself.
- **WoW Forever, new: the roll box opens whoever leads.** When your leader writes "Roll for [item]" in a raid warning or group chat, you get the same box, also when they use another loot addon or none. Off spec rolls 1-99 there (or the number the leader names). Switch it off on the Reserve tab.
- **WoW Forever, new: the roll box tells you if it's better.** It names the piece you wear in that slot and says how much better or worse the new one is, by VoidGear's score (item level without VoidGear).
- **WoW Forever, new: won items go into the trade by themselves.** When the winner opens a trade with you, their item goes in and you both just press Trade. The roll window has a Trade button, shows how long each item can still be traded, and warns you at 30 and 10 minutes. It remembers what you owe through a /reload.
- **WoW Forever, new: Roll all.** One click rolls out every item on the list, one after another. Group chat gets a line when 5 seconds are left (you can turn that off under Rules).
- **WoW Forever, fixed: "You aren't in a party." after a layer hop, from other addons too.** When the hop's helper leaves, the game still counts you as "in a group" of one for a while, and any addon that talks to the party then (DBM does) got that line back in chat. While nobody else is in your group it is now hidden; in a real group it still shows.
- **WoW Forever, fixed: "You aren't in a party." still showed up after a layer hop.** When the hop's helper leaves, the game still counts you as "in a group" of one for a while. The dungeon guide's loot-reserve check asked that group whether a reserve was open, and the game answered "You aren't in a party." It now only talks to the group when someone else is really in it.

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
