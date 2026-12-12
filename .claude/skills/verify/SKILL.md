---
name: verify
description: Run every check on this Godot project (smoke run, script compile, gameplay bots) and report pass/fail counts. Use at the end of every session, after any code change, and inside loops.
---

# Verify

Run from the repo root:

```bash
tools/verify.sh            # everything (about 1-5 minutes; run it in the background)
tools/verify.sh --quick    # smoke + scripts only (about 1 minute)
```

Godot comes from `$GODOT`, else `/opt/godot/godot` (the long-reach cloud environment installs it there).
On the user's Windows PC use the console exe from CLAUDE.md as `GODOT`.

What it runs, in order:
1. **Import**: `$GODOT --headless --path . --import` (also makes `.gd.uid` files: commit them).
2. **Smoke**: `$GODOT --headless --path . --quit-after 120`; counts lines with `SCRIPT ERROR` or `Parse Error`.
3. **Scripts**: `--check-only --script` on every `.gd` in `v2/` and `tests/`.
4. **Bots** (`tests/bot_*.gd`, `--headless --fixed-fps 60`), each prints one `PASS` or `FAIL` line:
   - `bot_kessel_line.gd`: Kessel Road with a proper set-up; PASS = the deputy taken, nobody dead.
   - `bot_building.gd gen:office:123` and `gen:bar:77`: generated building raids; PASS = success.
   - `bot_sabotage.gd site:mast:5 night gate` and `site:transformer:9 shift back`: A1 sabotage sites; `site:mast:5 night gate light1`: the WITHDRAW card lights one leg (partial blast);
     PASS = enough charges went off and the team got out.
   - `bot_sabotage_town.gd`: A1's effects on the town (mast down, dark district, repair); rules only.
   - `bot_army.gd`: A2 their army rules (forces by district/heat, squads, stationed squads, officers who return); rules only.
   - `bot_army_fight.gd`: A2 Kessel Road against an army fire team (NCO, MG, grenadier, rifleman); PASS = suppress order, a grenade, the MG
     firing, their NCO down, the fight ends.
   - `bot_kit.gd`: A3 our kit; PASS = frag/smoke counted and spent, smoke blocks sight (not blasts) and clears, SMOKE/FRAG/SUPPRESS
     orders work, a locked door gets shot open by the shotgun.
   - `bot_propaganda.gd`: A4 the square; PASS = squares on the front, a reel grows Nod and the district, murals stand then get
     painted over, a save keeps it; in the fight the poster, flag and mural get done, the camera catches a shot, the team gets out.
   - `bot_rescue.gd`: A5 the cells; PASS = reprisals take named people into a police post, one of ours left behind is captured,
     nights count down to the citadel, freeing brings them back, a save keeps it; in the fight both prisoners get out.
   - `bot_windows.gd`: A8a windows; PASS = windows on outside walls only (not in doors), clean layouts, barred police windows;
     in a fight you see through above the sill, not through sill or lintel, glass breaks and the guards hear it.

**PASS means:** smoke 0 errors, every script compiles, every bot prints PASS. Exit code 0.

Report exactly the summary line, e.g. `VERIFY: smoke 0 errors, scripts 124/124, bots 3/3`, plus the names of
anything that failed. Bots never touch the user's saves (they point SaveStore.dir and Settings.path at
`user://bot_*` first); any new bot must do the same.

What this can't check: fun, feel, looks, sound. Say so; only the user playing judges those.
Adding a bot: copy one in `tests/`, print `PASS <name>: ...` or `FAIL <name>: ...`, add it to the BOTS list in
`tools/verify.sh`.
