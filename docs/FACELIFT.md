# The face-lift (the next loop)

User 2026-12-12: "our next loop will be a massive face lift, please just make it look nice to me, remove too
many fragmented art types and directions the game switches at ... a bit sharper but also a completely different
gameplay method than what we have now, I don't want it to be confusing ... you figure it out."

Claude's calls below, for the user to tweak after. The depth (docs/DEPTH_PLAN.md, the sim in v2/sim) stays:
the face-lift changes how it LOOKS and how you PLAY it, not the rules underneath.

## 1. What's wrong now: seven looks, five ways to play

| Screen | Look today | How you play it |
|---|---|---|
| Garage | first-person 3D, low-res pixel filter, amber bulbs | walk WASD, E to use |
| Benches (sew, hack, gunsmith) | top-down 3D tables, hands | drag things, minigames |
| PC (HEARTH OS) | flat 2D desktop, petrol/ivory/copper | mouse, windows, apps |
| Town map | Paper Mario cut-out, WASD | walk a token around |
| Plan sheet | pencil on paper | click cards |
| Fight | low-res 3D overview + helmet cams + CCTV + feed wall + shout wheel + right-click menu | real time with pause, orders |
| Reports / ledger / morning card | dark panels, several styles | read, click |

Every move between them changes the camera, the resolution, the palette, the controls and what a click means.
That is the "fragmented" feeling. The fight is the worst: four camera types and three ways to give an order.

## 2. One look: THE DIORAMA

Everything in the game is a small, sharp, lit model seen from the same angled camera, like a tabletop:
- **One camera language.** A three-quarter overhead camera (about 50 degrees down), orbit with Q/E, zoom with
  the wheel. The garage, the town, every fight: the same camera, the same controls. No first person, no
  helmet cams as a main view, no separate overview.
- **Sharp, not pixelated.** Drop the low-res pixel filter (v2/ui/pixel_view.gd renders the world at full
  resolution), drop the CRT and grime shaders. Clean flat-shaded low-poly models, crisp outlines (one
  outline shader on everything that matters: your people, enemies, things you can use), soft shadows,
  one warm key light per scene. Think "Into the Breach and Door Kickers 2 grew up in Eastern Europe".
- **One palette.** Night petrol (#1E2A2E) for the dark, ivory (#E8E0CC) for paper and text, copper (#C27A3E)
  for ours and for anything you can click, signal red (#C8372D) for them and danger, a muted green only for
  "done". Nothing else is saturated. Every screen uses these five.
- **One UI language.** Ivory paper cards with a thin copper rule, DejaVu Sans Mono (the one font), never a
  dark-panel-with-amber-text screen again. The plan sheet's paper look wins and spreads: reports, the
  ledger, the morning card, the dossier, the Targets list all become paper cards on the table.
- **The PC stays 2D** (it's a screen in the fiction) but sits inside the diorama: you click the desk, the
  camera eases to the monitor, the OS fills the screen in the same five colours.
- **Helmet cams and CCTV become picture-in-picture only**: a small card that pops up when something
  happens (a door breached, a man down), then goes away. Never a place you have to look.

## 3. One way to play: PLAN, THEN WATCH (beats)

The new gameplay method for every fight, and it is the whole control scheme:
1. **Plan.** Time is frozen. Click one of your people (or 1-4), click where they go. Their path draws as a
   copper line. Click a door on their path: OPEN / KICK / CHARGE / FLASH as four big buttons by the door.
   Click an enemy you know about: that's who they watch. Shift-click adds a step. That's all.
2. **GO** (Space). The world runs for one beat: **4 seconds**. Everyone moves and shoots on their own
   (the squad AI we already have does the aiming, the cover, the nerve).
3. **The beat ends, time freezes again**, with a one-line summary pinned over each person ("Ada: hit, arm",
   "Ivo: in the office, two down"). Plan the next beat. Repeat.

Why this: it is never confusing (nothing happens while you think), it is sharper than real time with an
optional pause (every decision is visible), it keeps "watch and decide" (you watch each beat play out), and
it works the same for every op type we built: sabotage (beats until the fuse), the square (beats while the
wall gets painted), rescue (beats to the cells and out). Frozen Synapse and Door Kickers 2's plan mode are the
references; ours is simpler: one beat length, no timeline editor.

What goes: the shout wheel (its orders become the door buttons and a small bar of four: HOLD, FALL BACK,
FRAG, SMOKE), the feed wall, the right-click menu, the paper-plan toggle, real-time-with-pause.

The garage and town follow the same rule: click a thing, a paper card opens with its choices. No walking.
The garage is a diorama you orbit; click a bench, the camera eases in; click the roller door, the town map
(the same diorama camera, the town as a model) opens.

## 4. The order of the next loop (each step playable, screenshots each step)

| Step | What | Done when |
|---|---|---|
| F1 | The look core: one palette file (v2/ui/pal.gd rewritten to the five colours), the outline shader, full-res world (no pixel filter), the paper card widget everything will use | a test scene shows a model with outline + a paper card |
| F2 | The diorama camera (orbit, zoom, ease to a target) as one script used everywhere | the garage and a fight both use it |
| F3 | The fight in beats: freeze/plan/GO/freeze, path lines, door buttons, the four-button bar, beat summaries; the old real-time controls removed | bot_building and bot_rescue pass driving beats |
| F4 | Fight screen rebuilt around it: one big diorama view, a slim roster strip, picture-in-picture cams on events, the report as a paper card | screenshot looks like one game |
| F5 | The garage as a diorama: no first person, click stations, paper cards; the boards as cards on the wall | every station opens |
| F6 | The town map as a diorama model, click districts and targets, paper cards | the Targets app and the map agree |
| F7 | The PC eased into from the desk, OS recoloured to the palette | boots, every app opens |
| F8 | Every report, ledger, morning card, dossier, plan sheet as paper cards in one style | one UI language end to end |
| F9 | Sound pass to match (one room tone per place, crisp UI clicks) and a light pass (one key light, warm) | the user plays |

Old screens are deleted as each replacement lands (the user's rule from 2026-11-20); the bots keep the rules
honest the whole way.

## 5. Open for the user to tweak
- The beat length (4 s), the camera angle, the five colours, whether the town keeps a walking token.
- Whether helmet cams survive at all.
