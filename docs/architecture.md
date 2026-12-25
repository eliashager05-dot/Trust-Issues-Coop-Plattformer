# Architecture

## One tick

`CoopSimulation` is the only node that advances the game, always in this order, 120 times a second:

1. Each `CommandSource` returns a `PlayerCommand` (direction, jump, pull).
2. `Player.apply_command()` turns it into a velocity.
3. `Rope.apply_tension()` changes both velocities if the rope is tight.
4. `Player.move()` moves the body and handles collisions.

Godot then simulates the rope links and loose props.

## Where things live

| Folder | Job |
| --- | --- |
| `src/player` | Movement, input, movement numbers (`default_movement.tres`), looks |
| `src/rope` | Rope physics (`rope.gd`) and drawing (`rope_visual.gd`) |
| `src/audio` | Sounds, which only listen to signals of players and rope |
| `src/camera` | Orbit camera, one per player |
| `src/simulation` | The tick order above |
| `src/world` | Building blocks, props and decoration for levels |
| `src/game` | Connects level, players, cameras and UI; respawning |
| `src/net` | Online play, see below |
| `src/ui` | HUD and pause menu |
| `levels` | One scene per level, with a `Level` script on the root |

## The rope

The rope is 16 `RigidBody3D` capsules joined by `PinJoint3D`. They collide with the world, so the
rope drapes over floors and bends around ledges.

Players are `CharacterBody3D`. The physics engine cannot push those, so the joints alone would never
pull a player. `rope.gd` measures the length of the path through all links, and when it is longer
than the rope, it pulls each player along the direction the rope leaves them. That is why a rope over
a ledge works like a pulley. Up to `hard_limit` the pull is a spring; beyond it, the rope also cancels
all movement that would stretch it further.

`SpringJoint3D` from the brief does not exist in Godot 4, and the spring above takes its place.

### Pulling

While anyone pulls, `rope.gd` raises `reel` and moves the joints along the links, so all 16 links get
shorter together. No links are added or removed, which keeps the chain calm.

## Player states

`Player.state` is one of four:

- **NORMAL:** running, jumping, swinging.
- **TUMBLING:** no control. The capsule shrinks to a ball and bounces. Caused by hard landings, hard
  yanks, long falls or a partner landing on your head.
- **HANGING:** holding an edge of something in the world layer. A strong enough rope pull breaks the grip.
- **CLIMBING:** the short move from hanging to standing on top.

The floppy body you see during a tumble is `PlayerRagdoll`. It is decoration: its torso chases the
bouncing ball, and arms and feet dangle from the torso.

## Online play

Two machines, one of them hosts. `src/net` has the parts:

- `net_session.gd` (autoload `Net`): connecting, leaving and all RPCs.
- `online_sync.gd`: keeps both games in agreement. Exists only while playing online.
- `remote_command_source.gd`: on the host, plays back the friend's commands.
- `echo_command_source.gd`: on the friend's machine, repeats what the host was last seen doing.

Both machines run the whole simulation, rope links and ragdolls included, so those are never sent.
The friend sends numbered commands and reacts to their own at once. The host answers 40 times a second
with "after your command N, both players were here". The friend compares that with what they remember
of command N and corrects the present by part of the difference.

Only the host decides about falls and respawning. Loose props are sent 10 times a second.

## Levels

A level is a scene with a `Level` script on its root, built from `Block` and the parts in
`src/world/parts`. `levels/first_climb.tscn` is the real one, `levels/playground.tscn` is for tests.

- **MovingBlock** glides, swings on a chain or spins. Its pose is a function of `Level.clock`.
- **CollapsingBlock** drops shortly after somebody steps on it, and comes back.
- **PlateBlock** moves while a **PressurePlate** is held down.
- **BouncePad** throws players up. **Swatter** (wrecking ball or spinning bar) knocks them over.
- **Checkpoint** and **HiddenDuck** keep progress.

`CoopSimulation` calls `Level.advance()` before the players move and `Level.react()` after. Parts never
move by themselves, so online play only has to agree on the clock and on `Level.save_state()`.

## Physics layers

1 world, 2 players, 3 rope, 4 props, 5 ragdolls. Rope links ignore players and each other.
