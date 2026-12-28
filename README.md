<h1 align="center">
  <img src="docs/images/bug-advanced-banner.png" width="100%" alt="Bug Advanced">
</h1>

<p align="center">
  <strong>Enemy nests scout your perimeter, choose a weak point and decide when to retreat.</strong><br>
  <strong>1.3.1</strong> · Factorio 2.1.25+ in the 2.1 series · Requires only base Factorio · <a href="LICENSE">MIT</a>
</p>

[Quick start](#quick-start) · [Intelligence](#intelligence-and-settings) · [Raids](#how-raids-work) · [Admin commands](#admin-commands) · [Wall cover](#how-cover-works) · [Combat settings](#combat-settings) · [Compatibility](#compatibility) · [Upgrades and removal](#upgrades-and-removal)

## Quick start

1. Back up your save. Place `supreme-combat-bugs_1.3.1.zip` in your
   mods folder. Leave the ZIP intact.
2. Start with **Intelligence 3** and **Standard** raid pressure. Open
   **Settings → Mod settings → Map → Bug Advanced** to adjust them during play.
3. Under **Startup**, choose which acid shots walls and gates intercept. Spitter cover
   starts on and worm cover starts off. Changing either requires a restart.

| If you want to… | Change this |
| --- | --- |
| Get smarter raids at normal strength | Set intelligence to **4**, turn on **Raids · Plan breaches and adapt** and keep combat stats **Unchanged**. |
| See more coordinated attacks and reinforcements | Set intelligence to **4**. Keep automatic scaling off for a fixed level. |
| Let nests learn from recent losses | Set intelligence to **5** and leave **Learn from outcomes** enabled. |
| Keep the tactics and space out raids | Select **Relaxed** raid pressure. |
| Keep wall cover alone | Set intelligence to **0**. |
| Get personal scout warnings | Under **Per player**, set **Enemy sightings** to **Scouts only**. |

Bug Advanced needs no separate management panel. All shared settings use Factorio’s
normal permissions. On a server, use the same mod versions and startup settings on all clients.

## What the bugs do

- **Scouts** compare eight directions using local pollution and recent reports. They turn
  back after spotting activity or reaching their observation point. Losing a scout makes its
  route less attractive without telling the nest what happened there.
- **Patrols** visit up to three waypoints. They can relay a sighting to one nearby patrol
  and briefly pursue a character or vehicle. Leaving the patrol radius or escaping detection
  breaks pursuit. A spotted turret or heavy damage on the outward leg triggers a retreat.
- **Nests** learn details only when the bug gets home. Each keeps up to four reports for
  three minutes of game time. At level 4 or 5, one nest within 96 tiles can
  receive a less certain copy after a delay of at least ten seconds. Reports travel one hop.

Nests need pollution, an attack or recent intelligence and enough available defenders.
Peaceful mode pauses missions on that surface. A ceasefire or friendship in either direction
stops missions against the player force. Native expansion and ordinary raids continue to use
Factorio’s rules.

## Choose which bugs to manage

By default, the mod directs vanilla biters and spitters from standard enemy nests on Nauvis.
To expand coverage, open **Settings → Mod settings → Map → Bug Advanced**.

| Coverage setting | How to use it |
| --- | --- |
| **Include supported modded bugs** | Tick to include Cold, Toxic, Explosive and Armoured Biters when installed. Covers small through behemoth defenders at eligible nests. |
| **Additional surface names** | Enter exact names separated by commas, such as `arena, frontier`. Leave blank for Nauvis alone. |

The first three distinct, existing extra surfaces are used. Missing names are checked again
when surfaces appear or change name. Space platforms are skipped. Lists over 512 bytes
are ignored. Adding a surface never creates a planet, nest or unit. It must already have
eligible enemies. Pentapods, demolishers, custom forces and unrelated units are outside its scope.

**Each surface has its own scouting reports, alarms and raid recovery.** The scout, raid,
nest and route limits are shared across the save. Removing a name or turning off modded
bugs releases affected missions. A renamed surface must match the list to stay active.

## How raids work

1. **Pick a target.** For automatic raids, a scout or patrol must bring a report home. The nest weighs the
   value of exposed buildings, weak walls and gates against distance, wall layers and
   nearby turrets. It needs at least two healthy idle fighters beyond its garrison.
   A fresh, complete sighting replaces older targets within the scout’s view. A scout
   that finds an empty site can stop the nest sending another party there.
2. **Get into position.** When scouts confirm a less guarded side, three or more fighters
   can split between the front and a flank. Spitters aim to stop farther back. The front
   group checks the target again. Repairs or new crossfire can change their decision.
3. **Fight or fall back.** Bugs making progress can press on despite losses. During a
   long fight, a nest can send help if spare defenders have time to reach the fight.
   Stalled parties retreat. An attack on the nest can recall the party.
4. **Use the opening.** After breaking a wall or gate, a healthy party can strike one
   exposed building within nine tiles behind the breach. It needs a clear approach and
   no visible turrets. This follow-up ends within 20 game seconds of first contact.
5. **Return home.** Survivors can retrace a bend on the way back. They wait briefly at
   each waypoint so the nest can register their return before they resume wandering.
   The nest and areas within 64 tiles of the planned target, breach and follow-up enter recovery.

**New in 1.2 · Plan breaches and adapt** is optional under **Map → Bug Advanced**.
At level 3, nests prefer healthy fighters and mix melee and ranged bugs when available.
With **Prioritise infrastructure** on, a scout who sees a radar or roboport behind
one thin wall gives the nest a reason to choose that wall over another weak section.

At levels 4 and 5 a single nest can switch targets once. If the target vanishes before
contact, the party checks nearby walls and buildings. If you keep repairing a wall,
it can switch to one with at least 25% less health. The repair response also needs
**Leave stalled fights early**. A local sighting, no visible turrets, no casualties
and a target within six tiles are required. A new target never resets the time limit.
Late reinforcements head home while the rest of the party can keep fighting.

**How to counter a raid** — Intercept scouts, repair weak sections and cover likely openings.
Bugs can see turrets close to them. They cannot inspect ammunition or electricity, so an
empty turret can still discourage a raid.

## Admin commands

**To test your defences**, stand near a wall or an exposed machine and enter
`/bug-advanced raid here`. A party walks towards that spot and looks for a safe
structure to attack. The mark stays where you placed it, even if you move.

| Command | Result |
| --- | --- |
| `/bug-advanced raid` | Try a raid immediately using a recent scout or patrol report. |
| `/bug-advanced raid here` | Send a party to your physical location without waiting for a report. |
| `/bug-advanced raid 52 96 nauvis` | Mark an area using whole-tile X and Y coordinates. The surface name is optional. |
| `/bug-advanced status` | Show the manual raid’s phase and how many shared raid slots are in use. |
| `/bug-advanced recall` | Send the manual party home. Other raids keep their orders. |
| `/bug-advanced help` | Show the command list. |

The in-game console uses your physical surface, even in remote view. The server console
and RCON default to Nauvis and need coordinates for an area raid. You can append a
configured surface name to coordinates, `status` or `recall`. Players can mark only
generated areas charted by their team.

**If nobody leaves**, check **Map → Bug Advanced**. Intelligence must be at least 1,
with raids and either scouts or patrols enabled. A marked raid tries up to four ready
nests within 256 tiles, nearest first. It needs at least two healthy free fighters
beyond the garrison. No extra bugs spawn.

Only one manual raid can run per surface. Attempts share a one-second interval across
the save. Normal raid limits, recovery, reservations, peaceful mode and diplomacy still
apply. Fighters can turn back if they see no suitable structure within 12 tiles of
the mark or the attack becomes too dangerous.

## How nests cooperate

**Joint raids start at level 4.** Two nests within 96 tiles can act on the same delivered
sighting when their approaches are far enough apart and the travel distances are similar.
They wait for fighters from both sides before striking. Each nest keeps its own defenders.
Both share one fighter cap, one raid slot and one recovery timer. Survivors return to their
own nest. An alarm at either nest can recall the whole party.

**A nest under attack can request one guard.** A neighbouring nest can send an idle patrol
defender if it can spare one. The guard walks over, briefly pursues a nearby player or vehicle
and returns home. It uses a scout and patrol slot. Switching off patrols or assistance recalls it.

**At level 5, experience affects future decisions.** A successful breach can attract another
scout. Repeated losses make the same approach less appealing. A nest remembers the direction
of a lost scout without learning what killed it. Recent outcomes can reach one nearby nest at
reduced weight. Old results fade, and another raid still needs a fresh report.

## Intelligence and settings

**Intelligence** changes how the enemy chooses and approaches targets. Higher levels build
on lower ones. You can change the number while playing.

| Level | Behaviour |
| ---: | --- |
| 0 | Release managed units and leave enemy decisions to Factorio. Startup combat settings stay active. |
| 1 | Check nearby weak points, avoid unsafe fights and retreat. Scout and patrol destinations are limited to 32 tiles from home. |
| 2 | Use full scouting distances, patrol circuits, short pursuits, local detours and combat positioning. Give less weight to older sightings. |
| **3** | **Default.** Compare defences, coordinate attacks, flank and exploit breaches. |
| 4 | Share sightings, mount joint raids, send reinforcements and assist neighbouring nests. |
| 5 | Adapt scouting routes and target choices to earlier successes and losses. |

### Combat settings

Under **Map → Bug Advanced**, the six **Combat** switches start on. These affect missions
organised by Bug Advanced. The game still controls ordinary attack groups.

| Switch | From level | Effect |
| --- | ---: | --- |
| Find clear shots | 2 | A raiding spitter can sidestep a blocked shot when Bug Advanced handles its acid. |
| Spread crowded biters | 2 | A biter caught behind another can approach from a different angle. |
| Use nearby openings | 3 | If a neighbouring wall disappears during a fight, a strong party can switch to one exposed building. Rebuilding the wall before the check blocks the switch. |
| Leave stalled fights early | 1 | Retreat after four seconds without progress. From level 3, major repairs can also force a retreat. Off disables the repair response and restores the six-second limit. |
| Break off long chases | 2 | Patrols and guards stop chasing when a target moves more than six tiles from first contact. Normal sight, territory and time limits always apply. |
| Send wounded raiders home | 1 | Raiders at 30% health or lower head home during combat. The nest cannot reuse their slots to send more fighters. |

**Repairs can turn a raid around.** If a wall started the fight at 200 health and fell
to 80, repair it to 110. Keep it there or higher for at least 1.5 game seconds and
the party normally withdraws on its next check. With planning enabled, it can
try a weaker section first. The threshold is 15% of the target’s starting
health above its lowest point in that fight. At levels 4 and 5, these repairs also
hold back reinforcements if enabled.

**Two ways through a wall.** Turn on **Raids · Exploit own breaches** for a follow-up after
a party breaks its target. **Combat · Use nearby openings** lets it use a different opening
within four tiles while that target still stands. Each raid gets at most one follow-up.
A repaired gap, visible turret or weakened party can prevent it.

### Colony settings

| Map setting | Default | What it controls |
| --- | --- | --- |
| Share local reports | On | From level 4, relay sightings and enable joint raids when both coordination and flanking are on. |
| Assist nearby nests | On | From level 4, respond to a nearby alarm if patrols are enabled. |
| Learn from outcomes | On | At level 5, use previous results when choosing approaches. Turning this off clears learned outcomes. |
| Memory | 10 min | Keep up to eight raid results per nest for 1–30 game minutes. Scout reports still last three minutes. |
| Scale with evolution | Off | Read enemy evolution on each selected surface every ten game seconds. Manual level 0 always stops management. |
| Automatic minimum / maximum | 1 / 5 | Limit automatic levels. If the minimum exceeds the maximum, the maximum wins. |

With scaling on, intelligence rises from 1 to 5 as evolution reaches **20%, 40%, 60% and 80%**.
Scaling leaves evolution, raid pressure, health and damage unchanged. Set a fixed level by
turning scaling off.

### Raid tactics

The original five switches start on. Turn on planning separately.

| Map setting | Level | What it allows |
| --- | ---: | --- |
| Prioritise infrastructure | 3 | Weigh power, roboports, radar and production sites. A strong party can challenge a lone turret. |
| Coordinate attacks | 3 | Wait for both approaches and give crowded fighters time to retry. |
| Flank defences | 3 | Approach from the less guarded side. Smaller parties take one route. |
| Exploit own breaches | 3 | Attack one building behind a fresh opening before withdrawing. |
| Send reinforcements | 4 | Send up to two spare fighters from the same nest in one wave. |
| Plan breaches and adapt | 3 | **Off by default.** Mix fighters and weigh what lies beyond a wall. From level 4, allow one local change of target. |

**The raid limit includes everyone sent.** On Standard, a party that sends three fighters
can send at most one more, even if a fighter dies. Reinforcements walk from home and
respect the garrison. They share the original raid slot and recovery timer.

**How movement works.** Factorio handles walking and collisions. Bug Advanced checks short
stretches of terrain and weighs known turret positions. Nearby raiders of the same type can
share a waypoint. From level 3, a party waits up to three game seconds for two thirds of
its fighters to reach sight range. If too few arrive, the party withdraws.

With recovery enabled at level 2 or higher, a stuck bug can try a small correction,
a wider detour, a fresh direct route and a final approach from another side. A failed
outbound leg leads to withdrawal. A failed trip home ends the assignment. Dense defences and isolated islands can still prevent a crossing.

**Raid pressure** controls deployment size and pacing. It leaves damage, health and evolution
unchanged. Recovery starts when the last member leaves the mission.

| Pressure | Fighters per raid | Minimum recovery | Simultaneous raids across the save |
| --- | ---: | ---: | ---: |
| Relaxed | Up to 3 | 5 min | 1 |
| **Standard** | **Up to 4** | **3 min** | **2** |
| Intense | Up to 6 | 2 min | 3 |
| Custom | Set a cap of 2–8 | 1–30 min | 1–4 |

Lowering the fighter cap also limits unsent reinforcements. Returning parties still count
towards the raid limit. Existing recovery timers keep their original duration.
**Raids · Launch from reports** starts on. Switch it off to recall them and keep reconnaissance running.

### Other Map settings

| Setting | Default | What it controls |
| --- | --- | --- |
| Send scouts | On | Outbound observation trips |
| Patrol nest approaches | On | Patrol circuits and short pursuits |
| Scout distance | 64 tiles | Distance to the observation point |
| Patrol radius | 32 tiles | Patrol waypoints and pursuit boundary |
| Defenders to keep at home | 3 | Eligible defenders the mod must leave behind when recruiting |
| Active scouts and patrols | 12 | Shared limit across all selected surfaces, including return trips |
| Compare routes | On | From level 2, check obstacles and known danger and remember the way home |
| Recover stuck bugs | On | From level 2, try up to four corrections per leg independently of route comparison |
| Route checks per 10 ticks | 3 | Share 1–8 checks across journeys and combat positioning. At most one fighter checks positions per update |

Lowering the cap allows existing trips to finish. Turn scouts and patrols off together to
release all managed bugs and clear scouting reports. Raid recovery timers remain in effect.
Startup combat settings remain independent.

Under **Per player**, choose **Enemy sightings** to receive scout alerts or include patrols.
Alerts start off. Each message marks the centre of a currently visible chunk, with at most
one message per game minute. The location is a snapshot and does not track the unit.

## How cover works

**Walls block spitter shots** and **Walls block worm shots** are separate Startup settings.
Each applies to all forces and surfaces for the four supported vanilla sizes. Restart after changing them.

| Situation | Outcome |
| --- | --- |
| A covered attack hits a hostile stone wall or closed gate | Acid hits the wall and forms a pool at the impact point. |
| A gate opens or the wall breaks before the shot reaches it | The opening lets the shot through. |
| A spitter or worm fires over its own or an allied wall | Same-team shots pass through. With natural cover on, a different allied team can intercept the shot. |
| A target moves away after launch | Acid lands at the original aim point. |

**Leave room behind walls.** Splashes and secondary explosions can reach past the point
of impact. A wall stops the incoming shot. It cannot contain the whole explosion.

### Modded cover

In **Settings → Mod settings → Startup → Bug Advanced**, select the attacks to block,
then choose the extra walls and creatures in your pack. Restart Factorio after making changes.

| Option | Effect |
| --- | --- |
| **Include modded walls and gates** | Adds wall and gate variants with a solid player collision box. Open gates let shots pass. |
| **Include Shield Projector barriers** | Active barriers can intercept the selected shots. Ordinary vehicles keep their own collision rules. |
| **Include supported modded bugs** | Applies the selected combat settings to small through behemoth Cold, Toxic and Explosive Biters. Armoured Biters support stat changes. |

The **Map** option for modded bugs controls which nests can scout and raid. The **Startup**
option controls combat even for units outside managed raids. Both are off by default.
Supported modded shots aim at the ground and keep the original impact effects. Secondary
streams, splash and clouds still follow their own rules.

Enable **Additional species and bosses** alongside **Include supported modded bugs**
to extend combat changes to compatible variants such as Cold, Toxic and Explosive
Mothers and Leviathans. Bosses stay outside the scouting and raid recruitment pool.
**Spitters can fire up close** removes the preferred minimum distance for converted
attacks. Weapon limits still apply.

## Combat settings

These **Startup** settings apply across teams and surfaces, including friendly bugs.
All new switches start off. Intelligence and raid pressure still have their own Map settings.

| Setting | What changes |
| --- | --- |
| **Walls block rockets** | Standard and explosive rockets collide with hostile cover. Same-team cover lets them through. Blast damage can still reach nearby allies. |
| **Shotguns ignore friendly targets** | Standard and piercing pellets pass through friendly targets on their way to an enemy. |
| **Extended projectile rules** | Adds compatible rounds, shells, bombs, bullets and pellets. Turrets, nests and units can intercept supported shots. Modded rockets also need rocket cover. |
| **Trees and rocks intercept shots** | Natural obstacles stop compatible shots. A different allied team can also intercept them. Protected shotgun pellets still ignore friendly targets. |
| **Hit airborne targets** | Allows eligible shots to hit flying units, robots, aircraft and jetpack characters. |
| **Acid pools** | Choose defences, factory buildings, ground rails and circuits, robots, or other airborne targets independently. The nature option splashes trees once when the pool forms and damages rocks while it lasts. |
| **Walk through trees / Walk over pipes** | Choose either obstacle for characters and units. Ground vehicles still collide with standard trees and pipes. |
| **Terrain and spider legs** | Adds placement restrictions for ordinary water, landfill, trees, resources and solid spider legs. Custom fluids such as Maraxsis saline water keep their own item rules. Test on a copy before changing an established world. |

Artillery, nuclear weapons, scripted payloads and projectiles with their own collision
or force rules are deliberately excluded from automatic conversion. A mod can opt out
individual prototypes with `scb_ignore` or `cmo_ignore`.

### Combat stats

| Profile | Effect |
| --- | --- |
| **Unchanged** | Keeps the stats supplied by the game and installed mods. This is the default. |
| **Hardened** | Sets unit and worm health to 150%, walking speed to 120%, spitter range to 105%, spitter firing rate to 133% and worm range to 110%. Nest health stays unchanged. |
| **Custom** | Adjust each of those values and nest health separately. 100% keeps the original value. |

**Switching from Combat Mechanics Overhaul?** Back up the save and test a copy first.
Remove the other mod from the copy, then select the Startup options you want.
For a similar starting point, enable both acid cover options, **Walls block rockets**,
**Shotguns ignore friendly targets**, **Extended projectile rules**, **Hit airborne targets**
and **Spitters can fire up close**. Choose **Hardened** for tougher enemies. Add the two
walking options and terrain rules if desired. Select modded cover and species to suit
your pack. Leave the pool options off unless you want extra acid damage.

This setup approximates the other mod's defaults. Settings are never imported from another
mod. Check allied walls, movement and important weapons before switching your server.

## Upgrades and removal

**Existing world** — Back up your save and keep the same mod ID, `supreme-combat-bugs`.
Upgrade in place. Removing the old version and saving without it first discards the mod’s
saved state. Extra surfaces, modded species and evolution scaling are opt-in.

**Upgrading from 1.0.0–1.2.1** — Your cover and AI settings carry over. If Combat Mechanics
Overhaul is installed, review **Startup** before restarting. Since 1.2.1, selected
combat rules that previously stayed inactive can take effect. Keep **Unchanged** to retain existing stats.

**Coming from a 0.x preview** — Bug Advanced reads the earlier save formats directly.
The five named intelligence choices from 0.3.0 convert to levels 1 through 5 in order.
Existing cooldowns keep their original duration. New options use their defaults.
Keep a backup if you need to go back to an older version.

**To remove** — Set intelligence to **0**, let the simulation run for a moment and save.
Stop the server or close the game, remove the mod and reload. Direct removal can leave a
native order running until it finishes. Custom shots in flight can disappear. Damage and
losses that already happened remain.

## Compatibility

**Base Factorio is the only requirement.** Space Age, Bug API and Bug Manager are optional.

| Installed alongside Bug Advanced | How they work together |
| --- | --- |
| Bug API | Scouts and raids skip reserved bugs. Bug Advanced rechecks reservations during missions and pauses recruitment if the API is incompatible. |
| Bug Manager and Bug API | Bug Manager gets the first chance to assign guards when a nest is damaged. Bug Advanced can recruit spare defenders. Bug Manager 4.0.1 requires Bug API 3.0.0 or later. |

Bug Advanced directs the **enemy** force against **player** while they are hostile.
Sharing map information in Bug Manager does not change diplomacy. A ceasefire stops
Bug Advanced missions. Combat settings such as wall cover still apply to supported
attacks regardless of team.

- **Combat Mechanics Overhaul is optional.** Bug Advanced applies its enabled rules after
  the overhaul on supported attacks. Turning off a Bug Advanced rule leaves the overhaul
  free to apply its own rule. For example, disable worm cover in both mods if you want
  unblocked worm shots.
- **Unchanged** keeps other mods’ stats. **Hardened** and **Custom** replace recognised
  Combat Mechanics Overhaul multipliers on supported bugs. They apply once.
- Other mods can change attacks and collision rules. Bug Advanced checks each supported
  attack separately and skips incompatible replacements. Jetpack, Shield Projector and all
  supported creature mods are optional.
- Factorio handles movement and projectile collisions. Scouting uses a bounded schedule,
  tracks up to 192 nests across all selected surfaces and runs one mission per nest. The mod checks one party every
  ten ticks. It leaves native raids outside its deployment limits.
- Bug Advanced can interrupt normal nest wandering for its own missions. A passing
  Factorio attack group no longer prevents a nest from recruiting spare defenders.
  Existing groups keep their orders. Nearby scripted attacks still block recruitment
  for a new raid.
- Other mods can issue wander orders identical to Factorio’s. Set intelligence to **0**
  if another AI mod needs exclusive control of nest defenders.

Do not assume two enemy AI mods can direct the same defenders safely. Rampant and Rampant
Fixed have not been validated with this release.

## Troubleshooting

**No new raids?** Check the selected surface, enemy hostility, peaceful mode and intelligence
level. Leave scouts or patrols enabled. A nest needs a delivered report, enough spare
defenders and an area outside its recovery period. Losing a scout can prevent a raid.

**Still seeing acid damage?** Check who controls the attack and whether splash reached your
buildings. Custom spitters can use a different attack.

When reporting a problem, include the game and mod versions, affected surface, relevant
settings and steps to reproduce. Remove private details from any shared logs.

[Changelog](supreme-combat-bugs/changelog.txt) · [Mod source](supreme-combat-bugs/) · Killerdash117
