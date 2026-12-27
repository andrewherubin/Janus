# WW1 Core Gameplay, Mission Structure, Era Pivot & Content/Architecture Plan

**Status:** Design spike / recommendation. Nothing in this document is shipped
gameplay; only the pacing prototype (`tools/spikes/ww1_sector_prototype.py`)
exists on this spike branch. Not merged, not promoted to `CURRENT_STATE.md`.
**Branch:** `spike/ww1-gameplay` (based on `main` `9d120a9`)
**Date:** 2026-12-27

---

## 0. TL;DR recommendation

1. **Pivot the first era to WW1, Western Front, September 1916, British/Imperial
   Ancre sector on the Somme.** Reframe Janus as a small contracted specialist
   "special duties company" seconded to a divisional staff, not an
   interdimensional outfit. Keep the name, the roster, and the contract loop.
2. **Scrap the WW2 map/POI set, the 7-objective sightseeing chain, the allied
   forward camp, the post-mission optional defense, and the 60-combatant ambient
   battlefield as mission content.** They are 30% combat and 70% transit/set
   dressing, authored around Normandy landmarks rather than around a tactical
   problem.
3. **Replace them with one trench sector pocket (~320 m frontage x 420 m
   depth), a modular trench kit, and a host-authoritative sector phase clock**
   (creeping barrage, wire gaps, trench-node clearing, counterattack waves,
   relief handover). A mission is 10-15 minutes of close, bounded trench
   fighting, not a walk between distant POIs.
4. **Keep the engineering spine unchanged:** permadeath, no regeneration,
   host-authoritative co-op, friendly fire disabled, local saves, $0 recurring
   cost, deterministic Python rules + GDScript runtime parity, data-driven
   objectives, contract offering, progression math, local save/journal,
   loading/results/settings profile flow, and the projectile-ballistics combat
   model.
5. **The biggest risk is not the era pivot, it is the art pipeline.** Changing
   the era will not fix bad-looking assets by itself. The first work must be a
   short look-dev gate: one believable trench bay, one British and one German
   1916 soldier silhouette, and two 1916 rifles rendered at 1080p in Forward+.
   If that fails, stop and fix the art direction/pipeline before touching
   content architecture.

Prototype pacing result (`tools/spikes/ww1_sector_prototype.py`): a disciplined
squad that stays behind the barrage finishes the flagship assault in
**10:42** (11-14 min with human error/co-op friction); rushing ahead of the
barrage *loses* time (11:14) and adds casualties because the MG08 stays active.

---

## 1. Blunt diagnosis: why the current WW2 slice feels off

### 1.1 What the current game actually asks the player to do

The facts in the repo on `9d120a9`:

- **One 2 km x 2 km shared map** (`wwii_shared_front`, `game/data/maps.json`,
  68 KB) with four 390-400 m radius POIs (town square, battery ridge, rail
  yard, causeway/farm), 41 enterable buildings, 56 authored landmarks, 667
  static env colliders, 8,562-8,946 MultiMesh instances, 67 roads, 47 fields,
  52 craters, six hamlets. Mission ready is ~7.6-10.8 s cold.
- **Four missions, each a 7-entry objective chain** (`game/data/missions.json`):
  5 required tactical objectives + 1 optional side errand + `extract`.
  Objective kinds are 90% reskinned "clear the 2-4 local defenders, then hold E
  for 1.5-3 s": `clear`, `recon`, `secure`, `destroy`, `retrieve`, `capture`,
  `defend` (8 s stay-in-circle), optional, extract.
- **A 22 m allied forward camp with a 32 m enemy-free safe radius** at one edge
  of the site. From the 6 spawn points, the first objective is 65-147 m away
  (straight line) and objectives 1-6 sit 144-345 m from spawn, spread across
  the site. A mission is a ~600-900 m tour with 2-4 enemy skirmishes at each
  stop, then a 12-defender final capture, then optional 3-wave defense at the
  final point.
- **An ambient "living battlefield"** (`BattlefieldRules`, 5 hotspots,
  20 squads, 60 combatants) that visibly fights on its own but is explicitly
  outside `_enemies`: it cannot damage the player, cannot be targeted, and does
  not count for objectives.
- **The content is 1940s US/German Normandy**: M1 Garand, M1919A4, M1918
  Enfield, 12-gauge shotgun, .45 1911; German soldier/sergeant/MG gunner;
  Sainte-Mere-Eglise/Pointe du Hoc/Vire/La Fiere pins on a hardcoded Cotentin
  map; "interdimensional mercenary company pulling operators from their eras
  into occupied Normandy, 1944".
- **`game/src/ui/mission.gd` is a 719 KB, ~15.9k-line monolith** containing
  `_build_site_village`, `_build_site_strongpoint`, `_build_site_depot`,
  `_build_site_farmstead`, the camp builder, bocage/rural density, rail yard,
  marsh, custom terrain/patch/road builders, plus combat/network/objective
  logic.
- **The character art is not WW1 and barely reads as WW2**: the seven CC0 GLBs
  in `game/assets/characters/` are `mechanic`, `female_mechanic`, `fisherman`,
  `female_pilot`, `jungle_explorer`, `modern_soldier`, `female_soldier`;
  uniforms are palette tints over these bodies. The 54 generated OBJ models are
  low-poly procedural geometry with 1940s weapons/vehicles.

### 1.2 Why it feels wrong for a WW1 squad game (and already feels wrong now)

1. **It is a sightseeing chain, not a tactical problem.** Spreading six
   objective stops over a 390-400 m site exists to justify four large landmark
   POIs. The player spends most of the time running between set pieces; each
   fight is a small isolated squad around a prop, not a continuous battle for a
   position. A 10-15 minute mission should not need 6 stops and 600-900 m of
   walking.
2. **The safe camp breaks the fiction.** A tent camp with a jeep, mortar pit,
   radio mast and 32 m of guaranteed immunity is a WW2/US forward operating
   base trope. It is also where 30-60 seconds of dead time begins every
   mission. WW1 starts on the fire step, in a dugout, or at the assembly bay
   with the barrage already scheduled.
3. **The optional defense is backwards.** The most WW1-feeling mechanic in the
   codebase (hold the position against 3 counterattack waves) is bolted on
   *after* the mission is already complete, for +25% XP. In a trench game,
   holding a bay/junction against the counterattack *is* the mission, and
   withdrawal/relief is the ending.
4. **The 7-point checklist is era-agnostic filler.** `recon`, `retrieve`,
   `secure`, `destroy` props swapped in sequence could be dropped into any
   era. It does not model trench warfare: front line, traverses, saps, fire
   bays, wire, barrage lift, bombing raids, relief.
5. **The ambient 60-combatant battle is expensive scenery.** It adds a
   deterministic sim, net snapshot, LOD runtime and 25k-line-ish builder
   surface, but is invisible to gameplay rules. The same budget spent on
   trench geometry, enemy fire arcs, and authored sector events buys far more
   player-facing tension.
6. **The WW2 skin is unsupported by the art.** M1 Garands, 1944 Normandy
   buildings and 1940s civilian GLBs make "WWII" read as generic low-poly
   military-ish shooter. WW1 is actually a *better* art target: restricted
   palette (khaki, field grey, chalky mud, timber, rusted wire), strong
   silhouettes (Brodie, Stahlhelm, SMLE/Gewehr 98, Lewis/MG08), and reusable
   modular environments (trench pieces) instead of 4 bespoke rural/urban POIs.
   But that only works if the models/materials themselves are good.

### 1.3 Keep / adapt / scrap

| Disposition | What | Notes |
|---|---|---|
| **Keep unchanged** | Invariants: permadeath, no regen, host-authoritative, FF disabled, local saves, $0 recurring | Core identity of the game; none of the pivot touches these. |
| **Keep unchanged** | Deterministic pure-Python core architecture + GDScript runtime parity + coverage gate | `core/`, `content/` loaders, `platform_services/`, `net/` session state machine, harness, local save/journal, Player XP/roster/mission reward math, idempotent reward guard. |
| **Keep unchanged** | Contract offering state machine (2-3 hidden options, lock-in), roster cap 3, 1/15 rare baseline, recruit 3-pick-1 UI, results/settings/profile/loading flows | Rename copy only ("Orders"/"Section" preferable, optional). |
| **Keep core, retune** | Combat runtime: projectile ballistics (no hitscan), ADS sights, spread/recoil, ammo/reload, hit zones, downed/bleed-out, Support-only revive, enemy perception/fireteam AI, deterministic telegraph/fairness | Add bolt-action cadence, melee/bayonet, throwables, wire/dugout interaction; retune ranges/lethality for 20-120 m trench fights instead of 50-300 m field fights. |
| **Keep structure, rewrite content** | `eras.json`, `weapons.json`, `enemies.json`, `maps.json`, `missions.json`; mission objective machinery (`MissionManager`, `ObjectiveData`, host gates, snapshot) | Replace all WW2 records with WW1; archive old records outside the loaded data dir. Add trench-sector map schema and 2 new objective/interaction kinds. |
| **Keep UI shell, replace map/copy/roles** | Tabbed Command Post, platform bays, loading, results, onboarding, settings, profile | Replace Cotentin `TacticalMap` drawing and `StrategicMapRules` with a trench sector map; update `StoryCopy`, boot tags, hub labels, era chips, role names/kits/icons, onboarding steps. |
| **Adapt heavily** | `mission.gd` | Do **not** grow the 719 KB monolith. Build a new lean trench mission runtime reusing its combat/player/enemy/net pieces, or extract shared helpers first. Camp builder, site builders, rural/bocage/rail/marsh builders are dead weight. |
| **Scrap / archive** | WW2 map/sites/landmarks/camp, 7-objective sightseeing chains, optional post-mission defense, 60-combatant ambient battlefield as mission content, WW2 weapons/enemies/classes/origins copy, interdimensional narrative, 1940s character GLBs as "WW1 uniforms", 1940s weapon models/audio | Archive data under `game/data/archive/wwii/`; keep git history; remove from active loaders/UI/tests. |

### 1.4 The uncomfortable truth about the art

The user said maps and character models "just look bad". The era pivot helps
the *design* but does not automatically fix *visual quality*:

- **Scrap the seven CC0 human GLBs as WW1 characters.** They are modern/1940s
  civilians/pilots/soldiers; tinting khaki will not turn a fisherman or
  `modern_soldier` into a 1916 Tommy. Reuse their 24-bone skeleton and
  rig/animation pipeline only if a new soldier mesh can target the same bones;
  otherwise source/build purpose-made WW1 bodies.
- **Don't generate another 54 boxy OBJ props.** Trench warfare needs fewer,
  better hero-kit pieces: trench walls/revetments, fire steps, duckboards,
  sandbags, ladder, wire pickets, corrugated dugout entrance, a handful of
  craters, one shattered tree, one ruined farm wall. A modular kit of
  ~25-35 pieces gives more visual coherence than 56 landmarks.
- **Lock one grounded style target before content**: realistic proportions,
  muted PBR materials (chalky mud, wet timber, oxidized iron, khaki wool,
  field-grey cloth), overcast/misty lighting + flares, no flat color-block
  soldiers, no modern haircut/skin patterns, readable silhouettes at 5-100 m.
- **Cheap wins to keep**: existing terrain/ground/patch/weather shaders,
  fog/sky systems, PBR texture generator recipes, audio backend (pools/buses/
  settings), UI theme/glyphs, rigging/IK math.

---

## 2. Recommended WW1 fantasy and setting

### 2.1 The pitch

**September 1916, the Ancre sector of the Somme, Western Front.** You are the
section commander of **No. 9 (Janus) Special Duties Section**, a small
contracted specialist outfit attached to a British Fourth Army divisional
staff. The company is a private "special duties company" in the Edwardian
commercial sense. Divisional HQ hands Janus dirty, small, immediate jobs that
a rifle company cannot be spared for: a bombing raid on a strongpoint, a
night cutting-out party, holding a fire bay through a counterattack, bringing
in a cut-off listening post, or going over the top behind a creeping barrage
to seize a trench junction before the counterattack forms up.

- **Faction:** British/Imperial Western Entente (English, Scottish, Welsh,
  Irish, Canadian, Newfoundland, Australian, New Zealand volunteers and
  pre-war regulars); enemy German infantry. Use British trench naming
  conventions and dry understatement.
- **Why keep "Janus" as a contracted company rather than a regular battalion?**
  It preserves the existing game's core loop without a multiverse gimmick:
  you run a named roster of individuals (up to 3 regulars), casualties are
  permanent and replaced from the next draft, and between deployments the
  Command Post offers a choice of small "orders/attachments" with hidden
  difficulty and reward. It also explains why 1-7 players are a small
  specialist section doing varied 10-15 minute jobs instead of a full
  battalion in a linear campaign. "Company" fits 1916 commercial language
  ("a firm of military contractors"); drop "interdimensional".
- **Drop:** elite operators pulled from their eras, "WWII Normandy", "1944",
  "extract" jargon where a period word fits, American weapons/vehicles, modern
  nicknames ("Reaper", "Viper", "Nitro").
- **Keep the name and voice:** Janus Company, operations-table framing, plain
  short copy, no quippy heroics, no arcade killstreak language. Failure is
  ordinary; relief is the happy ending.

### 2.2 Era authenticity constraints (binding for content review)

| Area | 1916 constraint | Avoid |
|---|---|---|
| Uniforms | Khaki wool tunic, webbing, puttees or ammo boots, Brodie helmet (introduced 1916) or soft cap; German field-grey tunic, Stahlhelm, leather boots, belts/Y-straps. Officers: cuff rank, Sam Browne, pistol. | WW2 helmets/M1s, modern plate carriers, camouflage patterns, bright clean hero outfits, Vietnam/modern gear. |
| Weapons | Short Magazine Lee-Enfield (SMLE) Mk III (10-rd), scoped SMLE for sniper, Webley Mk VI revolver, Lewis Mk I light machine gun (47-rd pan), Mills No. 5 bomb, smoke bombs, bayonet/trench club; wire cutters, demolition charge. German: Gewehr 98, MG08 on sled/tripod, Luger P08, Minenwerfer, stick grenades (Stielhandgranate). | Automatic rifles (BAR, M1), SMGs, assault rifles, shotguns (not British 1916 issue), rocket launchers, modern optics, red-dot sights, sci-fi. |
| Communications | Runner, field telephone (lateral/behind lines), signal lamps, flares/rockets, whistles, artillery liaison via brigade telephone. | Handheld radios, headsets with voice chat fluff, GPS, night vision. |
| Medical | Stretcher-bearers, field dressing, regimental aid post/dugout; no plasma/morphine heroics. | Medkits that heal to full, defibrillators, stimulants. |
| Gas / weather | Chlorine/phosgene threat in 1916; gas alarm (gong/whistle), gas helmets (PH helmet/box respirator). Rain, mud, chalk, cold dawn/dusk, fog, flares at night. | Tanks in September 1916 (first use is 15 Sept 1916, keep out of slice), aircraft dogfights, flamethrowers (edge; post-slice), gas clouds as a cheap DoT gimmick. |
| Language | Section, fire step, parados, traverse, sap, listening post, dugout, No Man's Land, "over the top", stand-to, zero hour, relief, dressing station, "Hun/Fritz" sparingly and period-appropriate; enemy labels as "German infantry", "MG crew". | "Extract" as modern tactical slang, "contracts" if it feels corporate in-mission (fine on the command screen as "Orders"), modern profanity, memes, interdimensional references. |
| Tone | Grounded, lethal, understated, dark humour in the ranks; small unit cohesion; no power fantasy. | Superhero mercs, killstreaks, weapon skins, zombie/occult/sci-fi twists, "legendary" loot. |

---

## 3. Core loop, roles, and mission/sector design

### 3.1 The loop

**Command Post (between missions, 1-3 min):** BOOT → Command Post: Section
roster / Orders (trench sector map with 2-3 orders) / Kit (role weapon &
single choice) → Lock in → Loading → **Trench mission (10-15 min)** → Results
(survivors, casualties, objective notes, XP/promotion, replacement draft
prompt) → Command Post.

The six existing tabs can stay for the slice to limit UI churn, relabelled:
DEPLOY → SECTION, MERCENARIES → SECTION FILES, RECRUIT → DRAFT, CONTRACTS →
ORDERS, ARMORY → KIT, MULTIPLAYER unchanged. If a slimmer shell is wanted
later, merge DEPLOY/ORDERS/KIT into one board.

### 3.2 Design pillars for trench gameplay

1. **Combat time per metre, not metres per objective.** Playable pocket is
   ~320 m wide x 420 m deep. Objectives are 5-8 m trench nodes, 20-80 m apart,
   not 100-300 m apart. Target: first contact within 60-110 s; ≥60% of mission
   time in/around active fighting; extract/relief within 60-90 s of final
   objective.
2. **The barrage is a clock you live inside.** A creeping barrage line
   advances ahead of the players. Staying close to it suppresses German MGs
   and shelters the crossing; rushing past it gets the section pinned and
   costs more time/casualties than waiting. No invisible timers: whistles,
   shell bursts, dust, and a field-telephone message carry it.
3. **No Man's Land is an information gap, not a walking simulator.** Flares
   periodically expose silhouettes; craters are real crouch/stand cover and
   routes; wire belts have one shell-cut gap and one intact gap requiring a
   Bomber; the MG08's fixed arc defines the lethal lane. Crossing takes ~90 s
   and is the most memorable 90 s of the mission.
4. **Trench networks are corridors with loops and fatal funnels.** Traverses
   block line of sight every 6-8 m; fire bays give firing steps; communication
   trenches loop behind; saps give flanking entries and counterattack lanes.
   Fighting is 5-30 m, grenade range, enfilade MG arcs, and flanking through
   the next traverse.
5. **Role verbs, not stat sticks.** Each role is the best/only way to do one
   thing (cut wire/bomb dugouts, overwatch/spot MG, revive/call reports,
   assault/suppress). A solo player can finish with any role (slower/riskier),
   but a mixed section feels qualitatively stronger.
6. **Relief, not extraction tourism.** The mission ends where the job
   resolves: relief party arrives at the captured junction (assault/defense),
   report at the sap head to own lines (raid), or wounded handed to the aid
   post (rescue). No 150 m jog to a glowing extraction pad.

### 3.3 Mission types (6)

| # | Type | Length | Start → End | Core verbs | Reuses | Priority |
|---|---|---|---|---|---|---|
| 1 | **Over the Top** (set-piece assault) | 12-15 min | Assembly bay in own front trench → creeping barrage → NML/wire → clear German front trench bays + bomb dugout + take junction → repel 3-wave counterattack → relief handover at junction | cross NML behind barrage, cut wire, clear bays, bomb dugout, suppress MG, hold junction | `clear`, `destroy`, `defend` waves, `extract` (as relief report) + new phase clock/wire/barrage | **Slice flagship** |
| 2 | **Stand-to** (trench defense) | 11-14 min | Own fire bay at dawn → wire-cutting patrol → bombing attack → lull (gas alarm/resupply) → main assault from 2 saps → repelled, relief arrives | hold fire bays/traverses, cut down patrols, bomb incoming bombers, use fire steps | existing defense wave machinery promoted to main mission + saps/wire state | **Slice second mission** (same pocket, flipped sides) |
| 3 | **Cutting-Out Party** (night trench raid) | 8-11 min | Own sap head at night → crater path/sap through NML avoiding flares and sentries → quietly clear sentries/listening post → bomb dugout → retrieve maps/prisoner → withdraw to sap head before alert counter-party | stealth, melee, sniper overwatch, bomb dugout, retrieve, timed withdrawal | enemy discovery AI, `destroy`, `retrieve`, `extract` | Post-slice (high reuse, adds stealth/flare) |
| 4 | **Down the Communication Trench** (strongpoint bombing raid) | 10-13 min | German sap mouth/crater → fight down a linear communication trench with one flank loop → destroy Minenwerfer/MG nest → optional dugout cache → withdraw through support trench | trench corridor fighting, flanking loop, demolition, wire/trench blocks | `clear`, `destroy`, optional `retrieve`, `extract` | Post-slice (reuses kit, no NML barrage) |
| 5 | **Bring Them In** (relief/rescue) | 11-14 min | Own line → reach cut-off listening post in NML → hold off counter-patrol while treating wounded → escort 2-3 slow wounded NPCs back to own aid post | defend, escort slow NPCs, revive, carry/stretcher choice | `defend` waves, escort/retrieve, `extract` | Post-slice (needs simple ally NPC follow) |
| 6 | **Eyes on Juniper** (observation/wire-cutting) | 9-12 min | Own front at night → occupy crater OP in NML → cut 2-3 wire lanes for tomorrow's assault → spot barrage target via telephone/flare → hold against counter-patrol → report and withdraw | recon/signal, wire cutting, Sniper spotting, Signaller call | `recon`, `cut_wire` (new kind), `defend` | Post-slice / variant of 3 |

All six play on the **same trench sector module** with different entry points,
objective node subsets, time of day, and one of 2-3 wire/crater layouts. Only
type 1 and 2 are in the vertical slice.

### 3.4 Flagship mission minute-by-minute: "Juniper Trench"

Setting: Ancre sector, dawn mist, September 1916. Section of 4-7. Map anchors:
own front trench (fire bays/ladders), 180 m of NML with crater chains and two
wire gaps (north shell-cut, south intact), German front trench "Juniper Trench",
dugout "Juniper Dugout", junction strongpoint "Juniper Keep" with MG08, support
trench "Juniper Support" with two communication trenches leading back to the
junction.

| Time | Beat | What happens | Systems / data |
|---|---|---|---|
| 0:00-0:50 | **Assembly bay, stand-to** | Section starts in a 6 m assembly traverse behind own fire step (no 32 m safe camp; enemies are unaware until zero hour). 20 s briefing card (barrage schedule, objectives), telephone rings: "Zero in one minute." | Spawn nodes; no safe radius needed because no enemy has LOS/aggro across NML until barrage opens; host phase clock starts `assembly`. |
| 0:50-3:05 | **Zero hour: over the top** | Whistle; own shell barrage opens along German front trench. Players climb 2 ladders into NML. Creeping barrage line starts 25 m ahead and moves ~1.05 m/s (63 m/min) toward the German line (180 m). Stay within ~15-25 m behind it: German front-line garrison is pinned/suppressed (no aimed fire except blind MG bursts), flares every ~12-18 s reveal anyone standing in the open. First enemy contact: a 3-4 man listening post in a forward crater/sap around the 130-150 m mark. | Host `phase_clock` authoritative phases `assembly -> barrage -> breach`; barrage line exported in snapshots; `flare` timer/lights; wire gaps 2 (north shell-cut = 0 s, south intact = Bomber cut 8-10 s). |
| 3:05-4:10 | **Breach and enter** | Barrage lifts off the front trench onto Juniper Support. Section crosses the wire belt at north crater gap (or Bomber cuts south gap) and drops into Juniper Trench via a crater breach/ladder. First bay has 2-3 defenders; a traverse leads to the dugout stairs. | Objective node 1 `clear: juniper_bay_1` (5-7 m zone, 2-3 defenders); wire-cut interaction; crater breach entry. |
| 4:10-6:40 | **Trench fight** | Bay-by-bay fight along ~70 m of fire trench: bomb **Juniper Dugout** (plant charge at stair mouth, 2-3 s fuse, stand clear; 1-2 occupants; optional intel case inside), clear traverse, clear second fire bay, then assault **Juniper Keep** (junction strongpoint: MG08 enfilade + 5-6 defenders incl. NCO; approach via fire trench under grenade/rifle fire or flank through a communication trench loop). Enemies fall back to the next traverse, not to a 46 m open-field leash. | Node 2 `destroy: juniper_dugout`; node 3 `clear: juniper_traverse`; node 4 `clear: juniper_bay_2`; node 5 `capture: juniper_keep` (cleared + 12 s consolidate or Signaller telephone report). Optional `retrieve: dugout intel`. |
| 6:40-7:10 | **Consolidate** | Signaller cranks field telephone / report at the junction: "Juniper held, counterattack forming up in support trench." Host starts 24 s warning. Players can loot bombs from the dugout/strongpoint (resupply) and set up on the two communication-trench entrances. | `consolidate_report` / hold interaction; optional resupply crate. |
| 7:10-10:20 | **Counterattack** | 3 bounded waves (4, 6, 4) emerge from two communication trenches and the south crater route; squad AI uses bounding overwatch, bombers and a German NCO; each wave takes 35-50 s to repel with trenches/traverses as cover. No respawns; dead stay dead. | Reuse host defense waves (data-driven lanes swapped from open field to trench entrance nodes); `defend` phase snapshot. |
| 10:20-10:50 | **Relief handover** | A friendly relief party (visual NPCs) files in through the communication trench; hold E at the junction 2 s ("Report to relief officer"). Mission ends; results screen. Surviving players extract (handover is the `extract` objective at the junction, not a distant pad); dead mercs are permanently lost. | Final `extract` objective bound to junction relief node. |

Prototype check (`tools/spikes/ww1_sector_prototype.py`): disciplined play
finishes at **10:42**; rushing ahead of the barrage reaches the wire ~40 s
early, is pinned by MG08 for 40 s, cuts wire under fire (risk 3 vs 0) and
finishes *later* at **11:14**. Human/co-op variance puts typical sessions at
11-14 min, matching the 10-15 min target.

**"Stand-to" defense variant (same pocket, flipped roles):** starts on the
British fire step; 0:00-1:00 stand-to; 1:00-4:00 a 4-man German patrol probes
the north sap and cuts wire (players can push out to the sap head to stop it,
or wait); 4:00-7:00 a 6-8 man bombing attack with a short mortar/artillery
suppression (shelter in the bay/dugout, then man the fire step); 7:00-8:30
lull for resupply/gas-alarm check; 8:30-11:30 main assault (10-12 from both
saps + crater route, including an MG team setting up enfilade); final relief
arrives ~11:30-13:30. Reuses the same trench nodes, wire gaps, wave lanes and
phase clock, so it costs data + tuning, not new systems.

### 3.5 Roles, weapons, and kits (1916, 4 classes + 1 kit)

Keep four classes for parity with existing roster/recruit/specialization
machinery; rename ids and display roles. **Support-only revive invariant
stays** — the Signaller-Bearer is the support class.

| Class (old id) | Role fantasy | Primary | Utility / kit | Unique verbs | Capacity |
|---|---|---|---|---|---|
| **Rifleman** (`rifleman`, was `vanguard`) | Section backbone; holds and assaults fire bays | SMLE Mk III, 10-rd, .303, fastest bolt cycle, bayonet | 2 x Mills No. 5 | best sustained rifle fire, bayonet/melee, clear traverse | 4 |
| **Bomber** (`bomber`, was `specialist`) | Trench clearer and wire/demolition man | SMLE Mk III | 6 x Mills bombs, 2 smoke bombs, wire cutters, one demolition satchel | cut wire (fast), bomb dugouts/trench blocks, smoke blinding MG | 3 |
| **Sniper** (`sniper`, was `marksman`) | Overwatch and information | Scoped SMLE (single-shot precision, slow) | Binoculars, flare pistol, scrim/ghillie | spot MG nests / mark targets (reduces MG accuracy for team), long overwatch over NML, flare illumination | 3 |
| **Signaller-Bearer** (`signaller`, was `support`) | Communications and life-saving | Webley Mk VI revolver (.455, 6-rd, slow break reload) | Field telephone reel, first-aid satchel, SOS flare | **revive** (support-only invariant), telephone report/consolidate, call relief/artillery check, treat bleed-out faster | 2 |
| *(Kit)* **Lewis Gunner** | Section automatic support (level-2 Rifleman kit, post-slice or unlock) | Lewis Mk I, 47-rd pan, bipod, slow movement | Ammo satchel | suppress/pin a traverse or MG position; weak when moving | — |

Weapon data (5 firearms for the slice; first pass numbers):

| Id | Name | Type | Notes |
|---|---|---|---|
| `smle_mk3` | Short Magazine Lee-Enfield Mk III | rifle | 10-rd magazine, 0.9 s bolt cycle, 2.6 s reload (chargers/individual), 744 m/s, 10+40 reserve, bayonet fixed. |
| `smle_sniper` | Scoped SMLE | sniper rifle | 5-rd/10-rd, 1.25 s cycle, 3.0 s reload, scope overlay, 744 m/s, high single-shot precision, 5+25. |
| `webley_mk6` | Webley Mk VI | revolver | 6-rd, 0.38 s cycle, 2.6 s break reload, 190 m/s, 6+18, short falloff; Signaller sidearm. |
| `lewis_mk1` | Lewis Gun Mk I | light machine gun | 47-rd pan, ~9 rps cyclic (0.11 s), 3.2 s pan reload, bipod ADS, movement speed x0.85, 47+94, suppression. |
| `gewehr_98` | Gewehr 98 (enemy) | rifle | 5-rd, 1.2 s cycle, 760 m/s; used as visual/AI reference, not player-issue. |
| `mills_no5` / `smoke_bomb` / `demolition_charge` | Throwables/equipment | explosive | New `equipment.json` or weapon subtype: deterministic arc, fuse 4 s (Mills), blast radius 4-5 m, smoke cloud 8 s, demolition 2.5 s plant + 3 s fuse. Friendly fire remains disabled; blast suppresses/injures enemies only (self/teammates take no damage). |

Enemy archetypes (replace WW2 `german_*`): `german_rifleman` (Gewehr 98,
infantry/assault), `german_nco` (leader, pistol/rifle, calls fireteams),
`german_mg_gunner` (MG08, fixed arc/enfilade, slow to reposition),
`german_bomber` (grenades, assault/support) + `ally_relief` (visual relief/
rescue NPC). Reuse existing roles `infantry/leader/gunner`, fireteam tactics,
progressive discovery, telegraph/fairness; add trench-specific cover/arc
logic: enemies hold traverses/fire steps, fall back one segment when
suppressed, and MG08 uses a fixed lethal lane that the Sniper/barrage
suppresses.

### 3.6 Squad AI and co-op roles

- **Enemy fireteams:** already implement 3-4 man squads with leader, bounding
  overwatch, suppression, flanking and regrouping. Adapt leashes from
  open-field distance to **trench node adjacency** (a bay + its traverses;
  fall back to next node in trench graph), add "dugout garrison stays until
  bombed or fire step cleared".
- **Player-section co-op:** 1 host + up to 6 clients (1-7 players) unchanged.
  Design jobs so a 4-player section covers all verbs: Rifleman suppresses
  fire bay, Bomber bombs dugout/cuts wire, Sniper spots MG across NML,
  Signaller revives and calls the report. Solo can do every interaction with
  slower generic fallbacks (e.g., any class cuts wire in 2x time, any class
  can hold the final telephone report) so solo is viable.
- **Friendly AI presence:** relief party/ambient soldiers are visual only or
  simple non-combat followers; do not bring back a 60-combatant autonomous
  battlefield sim. Optional rescue escort NPCs (type 5) are simple
  follow-to-point actors.
- **Downed/revive:** keep Support-only revive, 25 HP cost / 30 s bleed-out,
  host RPC validation. No regen; no self-revive; solo death ends deployment.

### 3.7 Permadeath, attrition, XP, contracts, economy

- **Permadeath:** unchanged and more central. Dead mercs lost with XP/gear/
  specialization; Results leads with casualties and a "next draft" prompt.
- **Attrition/pacing:** replace the "optional defend after extract for +25%"
  bonus with a **mission performance rating**: primary orders complete
  (survive + relief/report), optional side tasks (intel recovered, MG08
  destroyed, wire cut without casualties, no one left behind), and section
  casualties. Keep the reward formula `BASE_MISSION_XP=120` and player XP=60
  intact for slice compatibility; map the old defense bonus slot to an
  "Orders completed fully" bonus or optional side-task XP in a later balance
  pass (do not silently break existing parity fixtures; add a new field or
  reuse `bonus_xp_percent` with explicit tests).
- **Hard assignments:** existing `is_hard` (+25% XP), hidden until selection,
  now maps to "night/no preliminary barrage/stronger garrison/rain/gas
  alert"; difficulty and reward remain hidden in the offering until picked
  (invariant).
- **Orders/contracts:** same 2-3 option offering bound to distinct mission
  records; copy calls them Orders/Attachments; mission ids `wwi_*`.
- **Economy:** keep "no economy yet" for the slice (no signing fee, no
  requisition/currency). Do not invent inventory/loot; role kit is fixed per
  class, with optional post-slice promotion unlocks (e.g., Lewis kit at level
  2). This keeps scope controlled and the $0/no-dependency rule trivially safe.
- **Roster/recruitment:** keep cap 3, 3-pick-1 free draft/refresh, rarity
  baseline 1/15 rare unchanged; rewrite identities to 1916 origins and
  nickname-style callsigns; no signing fee.

---

## 4. Trench-network map and level design grammar

### 4.1 Master map vs playable pocket

- **One 1 km x 1 km shared sector map** (e.g., `wwi_ancre_sector`,
  `half_extent` 512 m) with gentle chalk downland relief (<=6-8 m variation),
  mud/crater ground overlays, puddles, ruined farm/copse silhouettes on the
  horizon. This replaces the 2 km Normandy map and keeps the proven terrain
  height/shader/streaming foundation at a fraction of the content.
- **Playable mission pocket:** ~320 m frontage (X) x 420 m depth (Z). Depth
  budget: own support line ~80-100 m behind own front; own front; No Man's
  Land 140-180 m; German front; German support 80-110 m behind; outposts/saps
  30-70 m into NML. The slice authors **one pocket** ("Juniper", centered at
  origin); 1-2 more pockets can be added later along the same front on the
  same master map.
- **Missions load/activate only their pocket + distant visual backdrop.**
  Objectives never require walking outside the 320x420 m pocket. No 390 m
  site radii, no safe camp, no cross-map travel.

### 4.2 Trench-network grammar and dimensions

| Element | Dimensions | Role |
|---|---|---|
| **Fire trench (front line)** | 1.2-1.4 m wide, 1.8-2.2 m deep, zigzag with traverses every 6-8 m | Main fighting line; blocks enfilade fire; stepping-off point. |
| **Fire bay** | 2-2.5 m wide recess every 12-16 m, 0.4-0.5 m fire step, sandbag loopholes/parapet | Player firing positions, objective nodes, ladder access to NML. |
| **Traverse** | 2-4 m thick earth/timber block between bays | Cover from shell blast/enfilade; close-quarters chokepoint. |
| **Communication trench** | 1.1-1.2 m wide, zigzag, 80-120 m long | Connects front to support/dugouts; flanking loop and counterattack lane. |
| **Support trench** | same as fire trench, 80-110 m behind front | Enemy reserve/counterattack forming-up; relief/assembly route; optional objective. |
| **Sap / listening post** | 1.0 m wide, 30-60 m into NML, ends in crater LP with 2-3 sentries | Entry/exit route for raids, counterattack lane, early-warning post. |
| **Dugout** | 2.5-3.0 m chamber off communication trench, 6-10 steps down, timber/corrugated iron, lantern/table/telephone | Bomb/retrieve objective; shelter from barrage; ammo/bomb resupply point. |
| **Wire belt** | 6-10 m deep, 2-3 rows of screw pickets + concertina, 3-4 m high visual | Blocks/slows NML crossing; 1 shell-cut gap + 1 intact gap requiring Bomber (8-10 s cut); wire state in snapshots. |
| **Crater field (NML)** | 40-80 crater meshes 2-8 m diameter, 0.6-2.5 m deep, clustered along 2-3 crossing lanes | Crouch/stand cover, route choice, flare exposure, listening posts, MG lanes. |
| **Strongpoint / junction** | Fire trench + 1-2 communication trenches + MG08 pit + dugout, 10-15 m across | Final key objective; naturally defensible; counterattack convergence point. |
| **Trench block** | Sandbag/timber barricade in trench, destructible by demolition charge | Optional raid obstacle; forces flank loop. |

Named navigation: own front "Piccadilly", own support "Regent Street", own
saps "North Sap"/"Chalk Sap", German front "Juniper Trench", junction
"Juniper Keep", dugout "Juniper Dugout", support "Juniper Support", NML crater
clusters "Chalk Pit"/"The Boot"/"Crater Lane". Names live in map data and feed
the tactical map, briefing, HUD and callouts.

### 4.3 How objectives live inside the trench network

- Objective positions are **named trench nodes** (trench-relative ids) plus a
  world anchor; validation checks they sit on/inside the trench polyline or
  wire lane, and reachability from spawn via the node graph.
- Radii are **5-8 m** (not 10-30 m): a bay, junction, dugout mouth, or crater
  OP. `hold_seconds` drops to 1.2-2.5 s for physical interactions (cut wire,
  plant charge, phone report); capture = local defenders cleared + 5-10 s
  consolidate.
- Required chain for the flagship is 5 entries + extract, fits existing
  `MIN_OBJECTIVES=4`, `MAX_OBJECTIVES=8`: `cut_wire` (optional/side or phase
  goal), `clear: juniper_bay_1`, `destroy: juniper_dugout`, `capture:
  juniper_keep`, `defend: juniper_keep (counterattack)`, `extract: relief
  report`. The phase clock controls order/timing; `MissionManager` keeps the
  sequential required/optional bookkeeping and extraction gate.
- New objective/interaction kinds: `cut_wire` (wire gap state), `bomb_dugout`
  (can be a `destroy` prop variant), `consolidate/report` (can be `recon`),
  `defend` reused for counterattack waves. Prefer adding `wire`/`dugout` prop
  kinds and a `phase` condition over inventing many new kinds.

### 4.4 Technical geometry decision: the 16 m heightfield cannot hold a trench

`TerrainHeight` uses a 16 m grid (128x128 quads). A 1.8 m-deep, 1.4 m-wide
trench cannot be carved into that grid. Two approaches to prototype in the
look-dev gate:

- **A (recommended first): flat graded pocket + additive trench kit.** Grade
  the pocket pads nearly flat (slight believable slope <=2-3 degrees), keep
  terrain at ground level inside the trench footprint, and build the trench as
  modeled revetment walls + an outer earth berm/parapet massing 2.0-2.6 m
  high with a walkable floor at terrain height. From inside, the parapet/
  berm + horizon read as a sunken trench; from NML, the earth berm reads as a
  parapet line. Cheapest, no terrain geometry rewrite, collapses cleanly with
  capsule/cover colliders, works with crouch/prone-height.
- **B: local high-res trench cut mesh with collision skirt + visual terrain
  depression mask.** More literally sunken and better silhouette from above,
  but needs custom collision/terrain transition and risks seams/z-fighting.

Either way: trench walls get box/convex collision, floor walkable, fire steps
step-up ~0.45 m, ladders let you mount the parapet, headroom rule already
blocks standing from crouch under low duckboards/dugout beams. Prototype A on
one 30 m bay before building a sector; fall back to B only if A reads badly
in 1080p screenshots.

### 4.5 Reuse and variants

| Variant axis | Options | Cost |
|---|---|---|
| Same pocket, reversed roles | Assault (British attack German line) vs Stand-to defense (British hold own line) — reuse own front/support/comms as the defense map, swap spawns/waves/objectives | Data only; validates the kit twice |
| Entry/exit routes | North shell-cut gap vs south intact gap; crater path vs sap; 2 communication trench loops | 2-3 authored route variants; patrol/wire placement per mission record |
| Time of day / weather | dawn mist, overcast noon, dusk, night + flares, rain/mud (keep 4 weather presets, retune palettes) | Reuse existing weather/preset system |
| Objective subsets | Flagship chain vs raid (dugout+retrieve) vs rescue (LP+escort) vs OP (wire cut+recon) on same nodes | Mostly mission data + a few props |
| Second pocket (post-slice) | Same kit, mirrored/rotated terrain pads, different trench graph & landmark (ruined farm, wood, chalk pit) | ~30-40% of first pocket's build time |

This is the core content-efficiency win: ~30 modular trench/wire/crater props
+ one pocket generator yields 4-6 mission types and multiple variants, versus
four bespoke 400 m POIs for four similar missions.

### 4.6 Illustrative sector data schema (proposal, not implemented)

```json
{
  "id": "juniper_pocket",
  "map_id": "wwi_ancre_sector",
  "label": "Juniper Trench",
  "frontage_m": 320,
  "depth_m": 420,
  "pads": [{"center": [0, 0], "radius": 140, "flat": true}],
  "trench_nodes": [
    {"id": "own_fire_north", "side": "british", "kind": "fire_bay", "pos": [40, 60], "yaw": 180},
    {"id": "own_support", "side": "british", "kind": "support_trench", "polyline": [[-140, 150], [140, 150]]},
    {"id": "juniper_bay_1", "side": "german", "kind": "fire_bay", "pos": [-20, -60], "yaw": 0},
    {"id": "juniper_dugout", "side": "german", "kind": "dugout", "pos": [12, -72], "parent": "juniper_bay_2"},
    {"id": "juniper_keep", "side": "german", "kind": "strongpoint", "pos": [20, -86], "radius": 7.0},
    {"id": "juniper_support", "side": "german", "kind": "support_trench", "polyline": [[-120, -150], [120, -150]]}
  ],
  "trench_links": [
    ["own_fire_north", "own_support"], ["juniper_bay_1", "juniper_keep"],
    ["juniper_keep", "juniper_support"], ["juniper_keep", "juniper_dugout"]
  ],
  "wire_belts": [
    {"id": "wire_north", "gap": "shell_cut", "polyline": [[-110, -30], [-40, -30]], "depth_m": 8},
    {"id": "wire_south", "gap": "intact", "cut_seconds": 9.0, "polyline": [[0, -30], [120, -30]], "depth_m": 8}
  ],
  "crater_lanes": [
    {"id": "north_lane", "from": [40, 55], "to": [-40, -45], "crater_count": 14, "flare_exposure": 0.8}
  ],
  "saps": [
    {"id": "north_sap", "from_side": "german", "polyline": [[-20, -85], [-25, -115]], "listening_post": true}
  ],
  "landmarks": [{"kind": "ruined_farm_wall", "pos": [135, -150]}]
}
```

Missions then reference `sector_id` + node ids, wire ids, spawn node, phase
table, wave lanes from nodes, and time/weather. Loader validation: trench links
reference nodes, nodes sit on valid side/pocket, wire/crater lanes connect
own front to German front, objectives reference valid nodes/wire, spawn to
final node path <= 250 m, wave lanes reference support/comms nodes, pads cover
all nodes, no mission binding duplicates per invariant pattern.

---

## 5. Data and architecture pivot plan

### 5.1 Era/catalog pivot

| File / area | Current | Pivot |
|---|---|---|
| `game/data/eras.json` | `wwii` (1942, German Wehrmacht vs Allied Forces), plus unplayable `ancient`/`medieval` | Add `wwi` (1916, "German Army" vs "British Empire / Western Entente", khaki/field-grey colors, environments `trench_dawn`, `trench_night`, `trench_rain`, `trench_overcast`). Archive `wwii`, `ancient`, `medieval` to `game/data/archive/`. |
| `game/data/weapons.json` | 5 WW2 weapons | Replace with 1916 set (`smle_mk3`, `smle_sniper`, `webley_mk6`, `lewis_mk1`, `gewehr_98`), add `equipment.json` or weapon subtypes for Mills/smoke/demolition/melee. Keep all existing tuning fields; add optional `bolt_cycle`, `melee_damage`, `move_speed_multiplier`, `bipod`, `iron_sight`. |
| `game/data/enemies.json` | `german_soldier/sergeant/machine_gunner`, `ally_soldier/sergeant` | Replace with `german_rifleman`, `german_nco`, `german_mg_gunner`, `german_bomber`, `ally_relief` (same schema; retuned ranges 20-120 m, hearing/perception for trench noise). |
| `game/data/maps.json` | 2 km `wwii_shared_front` with 4 sites/hamlets/fields | Replace with `wwi_ancre_sector` (1 km backdrop, trench sector pockets, trench nodes/links, wire, crater lanes, saps, pads, optional simple roads/elevation). New `map_kind: "trench"` validation branch; keep terrain height/pads machinery. |
| `game/data/missions.json` | 4 WW2 missions × 7 objectives | Replace with 2 slice missions (`wwi_over_the_top`, `wwi_stand_to`), then add raid/rescue/OP/strongpoint missions. `objective_template`/`side`/`extract` schema stays, add `sector_id`, `phase_table`, `wire_gap_policy`, wave lanes referencing nodes; extracted `objectives` use node ids. |
| `game/src/core/contracts.py`, `game/src/core/identity.py`, `roster.py`, `progression.py` | Default era `"wwii"`, 4 classes, WW2 origins/gear/callsigns | Defaults `"wwi"`; classes `rifleman/bomber/sniper/signaller` (or keep internal ids + display map — see 5.2); new WW1 origins/backgrounds/nickname callsigns/palettes/helmets/gear variants; specialization names retuned (e.g., `bayonet_drill`, `bomb_specialist`, `steady_aim`, `first_aid` etc.) while preserving thresholds/effects math. Contract mission-id binding unchanged. |
| GDScript mirrors | `origin_eras`, `class types`, `ContentService.WEAPON_BY_CLASS`, `IdentityRules`, `StoryCopy`, `StrategicMapRules` | Mirror all of the above in `game/src/rules/*.gd` + `game/src/app/content_service.gd`; keep parity fixtures/tests updated. |

### 5.2 Save migration and compatibility

Current saves are schema v2 with `era_pref: "wwii"`, roster entries with
`class_type` in `vanguard/marksman/support/specialist` and WW2 identity
fields (`origin`, `origin_era`, `uniform_palette`, `helmet_variant`,
`gear_variant`, `callsign`).

Proposed **save schema v3** migration (deterministic, no data loss for
progression):

1. `era_pref`: `"wwii"` -> `"wwi"` (any unknown -> `"wwi"`).
2. `class_type` map: `vanguard -> rifleman`, `marksman -> sniper`,
   `support -> signaller`, `specialist -> bomber`. If changing class ids is
   judged too disruptive to tests/code, keep internal ids and only change
   display/role tables; **recommend new ids + migration map** for clarity.
3. Identity fields: `name` kept. `origin`/`callsign`/`uniform_palette`/
   `helmet_variant`/`gear_variant`/`origin_era` re-validated against 1916
   choices; invalid/missing fields regenerated deterministically from
   `seed_from_uuid` using existing `fill_identity_fields` logic. `background`
   regenerated from the new origin. This is the same pattern already used for
   legacy saves without identity fields.
4. XP/level/rarity/equipment/uuid preserved verbatim. Player XP/level and
   journal preserved; old journal mission ids stay as historical strings
   (display "archived" or keep raw id).
5. `version` bump 2 -> 3 in both `game/src/platform_services/save.py` and
   `game/src/app/save_service.gd`; keep old v2 acceptance (migrate on load)
   and backup behavior. Add tests for v2-with-WW2-roster -> v3 WW1 roster.

Alternative to offer the user: on first launch after the pivot, archive the
existing WW2 profile (`archive_current_save`) and start fresh, to avoid
remapping a Normandy roster into 1916. Migration above is preferable for
continuity of XP/roster; make it a one-line decision for the user (see §7).

### 5.3 Code: reuse, replace, remove

| Area | Plan | Risk / notes |
|---|---|---|
| `game/src/core/*` (missions, contracts, progression, combat, ballistics, roster, identity) | Keep; add `sector.py` (or `trench.py`) pure rules for phase clock, barrage line, wire state, trench node control, wave schedule; update defaults/catalog tables; add `equipment` validation. | Low-medium; parity fixtures and many tests touch constants/defaults. |
| `game/src/content/loaders.py` | Keep validators; replace map validation with `map_kind: trench` branch + new `sectors`/`trench_nodes`/`wire_belts`/`crater_lanes`/`saps` schema; mission validation for node refs/phase table; archive old map/site validator code or keep behind `wwii` legacy shape only if tests need. | Medium; currently 86 KB; new branch cleaner than overloading `sites`. |
| `game/src/app/content_service.gd`, `game_state.gd`, `save_service.gd`, `session_net.gd` | Update era defaults, role weapon map, mission lookup, save v3 migration, protocol bump + mission_id in start payload. | Low-medium. |
| `game/src/rules/battlefield_rules.gd` + `battlefield_runtime.gd` | **Retire as mission content** (or archive). Replace with `sector_rules.gd` (host-authoritative phase clock/barrage/wire/waves) and lightweight trench dressing (distant flares/barrage flashes/ambient figures at support line, no autonomous 60-combatant sim). | Removes ~56 KB + runtime/node/perf load and net snapshot; good. |
| `game/src/ui/mission.gd` (719 KB) | Do not extend. Option A (recommended): new lean `trench_mission.gd`/`.tscn` reusing extracted combat/player/enemy/network helpers (projectile system, weapon view, ADS, damage/downed/revive, enemy spawn/AI update, HUD, audio). Option B: aggressively strip the monolith of site/camp/rural/bocage/rail/marsh builders and repurpose. Either way, delete WW2 world builders after new path is stable. | **Highest code risk**; budget for it. |
| `game/src/ui/mission_hud.gd` | Reuse marker/prompt framework; add phase banner (whistle/telephone), barrage/zero-hour timer, wire-cut progress, wave warning, trench map compass? Keep HUD minimal, diegetic. | Low-medium. |
| `game/src/ui/hub.gd`, `tactical_map.gd`, `strategic_map_rules.gd`, `story_copy.gd`, `boot.gd`, `loading.gd`, `results.gd`, `onboarding_overlay.gd`, `contextual_help.gd` | Replace map drawing with trench sector map; copy/era labels/roles/kits/onboarding; loading resource pool from `wwi`; role icons/glyphs (existing `CommandGlyph` set is generic enough); results wording (relief/withdrawal). | Medium; UI text-density/polish tests will fail on old copy/expectations and need rewriting. |
| `game/src/ui/character_asset_library.gd`, `character_material_library.gd`, `viewmodel_rig.gd`, `mercenary_model_preview.gd`, `character_actor.gd` | Keep script architecture (era pools/palettes/PBR material library/rig extraction/IK) but point at new WW1 character GLBs/kits; add weapon model mapping for SMLE/Gewehr 98/Webley/Lewis. | Medium-high art dependency. |
| `game/assets/*` | Archive WW2-specific character GLBs, soldiers/weapons/vehicles; keep terrain/ground/weather textures/shaders, generic props, logo; build new trench kit/soldier/weapon models and WW1 audio set (whistle, bolt cycling, SMLE/Gewehr shots, MG08/Lewis, Mills blast, barrage/whizz, telephone crank, duckboards/mud steps). | High effort/art risk; see look-dev gate. |
| `game/tests/**`, `tests/**` | Rewrite/retire WW2-specific assertions; keep generic rules/save/net/UI tests; add trench rules/sector/save-migration tests + one headless ENet trench mission smoke. | Large mechanical churn; count on 30-50 test files touching `wwii_*`, `rifle_m24`, Cotentin copy, site layouts. |

### 5.4 Network/snapshot changes

Current snapshots (`mission.gd::_snapshot_payload`, 2 Hz sync + 4 Hz battlefield
snapshot) send objective states, full enemy state dictionaries, player HP/
states/bleedouts/ammo, defense state, and the whole battlefield snapshot.
Trench pivot implications:

- **Remove** `battlefield` from payload (no 60-combatant sim).
- **Add `sector_state`:** `{phase, phase_started_at, barrage_line_m,
  barrage_active, wire_gaps: {id: "intact"|"cut"}, flares: [...], waves:
  {index, phase, remaining}, relieve_at}` — host authoritative, compact,
  deterministic seed/time-based for barrage line so clients interpolate.
- **Add `phase` to objectives/defense** so HUD and enemy gates match; keep
  existing `objectives`, `enemies`, `player_*`, `defense` fields (trim enemy
  records only if convenient; don't bite off a full snapshot redesign in the
  slice).
- **Mission identity in start payload:** `SessionNet._build_contract_data`
  currently omits `mission_id`, and `_apply_start_mission` reconstructs
  `ContractData` without it (works today only because offered contract id ==
  mission id). Add `mission_id`, and bump `PROTOCOL_VERSION` `"2"` -> `"3"` so
  old/new clients cannot join a mismatched mission. Keep `era` default
  `"wwi"`.
- **New host RPCs** mirroring existing patterns: `_request_cut_wire`,
  `_request_plant_charge`/dugout bomb, `_request_phase_advance` (host-only or
  validated), `_request_relief_report`; all validate sender alive, proximity
  to node/wire, phase, and role allowances.
- **Determinism:** sector layout + trench nodes are static from mission data;
  phase clock steps at fixed dt on host; enemy wave spawns from trench node
  anchors; wire/dugout state in snapshots. Reuse existing host/solo authority
  flag pattern.

### 5.5 Localization, copy, docs, web

- All UI copy is English inline (`StoryCopy`, `hub.gd`, `mission.gd`,
  `mission_hud.gd`, results, loading, onboarding, contextual help, tactical
  map labels). Rewrite to 1916 voice: Boot tags ["SOMME 1916", "NO MAN'S LAND",
  "PERMADEATH", "LOCAL SAVES"], onboarding steps (barrage, fire step, wire,
  Mills, relief, Support-only revive), results wording, Field Manual.
- Replace `StrategicMapRules.MISSION_PINS`/`REGION_LABEL`/"JUNE 1944" and the
  hardcoded Cotentin `TacticalMap` drawing with data-driven/trench-map drawing.
- Docs: update README, site/index.html (not part of this spike branch),
  CURRENT_STATE.md later when implemented; archive or clearly mark
  `docs/design/HISTORICAL_MAP_REFERENCE.md`, `LIVING_BATTLEFIELD.md`,
  `CORE_MISSIONS.md` as WW2-era superseded; add new `docs/design/TRENCH_SECTOR.md`.
- No telemetry/cloud/paid services/new runtime deps introduced anywhere.

---

## 6. Vertical-slice definition, build order, effort/risk

### 6.1 Vertical slice definition ("Juniper Trench")

**One pocket, two missions, four roles, one role kit choice, end-to-end loop.**

- **Content:** `eras.json` wwi; 5 weapons + grenades/melee equipment; 4 German
  archetypes + 2 role kits; 1 map (`wwi_ancre_sector` backdrop + `juniper_pocket`
  trench sector); 2 missions (`wwi_over_the_top` assault, `wwi_stand_to`
  defense) bound to the same pocket; 2 weather/time presets (dawn mist, night
  or overcast); ~30-35 modular trench kit pieces (straight trench, traverse,
  fire bay, fire step, ladder, duckboards, revetment, parapet/sandbag, berm,
  dugout entrance/interior, comms junction, sap, listening post, wire segment/
  cut segment, picket, crater x4, shattered tree, ruined wall, MG08 emplacement,
  supply/bomb crate), British and German 1916 soldier meshes with 4 kit
  variants, SMLE/Gewehr 98/Webley/Lewis weapon models, MG08 world model.
- **Systems:** sector phase clock/barrage line/wire/dugout/relief rules
  (Python + GDScript parity), trench mission runtime, 4 role kits, bolt-action
  + throwables + wire/dugout interactions, counterattack waves, save v3
  migration, orders/trench map/kit/loading/results/onboarding copy, LAN
  snapshot/protocol, WW1 audio pass.
- **Not in slice:** raid/rescue/OP/strongpoint missions, second pocket, Lewis
  as full class, gas warfare, vehicles, campaign/meta progression, economy,
  localization.

### 6.2 Acceptance criteria

- **Pacing:** solo and 2-4 player co-op median completion 10-15 min for
  assault, 11-14 min for defense; first contact within 60-110 s; >60% of time
  in NML/trench combat beats; no required objective >200 m path distance from
  spawn; mission end (relief handover) ≤90 s after last wave/objective.
- **Role value:** all four roles have at least one unique mandatory-or-strongly-
  advantageous verb exercised in the assault mission (Bomber wire/dugout,
  Sniper MG spot/overwatch, Signaller revive/report, Rifleman bay assault).
  Mission is completable solo by any role with slower generic fallbacks.
- **Combat feel:** bolt-action cycle and grenade throw/fuse feel responsive in
  grey-box test; enemies use trenches/traverses, not open-field circling; MG08
  kills if you cross its lane unsuppressed; barrage timing is understandable
  without reading a HUD wall of text.
- **Visual gate:** 1080p Forward+ probes (own fire bay, NML crossing under
  barrage, trench fight at traverse, relief handover) are reviewed by at least
  three people blind to the design doc: they identify "WW1 trench" and do not
  call it placeholder/bad; Brodie/Stahlhelm silhouettes readable at 40 m;
  stable ≥60 fps at 1080p on the GTX 1070 Ti baseline stations, mission ready
  ≤4 s warm / ≤6 s cold (existing 7.6-10.8 s cold on the 2 km map).
- **Invariants/regressions:** permadeath, no regen, FF disabled, host
  authority, local saves, $0 verified by tests/smoke; v2 WW2 save migrates to
  v3 without losing XP/roster; deterministic sector snapshot round-trip; ENet
  lobby + trench mission headless smoke passes; no new runtime dependencies.
- **UX:** Command Post → Orders (trench map) → Kit → Loading → Assault →
  Results works without dead ends; Results clearly show casualties, objective
  outcomes, XP and relief/withdrawal result.

### 6.3 Build order, effort and risk (engineer-days, one experienced dev)

| Step | Work | Days | Risk | Gate/notes |
|---|---|---|---|---|
| 0 | Design lock: pick setting/framing/class ids/save policy with user (this doc decisions) | 0.5 | Low | Blocks content authoring |
| 1 | **Art look-dev gate:** one 30 m trench bay (flat pad + additive kit), 2 soldier silhouettes (Brodie/Stahlhelm, khaki/field grey), SMLE + Gewehr 98 + Mills + wire + crater in Forward+ at 1080p | 3-5 | **Highest** | Go/no-go on pipeline/style; if it looks bad, stop and fix art direction before any data/code pivot |
| 2 | **Grey-box gameplay feel:** one bay + fire step + ladder + crouch/cover, SMLE bolt cycle, grenade arc, wire cut, dugout charge, 3 enemy riflemen + MG arc | 3-4 | High | Prove core 5-30 m fight is fun before building sector |
| 3 | Core rules/content pivot: wwi era/roles/weapons/enemies/identity/origins/callsigns/copy tables, archive wwii data, save v3 migration, contract defaults, update Python + GDScript parity tests | 3-4 | Medium | Mechanical but broad test churn; keep hidden offering/permadeath invariants |
| 4 | Sector schema + pure rules: trench map schema/loader validation + Python `sector.py`/GDScript `sector_rules.gd` phase clock/barrage/wire/waves parity; tune using prototype | 2-3 | Low-medium | Deterministic tests, no Godot needed for Python |
| 5 | Trench kit + sector build: ~30-35 modular pieces, collision, crater field, wire gaps, dugout, Juniper pocket on 1 km backdrop, lighting/weather/performance budgets | 5-8 | High | Depends on gate 1-2; reuses terrain/shader pipeline |
| 6 | Trench mission runtime: new lean `trench_mission.gd` reusing combat/player/enemy/net helpers; phase clock, barrage, wire/dugout interactions, counter waves, relief; HUD/briefing | 5-8 | **High** | Avoid growing `mission.gd`; define shared helper extraction early |
| 7 | Second mission (defense variant) + data variants + results/XP wiring | 2-3 | Medium | Same pocket; low incremental content cost |
| 8 | UI/menu pivot: trench tactical map, orders copy, role/kit screens, loading/resource pool, onboarding/field manual, results, boot/hub tags; fix polish tests | 3-4 | Medium | Tests referencing old copy/pins all need updates |
| 9 | Net: sector_state snapshot, wire/dugout/phase RPCs, mission_id in start payload, protocol bump, ENet smoke + manual LAN check | 2-3 | Medium | Reuse existing host-authoritative patterns |
| 10 | Audio pass + polish + docs + save/migration/regression tests | 3-5 | Medium | WW1 shots/bolt/whistle/barrage/Mills/dugout/telephone; truthful docs |

**Total:** ~26-40 engineer-days for the full 2-mission slice, with a go/no-go
review at day 4-8 (gate 1) and day 8-12 (gate 2). A ruthlessly cut 1-mission
slice (assault only, 4 roles, 1 pocket) is ~18-26 days. The estimate is
dominated by art kit build, trench mission runtime, and test/UI churn — not
by the core rules pivot.

### 6.4 Prototype order (what to de-risk first)

1. **Look-dev (art risk):** one trench bay + two soldiers + two rifles +
   crater/wire, lit and rendered at 1080p. Decide flat-pad additive trench vs
   terrain-cut trench. Decide whether existing rigs can host new meshes or new
   GLBs are needed.
2. **Trench movement/collision (feel risk):** crouch/stand in 1.3 m wide
   trench, fire step step-up, ladder mount, parapet peek/aim, grenade arc over
   parapet, capsule vs walls, no camera clipping (near plane 0.08 helps).
3. **Weapon/interaction core (gameplay risk):** SMLE bolt cycle and 10-rd
   clips, Webley reload, Lewis bipod/suppression, Mills fuse/arc, wire cut,
   dugout plant/fuse; check 5-30 m enemy AI in a bay/traverse.
4. **Sector pacing rules (design risk):** already prototyped in Python
   (`tools/spikes/ww1_sector_prototype.py`, 10:42 disciplined / 11:14 rushed);
   port to GDScript only after gates 1-3 pass.
5. **Do not start** UI rewrite, full 5-mission content, or 2 km map work
   before gates 1-2 pass.

---

## 7. Open questions / decisions needed from the user

1. **Faction and setting:** British/Imperial on the Somme (recommended) vs
   French vs German player perspective, and real battle names (Thiepval/Ancre)
   vs fictionalized sub-sector on the Ancre? Recommendation: British/Imperial,
   fictionalized "Ancre sector, September 1916" with period-style trench names.
2. **Janus framing:** keep "Janus Company" as a contracted specialist section
   attached to a divisional staff (recommended), or drop the mercenary/
   contractor frame for a regular battalion? Keeping the company preserves
   roster/orders/XP loops with minimal narrative friction.
3. **Art quality bar and pipeline:** What does "not bad" mean: grounded
   stylized (recommended, achievable with small kit/PBR discipline) or
   photoreal? Do we have budget/people to author/commission purpose-made
   character meshes and textures, or must everything stay procedurally
   generated/CC0? The era pivot won't fix the look if the answer stays
   "tint a fisherman GLB".
4. **Existing saves on pivot:** auto-migrate WW2 rosters into WW1 identities
   (keep XP/names; regenerate origins/callsigns/kits — recommended) or archive
   old profile and start fresh? Either is cheap; pick one before schema work.
5. **Movement verbs:** keep Space jump and forward Shift sprint? Jump in
   trenches is mostly useless and can break period feel; recommend keeping
   jump only for low obstacles/ladders or removing it and keeping sprint
   ("double time") limited. This touches movement tests and feel.
6. **Solo vs co-op balance:** solo currently cannot revive (Support-only
   invariant); is the vertical slice expected to be fully solo-viable (recommend
   yes, slower generic fallbacks) or co-op-first with optional AI section mates
   post-slice?
7. **Mission length and campaign structure:** is 10-15 min per mission with
   pure order-shuffle acceptable, or do you want a short linear sector
   campaign (e.g., 4-6 orders with rising stakes) for the first era? Recommend
   shuffle of 5-6 mission types with sector state for the slice, campaign
   framing later.
8. **WW2 content disposition:** archive data/assets hidden in repo (recommended)
   vs delete outright. Keeping archive costs nothing at runtime and lets us
   borrow code/ideas later.
9. **Gas/atrocity/content rating:** include gas alarms/gas masks and wounded/
   prisoner themes (historically core to 1916) or keep the slice to barrage/
   wire/trench combat and add gas later? What's the desired content rating for
   gore/casualties?
10. **Scope/date:** 2-mission vertical slice (~26-40 eng-days, recommended)
    vs 1-mission proof (~18-26 days) vs keeping any WW2 content as a second
    playable era (recommend no: archive and keep one era focused).

---

## Appendix: artifacts and references on this branch

- `tools/spikes/ww1_sector_prototype.py` — deterministic pacing prototype;
  run `python tools/spikes/ww1_sector_prototype.py` (self-check asserts
  disciplined run 570-900 s, rush variant >= disciplined run and higher
  casualty risk; current output 10:42 vs 11:14).
- Reviewed on `main@9d120a9`: `AGENTS.md`, `docs/context/INVARIANTS.md`,
  `docs/context/CURRENT_STATE.md`, `docs/context/STATE_OWNERSHIP.md`,
  `docs/design/CORE_MISSIONS.md`, `LIVING_BATTLEFIELD.md`,
  `CONTENT_FORMAT.md`, `game/data/{eras,weapons,enemies,maps,missions}.json`,
  `game/src/core/{contracts,missions,identity,progression,roster}.py`,
  `game/src/content/loaders.py`, `game/src/app/{game_state,content_service,save_service}.gd`,
  `game/src/net/session_net.gd`, `game/src/rules/{mission_layout,strategic_map_rules,story_copy}.gd`,
  `game/src/ui/{mission,mission_hud,hub,tactical_map}.gd`,
  `tools/check_architecture.py`.
