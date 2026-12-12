# DEPTH PLAN: making Uprising a real, deep game (the loop's master list)

User, 2026-12-07: *"just let it go wild... most games made by people just have so much depth, you need to invent
everything, then I can go and tweak... I don't need it fast, I need it deep and good... surprise me."*

How the loop works this file (one node per round):
1. Take the first node whose status is `todo` and whose `needs` are all `done`.
2. **Design it yourself.** Write `docs/depth/<ID>.md`: what it is, the rules with numbers, how it ties into the
   other systems, what the player sees and does minute to minute, the reference games it borrows from. Every
   decision is "Claude's call, for the user to tweak". Invent freely; don't ask.
3. **Build it whole**: sim rules in `v2/sim/` (no nodes), content in `data/v2/` JSON, UI/scenes, hooks into the
   garage, the PC, the map, the fight and the morning/night loop, saving (GameState, serializable).
4. **Prove it**: a bot in `tests/` that prints PASS/FAIL for its core promise, added to `tools/verify.sh`;
   screenshots for anything visual (look at them; fix what looks broken).
5. `tools/verify.sh` green, the `reviewer` agent on the diff, fix its real findings.
6. Commit + push (the `claude/` branch), mark the node `done` here with one line of what was built, update
   PROGRESS.md.
If a node fights back (same failure 3 times), mark it `stuck: <why>`, note it in PROGRESS.md, move on.
New ideas found on the way: add them as nodes at the end of the right wave.

The bar for every node: **would a player who bought this game feel there is a whole system here?** Several
interacting rules, visible consequences, things that carry over, names and faces, the world reacting. Not a stub.
Placeholder text is fine (mark it PLACEHOLDER); placeholder systems are not.

---

> **NEXT LOOP (user 2026-12-12): the face-lift first, docs/FACELIFT.md steps F1-F9, before any more depth nodes.**

## Wave A: the fight has things to do (op types, enemies, tools)

| ID | needs | status | node |
|---|---|---|---|
| A1 | - | done | **Sabotage** (V6.1): outdoor generator for a radio mast compound and a transformer yard (fence, gate, hut, floodlights); the charge (E2's first recipe, or a stopgap supply) carried in a rig; plant takes seconds and a fighter; a fuse clock; their reaction squad arrives in waves from the road: hold the line, then leave. Town effects: mast down = no reinforcement waves and no regime broadcasts for N nights; transformer down = district dark (cameras off, patrols fewer, night trips easier). On the Targets app and the map. |
| A2 | - | done | **Their army**: an enemy roster with real differences: conscripts (many, bad), police (pistols, shotguns, cars), Bureau (good, never give up, flank), army squads (rifles, an LMG that suppresses, a grenadier, an NCO whose death breaks them). Squad-level enemy behaviour: an NCO gives orders, they bound, they throw grenades at cover you sit in too long. Who shows up depends on heat and district. |
| A3 | A2 | done | **Grenades, smoke and heavier guns**: frag (cover isn't safe forever), smoke (blocks sight both ways: cross open ground), LMG suppression on our side, a shotgun breach. Shouts/orders to use them. Thrown arcs you can see. |
| A4 | A1 | done | **Propaganda** (V6.2): camera carrier, "good shots" scored live (the flag down, the officer, the crowd), a mural/banner op where the painter works on a clock while you hold the street; Nod followers and district mood from the footage; the regime answers on the news (D1). |
| A5 | A2 | done | **Rescue** (V6.3): police post cells; the people taken in reprisals and your captured fighters are there BY NAME; hurt, slow, need leading out; they become recruits (B4) or come back to your crew. |
| A6 | A2, E2 | todo | **Convoy ambush** (V6.4): a road generator between districts; vehicles that drive (trucks, an escort car, an APC later); a stopper you built (mine, barricade, felled pole); they dismount into cover; the mark trigger fits here; a reinforcement clock; cargo by convoy (guns, supplies, prisoners, an officer). |
| A7 | A2, B4 | todo | **Defending a district for real** (V6.5): step into a counterattack: your crew + that district's militia (weaker AI that holds the nearest named fighter's line), positions you built there (sandbags, barricades, firing slits) that stay until it falls, waves from the front. Auto battle if you don't step in. |
| A8 | A2 | done | **Windows** (A8a): windows on outside walls (sill = low cover, glass that breaks loud, bars on police posts), the window man, windows on the plan sheet. docs/depth/A8.md. |
| A8b | A8 | todo | **Upper floors and stairs** (split from A8): stairs as a link between floors, rooms with a floor index, the walking grid per floor, the overview one floor at a time, the doctrine clears stairs (Operator clip notes in COMBAT_SLICE section 10); snipers upstairs at windows. |
| A9 | A3 | todo | **Hit feedback**: blood decals on hits and walls, simple ragdoll-style falls (canned poses blended), shell casings, dust, a stronger sound mix. (Parked idea from 2026-11-23.) |

## Wave B: your people are people (XCOM / Darkest Dungeon depth)

| ID | needs | status | node |
|---|---|---|---|
| B1 | - | todo | **Skills that grow by use**: shooting, moving, medicine, tech, nerve, leadership; each op's report shows who got better at what; skills feed the fight stats (aim, reload, turn speed, nerve, bleed-out care). Ranks with names (cell member, fighter, veteran, leader). |
| B2 | B1 | todo | **Stress and scars**: nerve that doesn't fully reset between ops (a stress level), breaking points (quirks gained: "jumpy at doors", "won't leave a buddy", "steady under fire"), rest and the bar bring it down; scars from wounds that change stats; a person can quit the movement. |
| B3 | B1 | todo | **Injuries and the memorial**: wounds take days to heal (the cot in the garage, the med bench speeds it, a doctor contact), a fighter can miss ops; the dead stay dead: a memorial wall in the garage with their face, name, ops, how they died; their buddy is shaken. |
| B4 | B1 | todo | **Recruits pipeline**: militia and walk-ins become named crew through an interview card (background, old job, why they joined, a trait); old jobs bring ideas/recipes; loyalty; spies among recruits (C1). |
| B5 | B2 | todo | **Bonds**: pairs who fight together build a bond (nerve and aim bonus near each other); a death breaks the survivor; rivalries from bad ops; small garage moments (two of them talking by the stash) that show the bond. |
| B6 | B1, D1 | todo | **Legends**: fighters earn names and titles from what they did (most kills at Kessel Road -> "the Kessel Wolf"), Nod spreads them, recruits come because of them, the regime puts a price on them. |

## Wave C: the regime fights back (the strategic opponent)

| ID | needs | status | node |
|---|---|---|---|
| C1 | - | todo | **Heat and the Bureau's investigation**: every op leaves clues (casings, a face on a camera, a captured fighter talking, a car seen); the Bureau builds a case board on YOU (you can see it through hacks); informers; the suspect pool narrows; levels with names and new tools at each level. |
| C2 | C1 | todo | **The regime moves every night**: on the town map they set checkpoints, curfews, raids on streets, executions in squares, new garrisons, propaganda posters; a nightly "REGIME MOVES" report at morning; they push the front back where you're thin. |
| C3 | C1, A2 | todo | **They come for the garage**: when the case is complete (or a spy talks) the garage is raided: an alarm, minutes to choose (fight at home with what you have, burn the evidence, run to a safe house); a home-defence fight on the garage map. |
| C4 | C2 | todo | **The learning enemy**: places you hit adapt (more guards at the door you used, cameras where you came in, locks changed); tactics you repeat get countered (they start bringing smoke against your line, flank more). |

## Wave D: the world talks (story and events)

| ID | needs | status | node |
|---|---|---|---|
| D1 | - | todo | **News and broadcasts**: a radio and TV in the garage, StateNet headlines and Nod posts that react to your ops (their lies vs what people saw), the regime's version of events, speeches; a daily paper on the morning card. |
| D2 | D1 | todo | **Town events with choices**: food lines, a strike, an arrest on your street, a neighbour asks for help, a soldier wants to defect, a market burns; each a card with 2-4 choices and consequences days later. 30+ events, generated variations. |
| D3 | D2 | todo | **Home: the reluctant parent** (STORY_PREMISE): the family in the house door station; the kid notices things; time with them vs the movement; what's at stake if the garage is raided; scenes marked PLACEHOLDER for the user to write. |
| D4 | C2, A7 | todo | **The arc and the finale**: Krall and the citadel; acts (cell -> movement -> uprising -> the storm); the 1000-man goal; the storm of the citadel as one huge multi-stage fight with everyone you've built (granite columns, tapestries, D-Day inside); endings by how you got there. |

## Wave E: making things (benches deep like the sewing table)

| ID | needs | status | node |
|---|---|---|---|
| E1 | - | todo | **Gunsmith revamp** (parked 2026-11-30, now go): a top-down bench like the sewing table: strip, clean, fit parts, tune; part quality shows in the fight (jams, accuracy, recoil); blueprints from raids; your own wacky builds (user: the craziest stuff comes from crafting). |
| E2 | - | todo | **The explosives bench**: charges, mines, the convoy stopper, smoke and frag grenades (A3), a risk minigame (a bad build can go off), materials from the refinery and depots. |
| E3 | E2 | todo | **Drones**: a recon drone (eyes over the fight before you go in) and an FPV you fly at a target (COMBAT_SLICE); built at the hacking bench; flown from the van. |
| E4 | E1 | todo | **Workshop progression**: tools and bench upgrades that unlock better crafts; the garage visibly fills up with gear as you grow. |

## Wave F: feel and the whole game end to end

| ID | needs | status | node |
|---|---|---|---|
| F1 | - | todo | **New game to first op**: a guided first week that teaches each system in the fiction (no tutorial popups: people tell you), so a new player can play the whole loop. |
| F2 | - | todo | **Sound**: generated or CC0 sounds for every gun, ambience per place (garage, street, rain), radio chatter, UI; a mix that feels expensive. (CC0 downloads need the user's OK: generate first.) |
| F3 | A1, B1, C1 | todo | **Balance by simulation**: a long campaign bot that plays 30 nights (jobs, crafting, ops, defence) and reports where it gets stuck, too easy or too hard; tune numbers from it. |
| F4 | F3 | todo | **Polish pass**: every screen checked by screenshot against docs/ART_BIBLE.md; fix what looks broken or debug-ish. |

## Done log
(the loop adds one line per finished node here)
- 2026-12-07 **A1 Sabotage**: generated mast compound + transformer yard (v2/sim/site_gen.gd, data/v2/sites.json), the
  sapper/fuse/radio/waves/pulling/blast in the fight (v2/combat/sabotage.gd), the mast silence and dark districts on
  the town (v2/sim/sabotage.gd), Hollin Mast + a substation per front district on the Targets app, plan sheet sketch,
  title button. Bots: bot_sabotage (x2), bot_sabotage_town. Design: docs/depth/A1.md.
- 2026-12-07 **A2 Their army**: forces + squads + roles in data/v2/army.json and v2/sim/army.gd (who shows up by district
  and heat, a squad billeted in hard targets, named officers who return a rank up), the NCO's orders, leaderless squads
  and the machine gun's blind fire (v2/combat/enemy_squads.gd, actor suppress_at), frag grenades with visible arcs and
  dodging (v2/combat/grenades.gd), sabotage waves as squads, the DOSSIER app, "THEIR SIDE" in the report, town
  counterattacks name the force. Title: "Kessel Road vs an army section". Bots: bot_army, bot_army_fight. Design: docs/depth/A2.md.
- 2026-12-07: A3 done: frags/smoke/SUPPRESS orders (overview FIRE section + shout wheel), auto-frag and fall-back smoke, smoke blocks sight both ways, our looted MG + belts, shotgun lock breach, their grenadier pops smoke (docs/depth/A3.md, tests/bot_kit.gd).
- 2026-12-12: A4 done: the town square op (poster, flag, mural, the camera and the reel of shots, the crowd), murals that stand for nights then get painted over, followers/mood/the regime's answer (docs/depth/A4.md, tests/bot_propaganda.gd). Also fixed the A3 review findings.
- 2026-12-12 A5 rescue done: reprisals and left-behind fighters are held BY NAME in a police post's cells for a few nights (then the citadel); free them in the fight, they follow you out; reviewed (7 fixes). docs/depth/A5.md, bot_rescue.
- 2026-12-12 A8a windows done (A8 split: A8b upper floors and stairs is its own node now); reviewed (4 fixes). bot_windows.
