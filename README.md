# Trust Issues

A chaotic 3D co-op platformer for two friends who share one rope and very little trust.
Built with Godot 4.8 and GDScript.

![Split screen view of the prototype](docs/images/stage-1.jpg)

**Status:** Stage 1, the core prototype. Two players, split screen, a physics rope and a short
course to abuse them on. No ragdolls, ledge grabbing, sound or online play yet.

## Play

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build, not .NET).
2. Open `project.godot` in Godot and press F5.

| | Blame (left half) | Excuse (right half) |
| --- | --- | --- |
| Move | WASD | Arrow keys |
| Jump | Space | Right Shift or Enter |
| Look | Mouse | J L I K |
| Gamepad | second pad | first pad |

R puts both players back at the start, F1 hides the help text and Esc pauses.

Two tricks worth knowing:

- **Haul:** if your partner dangles off a ledge, walk away from the edge.
- **Wall kick:** if you are the one dangling, press jump while touching the wall.

## Test

```sh
godot --headless --import --path .
godot --headless --fixed-fps 120 --path . res://tests/run_tests.tscn
```

Add `-- hang` to run only the tests with "hang" in their name.

See [docs/architecture.md](docs/architecture.md) for how the code fits together.
