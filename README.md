<h1 align="center">
  <img src="docs/images/bug-advanced-banner.png" width="100%" alt="Bug Advanced">
</h1>

<p align="center">
  <strong>Enemy nests scout your perimeter, choose a weak point and decide when to retreat.</strong><br>
  0.6.0 · Private preview · Factorio 2.1.25+ in the 2.1 series · <a href="LICENSE">MIT</a>
</p>

**Start with intelligence 3 and Standard raid pressure.** For longer breaks between raids,
try Relaxed pressure. To try every new tactic, set intelligence to **5** in
**Settings → Mod settings → Map → Bug Advanced**. Keep automatic scaling off for a fixed level.

Bug Advanced runs on base Factorio alone. Existing saves use the same mod ID,
`supreme-combat-bugs`. You can use it without Bug Manager, Bug API or Space Age.

[Levels and settings](#configure-the-preview) · [Raids](#how-raids-work) · [Colony cooperation](#how-nests-cooperate) · [Spitter cover](#how-cover-works) · [Install or remove](#try-the-preview)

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

This preview covers vanilla biters and spitters attached to standard enemy nests on Nauvis,
opposed to the default player force. Nests need pollution, an attack or recent intelligence
and enough available defenders. Quiet regions may stay quiet. Peaceful mode and ceasefires
suspend these missions. Native expansion, ordinary raids and diplomacy keep their own rules.

## How raids work

1. **Pick a target.** A scout or patrol must bring a report home. The nest weighs the
   value of exposed buildings, weak walls and gates against distance, wall layers and
   nearby turrets. It needs at least two healthy idle fighters beyond its garrison.
2. **Get into position.** When scouts confirm a less guarded side, three or more fighters
   can split between the front and a flank. Spitters aim to stop farther back. The front
   group checks the target again. Repairs or new crossfire can change their decision.
3. **Fight or fall back.** Bugs making progress can press on despite losses. During a
   long fight, a nest can send help if spare defenders have time to reach the fight.
   Stalled parties retreat. An attack on the nest can recall the party.
4. **Use the opening.** After breaking a wall or gate, a healthy party can strike one
   exposed building within nine tiles behind the breach. It needs a clear approach and
   no visible turrets. This follow-up ends within 20 game seconds of first contact.
5. **Return home.** Survivors can reuse a bend they walked on the way out. The nest and
   areas within 64 tiles of the planned target, breach and follow-up enter recovery.

**How to counter a raid** — Intercept scouts, repair weak sections and cover likely openings.
Bugs can see turrets close to them. They cannot inspect ammunition or electricity, so an
empty turret can still discourage a raid.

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

## Configure the preview

**Intelligence** changes how the enemy chooses and approaches targets. Higher levels build
on lower ones. You can change the number while playing.

| Level | Behaviour |
| ---: | --- |
| 0 | Release managed units and leave enemy decisions to Factorio. Spitter cover stays independent. |
| 1 | Check nearby weak points, avoid unsafe fights and retreat. Scout and patrol destinations are limited to 32 tiles from home. |
| 2 | Use full scouting distances, patrol circuits, short pursuits and local detours. Give less weight to older sightings. |
| **3** | **Default.** Compare defences, coordinate attacks, flank and exploit breaches. |
| 4 | Share sightings, mount joint raids, send reinforcements and assist neighbouring nests. |
| 5 | Adapt scouting routes and target choices to earlier successes and losses. |

### Colony settings

| Map setting | Default | What it controls |
| --- | --- | --- |
| Share regional intelligence | On | From level 4, relay sightings and enable joint raids when both coordination and flanking are on. |
| Assist nearby nests | On | From level 4, respond to a nearby alarm if patrols are enabled. |
| Adapt to raid outcomes | On | At level 5, use previous results when choosing approaches. Turning this off clears learned outcomes. |
| Outcome memory | 10 min | Keep up to eight raid results per nest for 1–30 game minutes. Scout reports still last three minutes. |
| Scale intelligence with evolution | Off | Read enemy evolution on Nauvis every ten game seconds. Manual level 0 always stops management. |
| Automatic minimum / maximum level | 1 / 5 | Limit automatic levels. If the minimum exceeds the maximum, the maximum wins. |

With scaling on, intelligence rises from 1 to 5 as evolution reaches **20%, 40%, 60% and 80%**.
Scaling leaves evolution, raid pressure, health and damage unchanged. Set a fixed level by
turning scaling off.

### Raid tactics

All five switches start on. Each takes effect at its listed intelligence level or higher.

| Map setting | Level | What it allows |
| --- | ---: | --- |
| Prioritise infrastructure | 3 | Weigh power, roboports, radar and production sites. A strong party can challenge a lone turret. |
| Coordinate attacks | 3 | Wait for both approaches and give crowded fighters time to retry. |
| Flank defences | 3 | Approach from the less guarded side. Smaller parties take one route. |
| Exploit breaches | 3 | Attack one building behind a fresh opening before withdrawing. |
| Send reinforcements | 4 | Send up to two spare fighters from the same nest in one wave. |

**The raid limit includes everyone sent.** On Standard, a party that sends three fighters
can send at most one more, even if a fighter dies. Reinforcements walk from home and
respect the garrison. They share the original raid slot and recovery timer.

**How movement works.** Factorio handles walking and collisions. Bug Advanced checks short
stretches of terrain and weighs known turret positions. Nearby raiders of the same type can
share a waypoint. From level 3, a party waits up to three game seconds for two thirds of
its fighters to reach sight range. If too few arrive, the party withdraws.

With recovery enabled at level 2 or higher, a stuck bug can try a small correction, a wider detour, a fresh direct route and a final
approach from another side. A failed outbound leg leads to withdrawal. A failed trip home
ends the assignment. Dense defences and isolated islands can still prevent a crossing.

**Raid pressure** controls deployment size and pacing. It leaves damage, health and evolution
unchanged. Recovery starts when the last member leaves the mission.

| Pressure | Fighters per raid | Minimum recovery | Simultaneous raids on Nauvis |
| --- | ---: | ---: | ---: |
| Relaxed | Up to 3 | 5 min | 1 |
| **Standard** | **Up to 4** | **3 min** | **2** |
| Intense | Up to 6 | 2 min | 3 |
| Custom | Set a cap of 2–8 | 1–30 min | 1–4 |

Lowering the fighter cap also limits unsent reinforcements. Returning parties still count
towards the raid limit. Existing recovery timers keep their original duration.
**Launch raids from reports** starts on. Switch it off to recall them and keep reconnaissance running.

### Other Map settings

| Setting | Default | What it controls |
| --- | --- | --- |
| Send scouts | On | Outbound observation trips |
| Patrol nest approaches | On | Patrol circuits and short pursuits |
| Scout distance | 64 tiles | Distance to the observation point |
| Patrol radius | 32 tiles | Patrol waypoints and pursuit boundary |
| Keep defenders near each nest | 3 | Eligible defenders the mod must leave behind when recruiting |
| Maximum active scouts and patrols | 12 | Shared limit across Nauvis, including return trips |
| Compare local routes | On | From level 2, check obstacles and known danger and remember the way home |
| Recover stuck bugs | On | From level 2, try up to four corrections per leg independently of route comparison |
| Route checks per 10 ticks | 3 | Share 1–8 checks across all active trips. Lower this to spend less time comparing routes |

Lowering the cap allows existing trips to finish. Turn scouts and patrols off together to
release all managed bugs and clear scouting reports. Raid recovery timers remain in effect.
The startup option for spitter cover remains independent.

Under **Per player**, choose **Enemy sightings** to receive scout alerts or include patrols.
Alerts start off. Each message marks the centre of a currently visible chunk, with at most
one message per game minute. The location is a snapshot and does not track the unit.

## How cover works

| Situation | Outcome |
| --- | --- |
| Small, medium, big or behemoth spitter fires through a hostile wall | Acid hits the wall and forms a pool at the impact point. |
| A gate opens or the wall breaks before the shot reaches it | The opening lets the shot through. |
| A spitter fires over its own or an allied wall | The shot passes through friendly cover. |
| A target moves away after launch | Acid lands at the original aim point. |

**Leave room behind walls.** Splash and acid pools can still reach nearby structures.
Keep vulnerable equipment back from the front line.

## Try the preview

1. Back up your save. Put `supreme-combat-bugs_0.6.0.zip` in the Factorio mods folder.
2. Open **Settings → Mod settings → Startup → Bug Advanced**.
3. Leave **Walls block spitter shots** enabled and restart. In multiplayer, use the same
   build and startup settings on the server and clients.

**Upgrading from 0.5.0** keeps your level, active assignments and recovery timers. The new
settings apply to eligible nests. Automatic scaling starts off.

**Upgrading from 0.4.0** keeps your level, reports and recovery timers. Parties already
in the field finish without adding a siege target or calling reinforcements.

**Upgrading from 0.3.0** preserves the previous intelligence selection. Basic becomes 1,
Observant 2, Tactical 3, Strategic 4 and Adaptive 5. A save with Adaptive selected will
therefore start at 5. Existing reports, raid cooldowns and compatible trips carry over.

**To remove the mod**, back up your world, set intelligence to 0 and let the simulation run
for a moment. Save, close the game or stop the server, remove the mod and reload. Direct
removal can leave a native command running until it finishes. Custom shots in flight can
disappear. Damage and losses that already happened remain.

## Compatibility

- If Combat Mechanics Overhaul handles spitter blocking, Bug Advanced defers to it.
  Disabling that mod can also change unrelated combat rules. Test the switch on a copied save.
- The preview targets the standard acid attacks, stone walls and gates. Worms, custom
  spitter species and modded wall types keep their own rules. A replaced attack can be
  skipped independently of the other sizes.
- Factorio handles movement and projectile collisions. Scouting uses a bounded schedule,
  tracks up to 192 nests and runs one mission per nest. The mod checks one party every
  ten ticks. It leaves native raids outside its deployment limits.
- Existing groups and unrelated orders are left alone. A mod issuing the same short wander
  command as Factorio to a nest defender can be indistinguishable from native behaviour.
  Disable scouting and patrols if another AI mod needs exclusive control of these units.

Do not assume two enemy AI mods can direct the same defenders safely. Rampant and Rampant
Fixed have not been validated with this preview.

[Changelog](supreme-combat-bugs/changelog.txt) · [Mod source](supreme-combat-bugs/) · Killerdash117
