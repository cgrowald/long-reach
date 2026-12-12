# Progress

The one place for "what is done, what is next". The design story lives in docs/ROADMAP.md ("START HERE") and
docs/M4_VARIETY.md; this file is the short working list. Update it at the end of every session.

**Goal now:** NEXT LOOP = the face-lift (docs/FACELIFT.md, F1-F9: one diorama look, fights in plan-then-watch beats). Before that: work docs/DEPTH_PLAN.md node by node (the depth loop, user 2026-12-07: go wild). A1-A5 and A8a (windows) done; next A8b upper floors or A9 hit feedback, or wave B (B1 skills); A6/A7 wait on E2/B4.
**Last verify:** 2026-12-12 after A8a windows: smoke 0 errors, scripts 144/144, bots 13/13.

## Tasks
| Task | Status | Check |
|---|---|---|
| V6.0 the setup and the line (wedges, gaps, pairs, nerve, hold fire, plan pause) | done 2026-12-01 | bot_kessel_line |
| Loop setup (tests/, tools/verify.sh, verify skill, reviewer + tester agents, long-reach environment) | done 2026-12-07 | verify |
| A1 (V6.1) sabotage: generated mast compound + transformer yard | done 2026-12-07 | bot_sabotage |
| A1 plant + fuse + radio + waves + pulling + blast (door charges from the stash; the bench recipe is E2) | done 2026-12-07 | bot_sabotage |
| A1 effects on the town (mast down, dark districts, repair) | done 2026-12-07 | bot_sabotage_town |
| A2 their army: forces, squads, NCO orders, grenades, MG, officers who return, DOSSIER | done 2026-12-07 | bot_army, bot_army_fight |
| A3 grenades, smoke, heavier guns (ours): frag/smoke/SUPPRESS orders, smoke blocks sight, looted MG, shotgun lock | done 2026-12-07 (reviewed 12-12) | bot_kit |
| A4 propaganda: the square (poster, flag, mural), the camera and the reel, the crowd, murals that stand, the regime answers | done 2026-12-12 | bot_propaganda |
| A5 rescue: named prisoners in police cells, the night clock, freeing and leading them out, our captured fighters | done 2026-12-12 (reviewed) | bot_rescue |
| A8a windows: on outside walls, sill cover, glass that breaks loud, barred police windows, the window man, the plan sheet | done 2026-12-12 (reviewed) | bot_windows |
| User playtest of V6.0 + V6.1 | waiting | the user |
| V6.2 propaganda, V6.3 rescue, V6.4 convoy ambush, V6.5 defending a district | later | |

## Verify history
| Date | Smoke errors | Scripts | Bots |
|---|---|---|---|
| 2026-12-07 | 0 | 123/123 | 3/3 |
| 2026-12-07 (A1 + review fixes) | 0 | 128/128 | 7/7 |
| 2026-12-07 (A2 their army) | 0 | 134/134 | 9/9 |
| 2026-12-12 (A5 rescue) | 0 | 143/143 | 12/12 |
| 2026-12-12 (A8a windows) | 0 | 144/144 | 13/13 |

## Notes
- Wedges don't follow a fighter who moves to new cover (same direction kept).
- The mark trigger only matters once things drive through (the convoy, V6.4).
- Enemy nerve is per force now (A2: data/v2/army.json forces morale / break_at / surrender).
- A1: the sabotage bots win easily with a good set-up (0 dead); real difficulty tuning is F3. Since A2 the
  waves are real squads (police patrol, army section with MG + grenadier, Bureau team).
- A1: the Hollin Mast sits in Hill Steps, so it's only reachable once the front gets there; the home substation
  is reachable from day 1. Title > "Combat: sabotage" tries either site any time.

- A2: an army section at a roadblock is deadly for 4 (a coin-flip wipe; bot_army_fight uses a 4-man fire team). Early districts send
  police and conscripts; F3 tunes it.
- A2: the Dossier app is on the dock; officers appear after your first fight against a squad with an NCO.

## Blockers (need the user)
- None right now. V6.2+ need no new questions (answered 2026-11-30); new ideas go to the ROADMAP parking lot.
