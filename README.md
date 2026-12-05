# RugbyLabs

## Ownership, permitted use and removal requests

RugbyLabs is a free, independent, noncommercial rugby project. **Please own a legitimate PC copy of Rugby 08 if you work with material from that game.** This project is not endorsed by or affiliated with EA or its licensors. Rugby 08 animations, models, textures and recordings belong to their respective rights holders. Ownership of a disc, attribution and free distribution do not grant permission to republish those works. EA’s public content policy excludes fan games and revivals of its older titles. [EA content policy](https://help.ea.com/en/articles/security-and-rules/ea-content-policy/) · [U.S. Copyright Office](https://www.copyright.gov/title17/92chap2.html#202)

This release includes third-party material in the packaged training demo. Permission for distribution **in RugbyLabs** was confirmed by the project maintainer. Each rights holder retains their rights. Please keep standalone third-party assets, game archives and commercial music out of contributions. RugbyLabs grants no separate right to reuse or sell that material. Individual third-party notices continue to apply. [Release research](docs/public-release.md) · [Audio credits](assets/audio/CREDITS.md) · [Input and whistle credits](assets/tutorial/CREDITS.md)

For original RugbyLabs code that I own, you may copy, modify and share it, including modified versions, for noncommercial development and playtesting. Keep this notice with copies. This permission covers only the rights I control.

**Rights holders:** If something here belongs to you, please identify the work and the affected file, commit or download. We’ll review it promptly and remove or replace the material where warranted. Use a repository issue for a public report or GitHub’s copyright channel for a formal notice. Please leave personal contact details out of public issues. [Contact the maintainer](https://github.com/reyesjl/RugbyLabs/issues/new) · [GitHub copyright reporting](https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy)

## Why build a rugby game?

I grew up playing Rugby 08 and got absolutely hooked. Apparently I wasn't the only one. Years later, people are still playing it, making mods and updating the rosters so they can take this season’s team out on the pitch. I love that a rugby game has a community willing to do that much to keep it alive. [A roster editor from The Rugby Forum community](https://www.therugbyforum.com/threads/roster-studio-for-rugby-08-free-desktop-browser-roster-editor.51069/)

I've tried plenty of rugby games since, and none have scratched that same itch for me. Playing newer football games made the gap especially frustrating. I could feel a defender change direction under my thumb, jockey to buy a second, then turn and chase. I wanted that kind of control in a rugby game. From the outside, it’s felt like rugby keeps falling down studios’ priority lists because it doesn’t bring in the money the bigger sports do. Eventually I got tired of waiting and started building the game I wanted to play.

I called it **RugbyLabs** because it’s a place to try things on a training pitch, one piece at a time. My favourite test is a two-on-one. Can I run straight long enough to make the defender plant a foot, give the pass just before contact, and put my mate through untouched? If that feels like rugby with two attackers and one defender, then I’ve got something worth building a team around.

## Run it

- **Browser.** Open the training ground and play immediately. [Play RugbyLabs](https://reyesjl.github.io/RugbyLabs/)
- **Windows (64-bit).** Download and run the standalone app, or extract the Windows ZIP and open **RugbyLabs.exe** with **RugbyLabs.pck** beside it. Both include Godot. [Download the app](https://github.com/reyesjl/RugbyLabs/releases/latest/download/RugbyLabs-Windows-x64.exe) · [Download the ZIP](https://github.com/reyesjl/RugbyLabs/releases/latest/download/RugbyLabs-Windows-x64.zip)
- **From source.** Clone the repository, open `project.godot` in **Godot 4.7.2**, and press **F5**. To host the browser build yourself, extract its ZIP, run `python -m http.server 8000` in that folder, and open `http://localhost:8000`. [Download the browser build](https://github.com/reyesjl/RugbyLabs/releases/latest/download/RugbyLabs-training-demo.zip)

For your first run, choose **Game Modes → Practice → Freeplay** and walk up to Coach Tama for a drill. **Game Modes → Tutorial** opens the guided lessons. Play Now is marked *Coming soon* while sevens is being redesigned.

The menu starts each session with a shuffled 13-song soundtrack featuring the 12 tracks from the *Rugby 08* jukebox plus Relient K’s “College Kids.” To play your own music for a session, choose **Settings → Music folder** on desktop or drop MP3s onto the browser title screen. The bundled mix returns on the next launch.

## What happens on the pitch

| System | What you control and what the simulation does |
| --- | --- |
| Running and defending | Ease the stick sideways to strafe. Push through to turn and accelerate. A hard cut costs speed. On defense you can sprint across in cover, then use jockey to square your shoulders to the runner before contact. |
| Passing and support | Hold the left or right trigger and release to pass. A close pop, a pass to the next runner and a charged skip suit different distances. Queue one pass while the ball travels. If you still hold the trigger at the catch, the new carrier keeps charging until you release. Nearby support adjusts its depth and can cut into space a defender has vacated. |
| Kicking and regathering | Chip over a shoulder, grubber along the grass, punt for territory or strike a drop goal. The kick can travel across your line of running. A grubber can roll end over end or catch its nose and pop up as it slows. Chase the actual ball, scoop it off the bounce, or carry your momentum into a timed high catch. |
| Contact | The game reads approach angle, reach and relative movement to choose a tackle. A wrist can wrap a thigh from behind. A fingertip brush can check your stride while you keep the ball. A try counts if you ground first or slide over and ground during the tackle. With a timed fend or front bump, a shared contact pose carries the initial hit into a Godot ragdoll. A sidestep can send a committed defender the wrong way. |
| Team defense | A point defender tracks the carrier. Their neighbours protect the next channels and can take over as the ball moves. Run straight between two defenders to draw both, then pass into the space they leave. A defender with outside cover can press the receiver while the pass is airborne. A beaten line turns to chase, and an interception reverses possession. |
| Practice | Coach Tama sets up 1 v 1, 2 v 1, 3 v 2 and 7 v 5. He has original situational lines recorded with ElevenLabs. In Freeplay he’ll play kick-to-kick or tell you a story while you warm up nearby. He remembers which stories you’ve heard and walks back to his usual spot after an exchange. |

## How it was built

RugbyLabs was built from scratch in Godot 4 with GDScript, with OpenAI Codex coding agents helping implement, test and document the systems. The controller determines travel, acceleration and possession. Animation supplies the visible strides, releases and impacts. For example, a running pass can animate the upper body while the feet continue the current stride. The contact system synchronizes the tackler and carrier, then hands control back to locomotion or physics.

For the development prototype we inspected Rugby 08 PC files using **OTools**, wrote motion decoding and conversion tools, and used **vgmstream** to inspect and decode sound. ChatGPT helped make the character appearances. We imported skinned GLBs on a compatible skeleton, separated the appearances from the motion bank, and gave each actor its own playback. That lets a winger and coach share running and catching clips while choosing different actions and gaze targets. [OTools](https://github.com/FIFAM-Mods/otools) · [vgmstream](https://github.com/vgmstream/vgmstream) · [Shared character playback](gameplay/characters/character_motion.gd)

## Project layout

| Folder | What lives there |
| --- | --- |
| [runtime](runtime/) | Starts the game, lists the available modes and handles loading and returning to the menu. |
| [gameplay](gameplay/) | The on-pitch session. Ball handling, attack, defense, contact, characters and the experimental sevens rules have their own folders. |
| [practice](practice/) | The training ground, drill setup, Coach Tama and the equipment on the pitch. |
| [tutorials](tutorials/) | The guided lessons, their objectives and the prompts players see. |
| [ui/menus](ui/menus/) | The title and pause menus, controls guide, camera settings and soundtrack. The shared theme lives in the parent UI folder. |
| [tests](tests/) | Godot replays for movement, contact, team AI, practice and menus. |

## Help build it

| If you care about… | Start here | A useful first contribution |
| --- | --- | --- |
| Kicks and handling | [Ball physics](gameplay/ball/rugby_ball.gd), [passing](gameplay/ball/passing.gd) | Reproduce a bounce or a pass that feels wrong. Include your starting speed and the input you used. |
| Rugby decisions | [Connected defense](gameplay/defense/connected_defense.gd), [support runs](gameplay/attack/support_run.gd) | Describe a 2 v 1 or 3 v 2 where a runner took the wrong shoulder. Sketch where each player started. |
| Animation and contact | [Character playback](gameplay/characters/character_motion.gd), [tackle selection](gameplay/contact/front_tackle.gd) | Create an original run, catch or paired tackle. Mark foot plants, ball contact and release frames. |
| Teaching and accessibility | [Coach dialogue](practice/coach/practice_coach.gd), [controls](ui/menus/controller_guide.gd), [lessons](runtime/mode_catalog.gd) | Identify the first prompt or binding that confused you and what you expected to happen. |

Open an issue with the system and scenario in the title. For a gameplay report include the Godot version, input device, what you did, and what happened. For a code change, include the smallest replay that demonstrates the behaviour. Original motion and rig-compatible characters are especially welcome. [Contributor area labels](https://github.com/reyesjl/RugbyLabs/labels?q=area) · [Open issues](https://github.com/reyesjl/RugbyLabs/issues)
