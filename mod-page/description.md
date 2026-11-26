The days of nice and clean pavement are over. Walk in from the grass and your boots leave a trail. Cars, tanks,
spidertrons and enemies leave their marks too. Heavy pollution slowly darkens the concrete, and the plants
of the ground around your base creep back over the edges. Now Klaudia's
[Sweepbot](https://mods.factorio.com/mod/Sweepbot), the little robot vacuum that roams your floors, always has
something to clean.

> **Requires [Sweepbot](https://mods.factorio.com/mod/Sweepbot) by Klaudia.** Dirty Floors makes the dirt; Sweepbot
> cleans it up. The two are one pair: the in-game mod manager installs Sweepbot along with this mod.

![Left: the engineer walks in from the grass and a Sweepbot scrubs the trail. Right: plants grow back over a floor's edges, sped up, and Sweepbots scrub them away](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/intro.gif)

Dirt lands only on floors you build: stone path, concrete, refined concrete and other mods' floors. Every mark,
tint and plant below is dirt that Sweepbot finds and scrubs away.

## Dirty feet

Natural ground makes feet dirty. Walk onto a paved floor and you leave footprints for the next tiles, fainter
step by step, until your boots are clean. The longer you walked on grass, the longer the trail. Stepping on
an older print keeps your feet dirty, so busy paths stay marked. A print stays until a Sweepbot scrubs it.

## Vehicles

Cars leave tyre marks and tanks leave track marks. Their trails run twice as long as a player's.

![Car tyre marks and tank tracks on concrete](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/vehicles.gif)

A spidertron leaves a mark under each leg.

![Spidertron leg marks](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/spidertron.gif)

## Enemies

Biters and spitters on the attack leave clawed prints across your floors.

![A biter attack leaves a trail of claw prints](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/biters.gif)

On Gleba, stompers and strafers are heavy: every foot that lands cracks the floor around it. Wrigglers leave
small prints.

![Gleba stompers leave cracked footprints](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/stompers.gif)

On Vulcanus, a demolisher crawling over your floor leaves a broad, shattered track.

![A demolisher's shattered track on Vulcanus](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/demolisher.gif)

The floor itself is never damaged: cracks and tracks are dirt, and Sweepbot scrubs them away.

## Pollution and spores

Heavy pollution tints paved floors brown to near-black over time. The heavier the pollution, the darker and
faster it gets. On Gleba, heavy spores leave a green film instead. Sweepbot scrubs the tint off, and it builds
up again while the pollution stays.

![Pollution tint and spore tint building up, sped up](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/tint.gif)

## Regrowth

The grass, bushes and rocks of the ground beside a floor grow back onto it, edges first. Each planet grows its
own plants. Smog stops it: a polluted core goes dark while its clean edges turn green. Where no Sweepbot
sweeps, the edges fill up as thick as the ground beside them.

![Plants creep back over the floor's edges, sped up, then a Sweepbot scrubs them away](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/regrowth.gif)

## Every planet its own dirt

Mud on Nauvis and Gleba, ash on Vulcanus, mauve dust on Fulgora, slush on Aquilo. Feet keep the colour of the planet they last got
dirty on. Other mods' planets get brown.

![Footprints on Nauvis and Gleba, Vulcanus, Fulgora and Aquilo](https://raw.githubusercontent.com/Fitski/factorio-dirty-floors/master/mod-page/planets.png)

## Questions

**What can I change in the settings?**
Footprints on or off for players, vehicles and enemies; how far a dirty walker leaves prints (12 tiles by
default); how fast the pollution tint builds and how fast plants grow back (both in percent, 0 turns it off).

**Will this eat my UPS?**
No. The mod does a fixed amount of work per tick: on a huge base, dirt builds up slower instead of costing
more. Measured on a stress test map (Ryzen 7 9800X3D, script time per tick, averaged over 30 seconds):

| Load | Time per tick |
|---|---|
| Normal play (idle base, vehicles driving) | under 0.07 ms |
| Worst case (300 biters and 40 pentapods attacking, vehicles, a demolisher, heavy pollution) | under 0.19 ms |

A tick at 60 UPS has 16.7 ms.

**Can I add it to an existing save?**
Yes. It finds the vehicles, demolishers and floors already there.

**Does it work with modded floors and planets?**
Yes. Any floor a mod puts in the game's paved floor group gets dirty. Other mods' planets get brown prints, and the
pollution tint wherever they use the game's own pollution. Landfill, farm soil, ice platform and space platform floor stay
clean.

**Why is Sweepbot required?**
Dirty Floors only makes dirt. Klaudia's Sweepbot is the other half: its robot vacuums find the dirt and scrub it
away. Without it, your floors would only ever get dirtier.

**Why does a bot sometimes wait before it comes?**
A Sweepbot dock looks for dirt in rounds, with a pause between them. New dirt waits for the next round.

## About

Dirty Floors is my first mod. I designed it; Claude was my programming tool, not an autopilot: this mod is not
vibe-coded. I used VibeWise to actually learn while designing and building with Claude. The design follows UML
principles and my own setup of Matt Pocock's AI workflows. All marks were modelled in Blender together with
Claude, to my design.

## Credits

- The idea: bekaak, in the "Dirty floors!" thread on Sweepbot's discussion page.
- [Sweepbot](https://mods.factorio.com/mod/Sweepbot) by Klaudia (MIT): the robot vacuum this mod is built for.
  Dirty Floors is an extension of Sweepbot and ships none of its files.
- The marks were modelled in [Blender](https://www.blender.org).

License: MIT.
