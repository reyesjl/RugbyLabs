# RugbyLabs

## Ownership, permitted use and removal requests

RugbyLabs is a free, independent, noncommercial rugby project. **Please own a legitimate PC copy of Rugby 08 if you work with material from that game.** This project is not endorsed by or affiliated with EA or its licensors. Rugby 08 animations, models, textures and recordings belong to their respective rights holders. Ownership of a disc, attribution and free distribution do not grant permission to republish those works. EA’s public content policy excludes fan games and revivals of its older titles. [EA content policy](https://help.ea.com/en/articles/security-and-rules/ea-content-policy/) · [U.S. Copyright Office](https://www.copyright.gov/title17/92chap2.html#202)

The public source edition contains independently written gameplay systems, a procedural pitch and ball, and selected assets with documented redistribution terms. Please keep game archives, converted motion or meshes, commercial songs, press photography and builds containing them out of public contributions and downloads. Buying Rugby 08 is unnecessary for the public physics example. No permission to sell or redistribute third-party material is granted by this project. Individual third-party notices continue to apply. [Release research](docs/public-release.md) · [Audio credits](assets/audio/CREDITS.md) · [Input and whistle credits](assets/tutorial/CREDITS.md)

For original RugbyLabs code that I own, you may copy, modify and share it, including modified versions, for noncommercial development and playtesting. Keep this notice with copies. This permission covers only the rights I control.

**Rights holders:** If something here belongs to you, please identify the work and the affected file, commit or download. We’ll review it promptly and remove or replace the material where warranted. Use a repository issue for a public report or GitHub’s copyright channel for a formal notice. Please leave personal contact details out of public issues. [Contact the maintainer](https://github.com/reyesjl/RugbyLabs/issues/new) · [GitHub copyright reporting](https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy)

## Why build a rugby game?

The moment I want to get right is a two-on-one. You square up the defender, see their hips turn, give the pass and watch your mate run into the space you made. Rugby 08 got me hooked on that feeling. I started RugbyLabs to find out how much more control a modern game could give you over those few strides.

## Run it

Open `project.godot` in **Godot 4.7.2** and press **F5**. The public edition opens a kick-physics example on the procedural pitch. Press **G** to drive a grubber or **X** to chip and watch the same ball and turf response used in the prototype. Both inputs restart the ball at the same mark so you can compare successive kicks. You can also run `godot --path . res://examples/kick_physics.tscn` from the repository root.

The full development checkout opens the title menu. Choose **Game Modes → Practice → Freeplay** and talk to Coach Tama, or choose **Tutorial** for eight lessons from sprinting and scoring through goal kicking. The public repository contains the gameplay code for those modes. Playing them requires the character, animation, presentation and audio dependencies used during development. There is currently no public full-game download or one-step installer from a Rugby 08 disc. Play Now is disabled while sevens is being redesigned.

## What happens on the pitch

| System | What you control and what the simulation does |
| --- | --- |
| Running and defending | Ease the stick sideways to strafe. Push through to turn and accelerate. A hard cut costs speed. On defense you can sprint across in cover, then use jockey to square your shoulders to the runner before contact. |
| Passing and support | Hold the left or right trigger and release to pass. A close pop, a pass to the next runner and a charged skip suit different distances. Queue one pass while the ball travels. If you still hold the trigger at the catch, the new carrier keeps charging until you release. Nearby support adjusts its depth and can cut into space a defender has vacated. |
| Kicking and regathering | Chip over a shoulder, grubber along the grass, punt for territory or strike a drop goal. The kick can travel across your line of running. A grubber can roll end over end or catch its nose and pop up as it slows. Chase the actual ball, scoop it off the bounce, or carry your momentum into a timed high catch. |
| Contact | The game reads approach angle, reach and relative movement to choose a tackle. A chaser commits to a dive and can miss. With a timed fend or front bump, a shared contact pose carries the initial hit into a Godot ragdoll. A sidestep can send a committed defender the wrong way. |
| Team defense | A point defender tracks the carrier. Their neighbours protect the next channels and can take over as the ball moves. A defender with outside cover can press the receiver while the pass is airborne. A beaten line turns to chase, and an interception reverses possession. |
| Practice | Coach Tama sets up 1 v 1, 2 v 1, 3 v 2 and 7 v 5. He has original situational lines recorded with ElevenLabs. Kick him a catchable ball between drills and he’ll play kick-to-kick with you. |

## How it was built

RugbyLabs was built from scratch in Godot 4 with GDScript, with OpenAI Codex coding agents helping implement, test and document the systems. The controller determines travel, acceleration and possession. Animation supplies the visible strides, releases and impacts. For example, a running pass can animate the upper body while the feet continue the current stride. The contact system synchronizes the tackler and carrier, then hands control back to locomotion or physics.

For the development prototype we inspected Rugby 08 PC files using **OTools**, wrote motion decoding and conversion tools, and used **vgmstream** to inspect and decode sound. ChatGPT helped make the character appearances. We imported skinned GLBs on a compatible skeleton, separated the appearances from the motion bank, and gave each actor its own playback. That lets a winger and coach share running and catching clips while choosing different actions and gaze targets. [OTools](https://github.com/FIFAM-Mods/otools) · [vgmstream](https://github.com/vgmstream/vgmstream) · [Shared character playback](gameplay/characters/character_motion.gd)

## Help build it

| If you care about… | Start here | A useful first contribution |
| --- | --- | --- |
| Kicks and handling | [Ball physics](rugby_ball.gd), [passing](gameplay/ball/passing.gd) | Reproduce a bounce or a pass that feels wrong. Include your starting speed and the input you used. |
| Rugby decisions | [Connected defense](gameplay/defense/connected_defense.gd), [support runs](support_run.gd) | Describe a 2 v 1 or 3 v 2 where a runner took the wrong shoulder. Sketch where each player started. |
| Animation and contact | [Character playback](gameplay/characters/character_motion.gd), [tackle selection](front_tackle.gd) | Create an original run, catch or paired tackle. Mark foot plants, ball contact and release frames. |
| Teaching and accessibility | [Coach dialogue](practice_coach.gd), [controls](controller_guide.gd), [lessons](mode_catalog.gd) | Identify the first prompt or binding that confused you and what you expected to happen. |

Open an issue with the system and scenario in the title. For a gameplay report include the Godot version, input device, what you did, and what happened. For a code change, include the smallest replay that demonstrates the behaviour. Original replacement motion and rig-compatible characters are especially welcome because they bring the full training ground closer to a public playtest. [Contributor area labels](https://github.com/reyesjl/RugbyLabs/labels?q=area) · [Open issues](https://github.com/reyesjl/RugbyLabs/issues)
