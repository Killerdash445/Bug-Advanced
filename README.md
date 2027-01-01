<h1 align="center">
  <img src="docs/images/bug-advanced-banner.png" alt="Bug Advanced" width="100%">
</h1>

<p align="center">
  <strong>Every automatic raid starts with a scout or patrol that made it home.</strong><br>
  Enemy nests probe your defences, coordinate attacks and learn which approaches cost them the most.
</p>

<p align="center">
  <a href="supreme-combat-bugs/changelog.txt"><strong>v1.6.8</strong></a> ·
  Factorio <strong>2.1.25+</strong> (2.1 series) ·
  <strong>No other mods required</strong> ·
  <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <a href="https://mods.factorio.com/mod/supreme-combat-bugs"><strong>Mod Portal</strong></a> &nbsp;·&nbsp;
  <a href="#quick-start">Setup</a> &nbsp;·&nbsp;
  <a href="#intelligence-and-settings">Settings</a> &nbsp;·&nbsp;
  <a href="#living-colonies">Living colonies</a> &nbsp;·&nbsp;
  <a href="#aggression">Aggression</a> &nbsp;·&nbsp;
  <a href="#how-raids-work">Raids</a> &nbsp;·&nbsp;
  <a href="#dynamic-raids">Dynamic sizing</a> &nbsp;·&nbsp;
  <a href="#admin-commands">Admin commands</a> &nbsp;·&nbsp;
  <a href="#choose-which-bugs-to-manage">Modded species</a> &nbsp;·&nbsp;
  <a href="#ai-teams">AI teams</a> &nbsp;·&nbsp;
  <a href="#compatibility">Compatibility</a> &nbsp;·&nbsp;
  <a href="#troubleshooting">Troubleshooting</a>
</p>

A scout spots a damaged wall with a radar behind it. If the scout gets home, the nest can
send biters along the quieter side and keep spitters back where they have a clear shot.
Repair the wall or cover the opening and the party may abandon the attack.

**You control intelligence, aggression, raid limits and combat stats separately.** Nests recruit existing
defenders. Factorio still runs its own attacks, expansion, evolution and movement.

## Quick start

1. **Back up your save.** Install **Bug Advanced** from the Mods menu or place
   `supreme-combat-bugs_1.6.8.zip` in your mods folder without extracting it.
   Use the same mod versions and startup settings on the server and all clients.
2. **Start on Nauvis.** Defaults are **Intelligence 3**, **100% aggression**, **Standard** pressure and
   **Unchanged** combat stats. Vanilla enemy nests can start scouting as your pollution spreads.
3. Open **Settings → Mod settings**, select a tab below and find **Bug Advanced**.

| Tab | What you control | When it applies |
| --- | --- | --- |
| **Map** | Intelligence, aggression, raids, movement, [species](#choose-which-bugs-to-manage), [AI teams](#ai-teams), surfaces and server limits | During play, shared across the save |
| **Per player** | **Enemy sightings** → Off, Scouts only, or Scouts and patrols | Your own alerts, off by default |
| **Startup** | [Wall cover](#how-cover-works), weapons, acid pools and [combat stats](#combat-settings) | After restarting Factorio, across teams and surfaces |

> [!TIP]
> **Want smarter attacks with time to rebuild?** Try level **4**, **Relaxed** pressure
> and **Plan breaches and adapt**. Leave **Combat stats** at **Unchanged**.
> With dynamic scaling off, two nests can coordinate a raid and share up to three fighters.

## Intelligence and settings

Pick a tab in **Mod settings**, then search for the topic you want to change.

| Tab | Search | What to look for |
| --- | --- | --- |
| Map | `colony` | [Local reactions and gatherings](#living-colonies), including the save-wide limit |
| Map | `raid` | Pressure, party size, reinforcements and tactics. The three **Custom** limits need the Custom preset. |
| Map | `patrol` | Nest patrols, range, pursuit and the shared scout limit |
| Map | `limit` | Limits on raid fighters, colony activity, scout trips and route checks |
| Startup | `acid` | Which targets take damage from acid pools |
| Per player | `sightings` | Personal alerts for scouts and patrols |

Under **Map → Bug Advanced**, choose **Intelligence · Level (0–5)**. Each level adds to
the previous one. Individual switches let you turn off tactics you don't want.

| Level | What changes in play |
| :---: | --- |
| **0** | Bug Advanced releases its units. Factorio takes over. Startup combat rules stay active. |
| **1** | Scouts look for nearby targets. Raiders can withdraw from losing fights. Trips stay close to home. |
| **2** | Scouts can sweep sideways. Patrols follow circuits and give chase. Bugs can detour and look for clearer shots. |
| **3** | **Default.** Raiders gather for longer marches, compare defences, flank and push through a breach. |
| **4** | Scouts can follow walls and check a neighbour’s warning. Nests can raid together, send reinforcements and lend a guard. |
| **5** | Nests remember repairs, defended routes, losses and breaches. They can send a scout back before risking another raid. |

**Scale intelligence with evolution** is off by default. Turn it on to select the level separately for
each team and surface. The level starts at 1 and rises at **20%, 40%, 60% and 80%** evolution.
Automatic minimum and maximum constrain the result. A manual **0** always takes priority.
This setting reads evolution without changing it.

### Living colonies

Watch a nest between attacks. A few bugs may walk in from different directions, linger
near one another and drift back out. A returning scout or surviving raiders can draw
a crowd. A damaged nest calls the meeting off.

| Map setting | Default | Effect |
| --- | --- | --- |
| Colony activity | **2 / 5** | Higher levels shorten the wait between visits. **0** switches off both behaviours. |
| Environmental reactions | **On** | Nearby combat, explosion damage, approaching vehicles, rising pollution, damaged defences or a lost nest can draw an investigation. |
| Hive gatherings | **On** | Groups of spare defenders meet briefly near home. |
| Disturbance memory | **3 min** | Repeated disturbances in the same area get more attention. The effect fades. |
| Investigation radius | **48 tiles** | How far the nest can notice activity. Investigators stay close to home. |
| Max bugs per gathering | **5** | A meeting needs at least two bugs after the defender reserve. |
| Active limit across the save | **40** | Counts bugs investigating, gathering and returning across all managed teams and surfaces. |

Keep intelligence at **1 or higher** and enable scouts or patrols. At level 4+, **Share
local reports** also lets a nest pass a warning to one neighbour. A disturbance can
influence a patrol's route. It cannot substitute for a scout or patrol returning with
a raid report.

**On busy saves**, returning visitors get priority over new departures. The active
limit is a ceiling across the save. Lower it to reduce background work. Increasing
the defender reserve ends current visits and leaves military orders in place.

### Aggression

Choose **Map → Bug Advanced → Aggression · Base (%)**. Higher values make nests investigate
less pollution, send scouts and patrols back out sooner and consider riskier targets.
Automatic raids still need a fresh report. Crossfire, garrison rules and raid limits still apply.

| Aggression | Wait after a successful scout or patrol | Recovery after an automatic raid on Standard |
| ---: | ---: | ---: |
| 0% | 60 seconds | No new automatic raids |
| 50% | 45 seconds | 4 min 30 sec |
| **100%** | **30 seconds** | **3 min** |
| 150% | 22.5 seconds | 3 min |
| 200% | 15 seconds | 3 min |

These are minimum waits in game time. Existing timers and raids keep their original recovery.
**0%** leaves scouting, patrols, admin orders and Factorio's own attacks available.
Set **Intelligence** to **0** to stop all Bug Advanced missions.

**For a gentler start**, set **Base** to **50%**, enable **Scale aggression with evolution**,
set **Target aggression** to **150%** and **Evolution for target aggression** to **80%**. Aggression rises
evenly to **100%** at 40% evolution and holds at **150%** from 80% onwards. A target below
the base makes nests calmer as evolution rises. Leave scaling off to keep the base fixed.

Each active surface updates independently every ten game seconds. Use
`/bug-advanced status` to check the current values. Intelligence scaling has its own switch.

### Raid pressure

These are the default limits with [dynamic raids](#dynamic-raids) off. For
[automatically sized admin raids](#admin-commands), the fighter limit applies to each
contributing nest. **Custom** also caps the entire party. Recovery and simultaneous
raid limits apply to all Bug Advanced raids.

| Preset | Fighters per raid | Minimum recovery | Simultaneous raids across the save |
| --- | ---: | ---: | ---: |
| Relaxed | 3 | 5 min | 1 |
| **Standard** | **4** | **3 min** | **2** |
| Intense | 6 | 2 min | 3 |
| Custom | 2–8 | 1–30 min | 1–4 |

**The cap counts every fighter sent.** On Standard, a natural raid that starts with three bugs can
receive one more, even if a fighter dies. Returning parties occupy their slot until the
mission ends. Recovery then applies to the participating nests and nearby targets within
64 tiles. Changing the preset preserves existing recovery timers.

### Dynamic raids

To let a fortified wall draw a larger attack, enable **Map → Bug Advanced →
Dynamic raid scaling**. Choose intelligence **3–5** and enable **Coordinate raids**.
Scaling starts off, including on existing worlds.

Try `/bug-advanced raid here siege focus=wall` on a **copy of your save**. A scout
must get home with a suitable sighting. Run `/bug-advanced status` to compare the
planned size with the number sent, contributing nests and reinforcement waves.
Turret counts describe what the scout saw. Unarmed turrets count too.

| Setting | Default | How it changes the fight |
| --- | ---: | --- |
| Scout marked raid targets first | On | `raid here` sends a scout. Use `immediate` to skip the scout. |
| Dynamic raid minimum / maximum | 6 / 100 | Raise the maximum up to 250. The minimum cannot exceed it. |
| Nests checked per raid / raid fighters per nest | 8 / 15 | Check up to 16 nearby nests. Each can send up to 32 after retaining its garrison. |
| Reinforcement attempts / fighters in reserve | 3 / 25% | With **Send raid reinforcements** at level 4+, keep some fighters at home for a prolonged fight. Set either to zero to send the whole party together. |
| Raid fighter limit across the save | 250 | Share capacity across teams and surfaces, including returning fighters. |

For automatic raids, a long wall with a damaged section can draw a small party.
If the scout saw no covering turrets or second layer at the chosen point, the
hive uses the wall's remaining health to limit how many fighters it calls.
Guarded or layered defences keep the full siege estimate. Nearby industry and
recent setbacks can also draw more fighters.

With **Exploit own breaches** enabled, a strong party can keep digging through
up to two more walls or gates directly behind the first. Rebuild the gap or
thin out the attackers and they can lose their chance. All layers share the
same fighter budget and 20-second window from first contact.

With **Spread crowded biters** and **Exploit own breaches** on, a mixed party
can give a tougher biter up to one second to get in front at a wall. The party
skips this wait when it spots a gun or takes a hit.

**What happens after a breach?** With **Exploit own breaches** and
**Prioritise infrastructure** on, a strong dynamic raid can choose one exposed
target up to nine tiles behind the opening.

- **Under fire**, raiders favour a turret targeting their team. They need at
  least three fighters at the front per visible gun. If the best target is
  blocked, they can check one alternative.
- **Without visible guns**, they give extra weight to roboports, generators
  and electric poles.
- **Close the gap** and the party can break off. Bug Advanced limits the push
  to one target. After the raid, Factorio can send the same bugs into combat again.

The pressure preset and aggression adjust natural raids. Dynamic caps replace
the ordinary fighter limits. Recovery and raid slots still apply. Admin orders
keep their own sizing rules.

**A higher limit cannot create troops.** The hive needs at least half its planned
party, the configured minimum (or a smaller explicit size), and four fighters per
reported turret. Nests keep their defenders. A failed scout cancels the follow-up.

**Watch the front line.** If the swarm loses a fifth of its fighters (at least two)
while the target has taken less than 15% damage and the attack has stalled, it
pulls back early. Progress on a nearly broken wall can keep a battered party in
the fight. Once fighters return home, Factorio can assign them to its own attacks.

<details>
<summary><strong>Server tuning</strong> · Scouting distance, garrisons and shared limits</summary>

| Map setting | Default | Range | What it controls |
| --- | ---: | ---: | --- |
| Scout distance | 64 | 32–128 tiles | How far scouts travel to observe. Level 1 caps their destination at 32 tiles. |
| Patrol radius | 32 | 16–48 tiles | Patrol waypoints and pursuit boundary. Level 1 caps destinations at 32 tiles. |
| Defenders to keep at home | 3 | 0–20 | Eligible idle defenders each nest must retain, including during admin raids. |
| Admin raid size | 16 | 2–24 | Limit for ordinary coordinated admin raids without `size`. With dynamic scaling, this sets the starting estimate for an immediate raid without a report. |
| Active scouts and patrols | 12 | 1–32 | Shared across surfaces, including guards and return trips. |
| Route check limit per 10 ticks | 3 | 1–8 | Shared checks for scouting, raids, hazards and combat positioning. Colony activity uses spare checks. |

Nearby fighters from the same nest can reuse a short route when their unit type and
destination match. A stalled fighter still tries its own detour. When raids use up
the route budget, waiting scouts and patrols take turns getting a check. On busy
surfaces, the mod scans fewer map chunks at a time after finding the first nest.

For a busy save, lower **Active scouts and patrols** first. Existing trips can finish.
Reduce **Route check limit per 10 ticks** to limit collision checks. A smaller budget can delay
a detour. Bugs continue walking between checks.

The mod tracks up to 192 nests across all selected surfaces. Switch off **Enable raids**
to recall raiders while keeping reconnaissance active. Switching off both **Send scouts** and
**Patrol nest approaches** releases all managed bugs and clears reports. Recovery timers remain.

</details>

## How raids work

| Stage | What the bugs do | How to respond |
| --- | --- | --- |
| **Scout** | One bug approaches, looks around and goes home. It can step sideways at level 2 and follow a wall at level 4. A hit or a turret sighting sends it home early. | Intercept it before it delivers the report. |
| **Patrol** | A guard circles the nest. From level 2 it can briefly chase a nearby intruder and alert another patrol. | Break contact and leave the patrol area. |
| **Choose** | Compare exposed infrastructure, walls, gates, distance and nearby turrets. | Protect isolated radar, power and repair buildings. |
| **Assemble** | For targets at least 24 tiles away, coordinated raiders gather about eight tiles from their own nest. They wait up to three seconds for stragglers. | Watch for several fighters bunching up and setting off together. |
| **Approach** | A party of three or more can split between the front and a less guarded flank. Spitters seek a clear shot. | Check side approaches and gaps in turret coverage. |
| **Breach** | A strong party can push through one opening to reach a building behind it. | Close gaps quickly and leave room between walls and equipment. |
| **Retreat** | Wounded fighters go home. The party can withdraw when repairs undo its progress or the nest comes under attack. | Keep repairs going while protecting the bots doing the work. |

### How nests cooperate

A nest keeps up to four reports for **three game minutes**. A returning scout that finds
an empty site can invalidate an older sighting. Losing a scout can discourage a route
without telling the nest what killed it.

### How the hive learns

At **level 4**, open **Settings → Mod settings → Map → Bug Advanced**. Both switches
start on. They use the existing mission limits and leave raid size and aggression alone.

| Map switch | What you’ll see |
| --- | --- |
| **Hive intelligence** | With **Share local reports**, the nearest nest within 96 tiles can receive a detailed report at least ten game seconds after delivery. Up to two others get a warning. A warning alone cannot launch a raid. |
| **Advanced scouting** | With **Send scouts**, a scout can make up to two short passes along a wall. It can remember a damaged section after walking past it. One neighbour can investigate a warning from another angle. |

**Repair gaps before the raiders arrive.** A scout that sees the repair updates its
report. A turret sighting takes priority over wall damage. The scout still has to make
it home, and the nest uses the time of the sighting to judge how old it is.

At **100% aggression**, advanced scouts recheck sightings once they’re a game minute old
before an automatic raid can rely on them again. Lower aggression allows extra time for
the longer wait between trips. Manual orders keep their usual rules.

At **level 5**, **Learn from outcomes** remembers up to eight raid results per nest.
With advanced scouting, a nest needs a fresh local sighting before retrying a target
where defenders repaired damage, turrets drove it back or repeated attacks failed.
Success can draw scouts back to a breach. **Tactical memory** ranges from 1 to 30 game minutes
and defaults to 10. Its effect fades over time.

**Joint raids** require **Share local reports**, **Coordinate raids** and **Flank defences**.
Survivors walk back to their own nests. With patrols and **Assist nearby nests** enabled,
an attacked nest can borrow one spare guard. Hive intelligence lets it try another
neighbour if the closest one cannot spare a guard.

<details>
<summary><strong>Raid tactics</strong> · Formations, breach planning and reinforcements</summary>

The first five switches are on by default. Their minimum levels still apply.

| Map switch | Level | Effect |
| --- | :---: | --- |
| Prioritise infrastructure | 3 | Weigh exposed defences, power and industry. Strong dynamic raids can attack a turret through their own breach. |
| Coordinate raids | 3 | Gather near the nest, stage spitters behind biters and wait briefly for both approaches. |
| Flank defences | 3 | Approach from the less guarded side when the report shows uneven coverage. |
| Exploit own breaches | 3 | Pursue one exposed target within nine tiles of a breach. Dynamic raids can also break through up to three aligned wall or gate layers in total. |
| Send raid reinforcements | 4 | Ordinary raids can call one wave of up to two spare fighters. Dynamic raids can call several waves while making progress. |
| Plan breaches and adapt | 3 | **Off by default.** Mix healthy melee and ranged fighters. With infrastructure targeting, consider what lies behind a thin wall. |

With planning enabled at level 4 or 5, a single-nest party can switch targets **once** if
its target disappears or defenders repair it. The party needs a nearby alternative, no
casualties and no visible turrets. A switch keeps the original deadline.

</details>

<details>
<summary><strong>Combat and movement</strong> · Clear shots, repairs, retreats and stuck units</summary>

These Map switches start on and affect missions organised by Bug Advanced.

| Map switch | Level | Effect |
| --- | :---: | --- |
| Spitters seek clear shots | 2 | A spitter can sidestep blocked shots when Bug Advanced handles spitter cover. |
| Spread crowded biters | 2 | Crowded biters can try another angle. In dynamic sieges, tougher biters can lead the approach. |
| Use nearby openings | 3 | Exploit a gap within four tiles of the target. Each party can pursue at most one building through an opening. |
| Leave stalled fights early | 1 | Withdraw after four seconds without progress. From level 3, sustained repairs can force a retreat. Turning this off keeps a six-second safety limit. |
| Patrols break off long chases | 2 | End a pursuit if the target travels more than six tiles from first contact. Sight, time and territory limits still apply. |
| Send wounded raiders home | 1 | Fighters at 30% health or less head home during combat. |
| Compare routes | 2 | Check local obstacles and known danger, then remember bends on the way home. |
| Avoid acid and fire | 2 | With **Compare routes** on, try short detours around harmful acid pools and ground fire during travel and on the way home. |
| Recover stuck bugs | 2 | Try up to four corrections per leg, independently of route comparison. |

Travellers check the ground ahead as they move. Raiders take turns looking for hazards.
They can try up to three detours per leg and resume their original route. Harmless
friendly acid does not trigger a detour. A blocked route, a fast-moving unit or a busy
server can still lead to damage. The checks cover damaging fire entities, including
supported acid pools. Script-only hazards and poison clouds are outside their scope.

**Repair example.** A wall starts a fight at 200 health and drops to 80. Restore 30 health
(15% of the starting value) and hold it at 110 or above for at least 1.5 game seconds.
The attackers can withdraw or, with planning enabled, try a weaker section.

Factorio handles pathfinding and collisions. If an outward route fails, the party can
turn back. If the return path also fails, the assignment ends. Bugs never teleport to
finish a mission.

</details>

## Admin commands

> [!WARNING]
> **Raids can damage your factory.** Try this on a copy of your save. Stand by an
> exposed wall near an enemy nest, then step away after entering the command.

```text
/bug-advanced raid here
```

**Want larger attacks?** Enable [dynamic raid scaling](#dynamic-raids) first.
Intelligence level 5 alone keeps the ordinary fighter limits.

**With dynamic scaling off**, at level 3 or higher with **Coordinate raids**
on, omit `size` to call on up to four nearby nests. Each sends healthy spare fighters,
gathers for longer trips and marches towards the same objective. Survivors return to
their own nests. The whole group uses one raid slot.

With default settings, expect **6–16 fighters**. If fewer than six are available, the
command explains why nobody left. Choose **Map → Bug Advanced → Admin raid size**
to change the total. A limit below six also lowers the minimum.
Below level 3 or with coordination off, the ordinary raid preset applies.

**Want a smaller party?** Use `/bug-advanced raid here size=2`. To scout before
committing the fighters, try `/bug-advanced scout here then=raid size=2 focus=wall`.

Watch for **one scout first**. Only after it returns with a suitable wall or gate
sighting can two fighters leave. If the scout dies, is recalled or loses its orders,
the follow-up is cancelled. The nest also checks the available defenders, raid slots
and recovery timers again. Your team and admin access must still match when it returns.

| What you want | Example |
| --- | --- |
| Send one scout without requesting an attack | `/bug-advanced scout here` |
| Scout an area, then raid a suitable target | `/bug-advanced scout 51 96 nauvis then=raid` |
| Mark the area around your character | `/bug-advanced raid here` |
| **Dynamic** · Scout a fortified wall and request a stronger raid | `/bug-advanced raid here siege focus=wall` |
| **Dynamic** · Skip reconnaissance and ask for up to 30 fighters | `/bug-advanced raid here immediate size=30` |
| **Dynamic** · Request 150% of the estimated party | `/bug-advanced raid here strength=150` |
| Check a specific area for exposed industry | `/bug-advanced raid 52 96 nauvis size=3 focus=industry` |
| Let a nest choose from recent reports | `/bug-advanced raid` |
| Use recent reports to challenge an isolated turret | `/bug-advanced raid focus=turret size=4` |
| Check mission phase, shared raid slots, local intelligence and aggression | `/bug-advanced status` |
| Check the active detection mode and prototype counts | `/bug-advanced compatibility` |
| List eligible units and roles, eight per page | `/bug-advanced species` or `/bug-advanced species 2` |
| See why a candidate was skipped | `/bug-advanced species ignored` or `/bug-advanced species ignored 2` |
| Check the species and owning team of a visible unit or nest under your cursor | `/bug-advanced inspect` |
| List configured teams, hostile targets and skipped entries | `/bug-advanced factions` |
| Check a separate AI team's mission | `/bug-advanced status force=red-hive` |
| Recall the manual party and cancel a pending attack | `/bug-advanced recall` |
| Show the in-game command guide | `/bug-advanced help` |

**Choose a location.** `here` marks where your character stands, even in remote view.
Use whole-tile `X Y` coordinates instead for the server console or RCON. The default
surface is your physical surface in-game or Nauvis on the server. Add a configured
surface name after coordinates, `status` or `recall`. Marks must be on generated terrain
and, for players, charted by their team.

**Choose a team.** Commands use `enemy` by default. To select [another managed team](#ai-teams),
put `force=name` **last** on `scout`, `raid`, `status` or `recall`. For example, if a mod
created `red-hive`, try `/bug-advanced scout here then=raid force=red-hive` on a test save.
Use `/bug-advanced recall force=red-hive` to bring that party back. Only one manual
mission can run on a surface at a time.

**Combine options.** Put the following options after the location in any order, before
`force=name`. A raid using an existing report also accepts `size` and `focus` without a location.

- `then=raid` uses only this scout’s report. A standalone scout can still inform
  automatic raids when those are enabled.
- `size` sets a ceiling for the whole raid including reinforcements. With scaling off,
  use 2–8 within the preset. Standard allows four. With scaling on, use 2 up to the
  configured maximum. The hive can send fewer if fighters are scarce.
- `siege` and `strength=25` through `strength=200` require dynamic scaling. Siege
  increases the estimate by half and always scouts a marked target. Use `strength`
  for a percentage instead of `size`. A set size overrides the siege estimate.
- `immediate` skips the scout at a marked location. Without a report, the hive
  starts from **Admin raid size**. The **Custom** pressure preset
  limits this starting estimate to **Fighters per raid**. Use `size` to request
  a different number with dynamic scaling. Choose either `immediate` or `siege`.
- `focus=wall` includes gates. `focus=industry` looks for facilities such as drills,
  furnaces and radars, plus rival nests for teams with wider targeting.
  `focus=turret` requires level 3 or higher and **Prioritise
  infrastructure**. Focus restricts the first target. Normal safety checks and
  follow-up tactics still apply.

**If nobody leaves**, use `/bug-advanced status` and check **Map → Bug Advanced**.
Intelligence must be at least 1. Scouts need **Send scouts**. Raids need **Enable raids**
and either scouts or patrols. With the default garrison of three,
a nest needs four free defenders for a scout or five for two fighters. Fighters need
at least 80% health. An ordinary automatic raid one fighter short gets one more
check after two seconds. Check `status` after a scout returns for any shortage.

A marked mission tries up to four ready nests, nearest first. Scouts use **Scout
distance** (64 tiles by default, capped at 32 on level 1). A marked `raid` can start
within 256 tiles, including its initial scout. Parties can turn back without a suitable
target within 12 tiles of the mark. Only one manual mission can run per surface.
Allow one game second between requests across the save. Recall leaves automatic
raids and Factorio’s own groups alone.

## How cover works

**Stone walls and closed gates block hostile vanilla spitter shots by default.**
Worm cover starts off. Change **Walls block spitter shots** and **Walls block worm shots**
independently under **Startup → Bug Advanced**.

- **At the wall** — Acid hits the barrier. Splash and pools can reach nearby equipment,
  so leave some space behind the wall.
- **At an opening** — A gate that opens or a wall that breaks before impact lets the
  shot through. Moving away after launch leaves the acid headed for the original aim point.
- **Behind allied walls** — Bugs can fire through their own team's walls. With natural
  cover enabled, a different allied team's wall can intercept the shot.

Cover also applies outside raids and at intelligence **0**.

## Combat settings

**Startup** changes affect supported units across teams and surfaces, including friendly
bugs. Restart Factorio after a change. The default **Combat stats** profile is **Unchanged**.

- **Unchanged** keeps the values supplied by Factorio and your other mods.
- **Hardened** sets unit and worm health to 150%, unit speed to 120%, spitter range to
  105%, spitter firing rate to 133% and worm range to 110%. Nest health stays the same.
- **Custom** lets you tune each of those values and nest health separately.
  100% keeps the original value.

<details>
<summary><strong>Optional startup rules</strong> · Modded cover, weapons, acid pools and movement</summary>

All of the following options start off.

| Option | What it changes |
| --- | --- |
| Include modded walls and gates | Adds variants with a solid player collision box. Open gates still let shots pass. |
| Include Shield Projector barriers | Active barriers can intercept selected shots. |
| Spitters can fire up close | Removes the preferred minimum distance for converted attacks. Weapon limits still apply. |
| Walls block rockets | Standard and explosive rockets can hit hostile cover. Blast damage can spread past it. |
| Shotguns ignore friendly targets | Standard and piercing pellets pass through friendly targets. |
| Extended projectile rules | Adds compatible bullets, shells, bombs and pellets. Turrets, nests and units can intercept shots. Modded rockets also need rocket cover. |
| Trees and rocks intercept shots | Natural obstacles and other teams can intercept compatible shots. Friendly shotgun protection still applies. |
| Hit airborne targets | Eligible shots can hit flying units, robots, aircraft and jetpack characters. |
| Acid pools | Choose damage to defences, factories, infrastructure, robots, airborne targets and nature separately. |
| Walk through trees / Walk over pipes | Characters and units can pass through selected obstacles. Ground vehicles keep normal collision. |
| Terrain and spider legs | Changes placement and collision rules involving water, landfill, trees, resources and spider legs. Test on a copy of an existing world first. |

Artillery, nuclear weapons, scripted payloads and projectiles with custom collision or
force rules are excluded from automatic conversion. Mod authors can mark individual
prototypes with `scb_ignore` or `cmo_ignore`.

</details>

## AI teams

**Using Toxic or Explosive Biters?** In **Settings → Mod settings → Map → Bug Advanced**,
enable **Species · Include supported modded bugs**. If the bugs belong to `enemy`,
leave **Additional AI teams** blank. The species and its owning team are separate choices.

For a mod that creates its own AI team, use these steps.

1. Hover a visible unit or nest and run `/bug-advanced inspect` as an admin. Check the
   owning force name and [species eligibility](#choose-which-bugs-to-manage).
2. Enter the exact force names in **Additional AI teams**, separated by commas.
   For example, `red-hive, blue-hive` works only if your save has teams with those names.
   Use up to 12 names and 512 bytes in total.
3. Run `/bug-advanced factions` to check each team's first eight hostile targets.
   Missing teams wait until created. Bug Advanced skips `player`, `neutral` and
   additional teams with any players, including offline players.

Each extra team can target any mutually hostile team, including rival nests. To give
`enemy` the same reach, enable **Let enemy target all hostile teams**.
Otherwise `enemy` targets only `player`. A team always ignores itself and `neutral`.
Friendship or a ceasefire in either direction blocks targeting. Bug Advanced never
creates teams or changes diplomacy.

Teams keep separate reports, recovery timers and evolution scaling on each surface.
They share the save's active mission limits and route budget. When a team loses a valid
opponent, it drops its current missions and scouts again to avoid using outdated reports.
Removing a team from the list releases its managed bugs. Factorio and other mods can
still issue their own orders.

## Compatibility

**Bug Advanced runs on its own.** On multiplayer servers, match mod versions and startup
settings across all clients. Peaceful mode pauses missions on that surface.

| Optional mod | How they work together |
| --- | --- |
| [Bug API](https://github.com/Killerdash445/BUG-API) | Bug Advanced skips reserved units and rechecks reservations during missions. It pauses recruitment if it cannot use the reservation interface. |
| [Bug Manager](https://github.com/Killerdash445/Bug-Manager) | Manager gets first choice of guards when a nest takes damage. Bug Advanced can recruit spare defenders. Sharing map information does not change diplomacy. Manager 4.0.1 itself requires Bug API 3.0.0 or later. |
| Space Age | Nauvis is included. You can add other eligible surfaces. Space platforms are skipped. |
| [Combat Mechanics Overhaul](https://mods.factorio.com/mod/combat-mechanics-overhaul) | Enabled Bug Advanced rules take priority on supported attacks. For worm shots to pass over walls, turn off worm cover in both mods. |

Existing groups and scripted attack orders keep control of their units. Other AI mods
can issue wander orders that look identical to native nest wandering. Use level **0**
if another mod needs exclusive control of defenders. Compatibility with Rampant and
Rampant Fixed has not been verified.

### Choose which bugs to manage

The default is **vanilla biters and spitters on Nauvis**. Choose your coverage under
**Mod settings → Map → Bug Advanced**. Existing saves keep their previous coverage.

| Recruitment | Map settings |
| --- | --- |
| Vanilla only | Leave both species switches off. |
| Supported families | Enable **Include supported modded bugs** for Cold, Toxic, Explosive and Armoured Biters, small through behemoth. |
| Automatic | Enable **Detect additional species**. This takes precedence and checks the actual offspring of each nest type, including supported families. |

**Trying a new enemy mod?** Test a save copy. Run `/bug-advanced compatibility` and
`/bug-advanced species ignored`. Use **Exclude species by unit name** or **Exclude species by nest name**
for exceptions. Enter exact prototype names, separated by commas. Exclusions work in
every mode. Affected missions end and raid recovery still applies.

Only free ground defenders from their own enemy nest can join. A listed species can
still be unavailable because of orders, health, garrison requirements or reservations.
Detection skips special movement, temporary units it can recognise and likely bosses.
**Include compatible bosses** is off by default. Names and health are imperfect clues,
so exclude any scripted encounter that needs exclusive control of its units.

<details>
<summary><strong>Adaptive roles, limits and guidance for mod authors</strong></summary>

**Adaptive combat roles** works with automatic detection. Fast units get priority for
scouting and flanking. Heavy units lead assaults and respond to calls for help. Ranged
and siege units support melee fighters. Coordinated siege units stage farther back.
The game still controls weapon use. Existing fighters keep their assigned roles.

Detection checks up to 256 eligible nest types, 512 unit types and 64 eligible types
per nest. Diagnostics retain up to 512 skipped entries and flag a limit in the summary.
The catalogue is shared between surfaces. **Log compatibility summary** writes counts
when the catalogue is rebuilt. It is off by default.

Mod authors can register an optional hint in `data-updates.lua`. Use an exact unit name
and one of `fast`, `melee`, `heavy`, `ranged` or `siege`. Use `ignore` for a unit or nest
to exclude it from recruitment in all modes. A role hint never bypasses eligibility.

```lua
local registry = data.raw["mod-data"] and data.raw["mod-data"]["scb-species"]
if registry then
  registry.data["my-acid-hunter"] = "ranged"
  registry.data["my-scripted-queen"] = "ignore"
end
```

</details>

**Combat changes are separate.** Automatic recruitment leaves weapon prototypes and
stats alone. Use the Startup controls for those changes.

| Goal | Setting | Coverage |
| --- | --- | --- |
| Apply combat rules | **Startup → Combat · Apply rules to modded bugs** | Supported Cold, Toxic and Explosive attacks and stats. Armoured Biters support stat changes. |
| Extend combat to compatible variants | **Startup → Additional species and bosses** | Also enable **Apply rules to modded bugs**. This switch alone never enables boss recruitment. |

For extra worlds, enter up to three exact names in **Map → Coverage · Additional surface names**,
separated by commas, for example `arena, frontier`. The surfaces must contain eligible nests.
The mod skips missing names and checks again when surfaces appear or change name.
Each surface has its own reports and alarms. Deployment limits are shared.
Pentapods, demolishers and custom forces are outside the scouting system.

<details>
<summary><strong>Switching from Combat Mechanics Overhaul</strong></summary>

Test a copy of your save. Remove Combat Mechanics Overhaul from that copy, then choose
the Startup options you want. Settings do not transfer automatically.

For a similar starting point, enable both acid cover options, **Walls block rockets**,
**Shotguns ignore friendly targets**, **Extended projectile rules**, **Hit airborne targets**
and **Spitters can fire up close**. Review movement, modded cover and species separately.
Check allied walls and important weapons before switching your server.

If you run both mods, **Unchanged** keeps existing stats. **Hardened** and **Custom**
replace recognised Combat Mechanics Overhaul multipliers on supported bugs to avoid
applying them twice. Disabling a Bug Advanced rule lets the other mod's rule apply.

</details>

## Upgrades and removal

- **Installing on an existing world** — Back up the save. Check Startup settings before
  loading, especially those affecting friendly units, placement and movement.
- **Updating** — Update `supreme-combat-bugs` in place. Saving with the mod removed first
  discards its saved state. If upgrading from before 1.2.1 with Combat Mechanics Overhaul,
  review which cover rules are enabled.
- **Updating to 1.6.8** — Living colonies start at activity **2** on existing saves.
  Search for `colony` on **Map** and choose **0** to keep the previous idle behaviour.
  Your existing raid limits, intelligence and personal alerts retain their saved values.
- **From 1.6.2 to 1.6.3** — Settings have moved. **Launch from reports** is now
  **Enable raids**. Your existing values, limits and personal alerts carry over.
- **From 1.6.1 to 1.6.2** — You can save during a raid. Stop the server, back up the
  save and replace the ZIP on the server and clients. Keep the mod enabled. Active
  parties resume with their remaining time and fighter limits. They break off if
  a target becomes friendly. Existing [team settings](#ai-teams), species settings
  and cooldowns carry over.
- **Dynamic raids** stay off unless you enabled them. For the new follow-up tactics,
  check **Exploit own breaches** and **Prioritise infrastructure**.
  Saves from before 1.6.0 keep the original `enemy` against `player` pairing.
- **Upgrading from before 1.5.5** — Existing levels and aggression settings carry over. The new
  switches take effect at level 4 or 5 when their prerequisites are enabled. Turn off
  **Hive intelligence** to keep sharing limited to one neighbour. Turn off **Advanced
  scouting** to keep the earlier scout sweep and report timing.
- **Upgrading from before 1.5.1** — Aggression starts at **100%** with scaling off. Active raids
  and recovery timers carry over. Ground hazard avoidance starts on. Admin commands
  without a size can now send larger parties. Add `size=4` for the old Standard cap.
- **Upgrading from before 1.5.0** — Automatic detection and boss recruitment start off.
  Your existing supported-family switch, active eligible missions and cooldowns carry over.
- **Upgrading from a 0.x preview** — The five named intelligence options from 0.3.0 map
  to levels 1–5 in order. Existing cooldowns continue and new options use their defaults.
- **Removing** — Set intelligence to **0**, let the simulation run briefly and save. Close
  Factorio or stop the server, remove the mod and reload. Orders already issued can finish
  and custom shots in flight can disappear. Damage and losses already incurred remain.

## Troubleshooting

| Symptom | Check first |
| --- | --- |
| No automatic raids | Use `/bug-advanced status` to check aggression is above 0% and recovery has ended. Turn on **Enable raids** and leave scouts or patrols on. Check for a fresh report, mutual hostility and peaceful mode being off. |
| A manual mission cannot start | Run `/bug-advanced status`. Check the [raid requirements](#admin-commands), selected surface and number of available fighters. |
| A party arrives and turns back | Mark a spot near an exposed structure. A dangerous approach, repaired wall or empty target area can end the attack. |
| No scout alerts | On the `player` force, enable **Enemy sightings** under **Per player**. The chunk must be visible live. Alerts mark the chunk centre at the time of sighting, at most once per game minute. |
| Spitters still damage buildings | Check splash and open gates. For modded enemies or walls, check the matching Startup switches. Custom attacks can use different rules. |
| A setting seems to have no effect | Check the required level, the Map and Startup tabs, and whether evolution scaling is overriding your chosen level. |

For a bug report, include the Factorio and Bug Advanced versions, affected surface,
relevant settings, other AI or combat mods, and steps to reproduce. Remove private server
details from logs before sharing them.

---

<p align="center">
  Created by <strong>Killerdash117</strong> ·
  <a href="supreme-combat-bugs/">Source</a> ·
  <a href="supreme-combat-bugs/changelog.txt">Changelog</a> ·
  <a href="#quick-start">Back to setup</a>
</p>
