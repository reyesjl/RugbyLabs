# Open-play defense

## Reading the attack

**Drift.** Start on the inside shoulder of the opposite attacker and move forward with the line. When the attacker passes, or a teammate takes over the inside channel, the defender can accelerate across to the next receiver. An outside defender can stay half a step deeper to see whether their inside teammate has committed. This preserves cover against a runner cutting back inside. [New Zealand Rugby’s backline defence session](https://www.rugbytoolbox.co.nz/resources-education/learn-more/articles/snook-on-coaching/under-11-13-backline-defence) · [International Rugby Board coaching workbook, p. 67](https://rugbyunion.cz/data/q/3/level-3-coaching-workbook-en.pdf#page=67)

**Jam.** A defender breaks forward and inward from the line to pressure the ball carrier. Coach Matt Williams describes local defensive numbers as the cue. A spare defender can cover the space outside the player who commits. When the attack already has an overlap, a pass beyond that player can expose the edge. [Matt Williams on Ireland’s defensive reads](https://www.irishtimes.com/sport/rugby/matt-williams-ireland-relying-on-attack-as-best-form-of-defence-1.3412188)

**Work in threes.** Ireland centre Gordon D’Arcy describes how his team defended an offload. One defender takes the carrier, the teammate immediately inside covers a pass back in, and the teammate outside covers a pass away. The outside defender also has to read a new runner entering the line. [Gordon D’Arcy on defending offloads](https://www.irishtimes.com/sport/rugby/gordon-d-arcy-when-offload-doesn-t-come-naturally-don-t-use-it-1.2352877) · [World Rugby’s defensive support roles](https://passport.world.rugby/injury-prevention-and-risk-management/breakdown-ready/defensive-breakdown-roles-and-responsibilities/support-players/)

**Stay square while the attacker can step either way.** Coach Rhys Davies asks defenders to keep their shoulders facing upfield and their weight balanced. Once a runner makes an outside break, the task changes. In Dan Cottrell’s cover drill the defender chases across the field to meet the runner on the way to the try line. [Rhys Davies on defensive footwork](https://www.rugbycoachweekly.net/small-sided-games/adaptive-games-a-coaching-guide-to-fiji-touch) · [Dan Cottrell’s cover drill](https://www.rugbycoachweekly.net/rugby-drills-and-skills/footwork-evasion/beating-the-cover)

## RugbyLabs design proposals

- In a three-on-two overlap, let the inside defender hold the carrier and the outside defender buy time by drifting. A dummy pass should leave the inside channel defended. A released pass should move responsibility down the line.
- In a two-on-three attack, let an outside defender with cover step up and in. Give the carrier time to punish an early jam with a pass into the vacated lane.
- While the carrier is in front, let defenders shuffle with shoulders facing the attack. After a clean break, turn the covering defender’s hips toward a reachable point ahead of the runner and let them sprint. Other defenders can track support runners.

## Spacing in the coach's 7 v 5

The present grid is 37 metres wide. Five defenders start 7.4 metres apart with 3.7 metres between each end defender and the poles. They start flat, 15 metres beyond the entry gate and five metres short of the try line. The coach’s 3 v 2 and 7 v 5 use these starting channels to maintain left-to-right order through open play. [Training course](../practice/training_course.gd) · [Support channel width](../gameplay/attack/support_run.gd)

The connected line treats the space between two neighbours as a shared responsibility. Its midpoint gives the defenders a reference for handing over a runner. A short overlap gives them time to confirm who can get there. The point defender keeps the carrier until their neighbour has the angle to take over. The old point can then guard the cutback. At the touchline there is only one neighbour.

The carrier’s width shifts the channel centres. Estimated time to the line sets the depth difference between neighbours. When the ball is well in front, shift together with little difference in depth. As the carrier threatens one shoulder, the adjacent defender aims just behind the point. Successive defenders farther away can sit a little deeper to cover a break or turn onto a skip pass. The far edge should keep enough width for the outside receiver. At the try line the available depth constrains the whole shape.

For a ball moving from left to right, test a lateral carry, a dummy and cutback, a catch-and-pass, and a skip straight to the wing. Record left-to-right order, neighbour gaps, point handoffs and time spent running sideways at pace. A successful draw should hold the point long enough to open a pass. A late jam should give the outside runner a real chance to escape.

The training course selects the line policy when the coach sets up the drill. The line assigns marks and cover targets, while individual defenders retain their footwork and contact decisions. The passing read allows a jam toward an inside catch only when the marker has time and outside cover. [Line implementation](../gameplay/defense/connected_defense.gd) · [Defensive replays](../tests/connected_defense.gd)

## Playing the seam and the try line

Line up on the seam in the coach’s 3 v 2 and carry straight. The point defender can take one shoulder while the neighbour closes the other. Repeat with an outside runner and drift across the seam. Watch whether the outside defender stays with that runner. In the 7 v 5, try straightening for a stride before releasing the skip. The opening comes from the defender spending time moving inward. The helper can also arrive just after a wrap begins and join the existing tackle. [Seam decision](../gameplay/defense/connected_defense.gd) · [Tackle pairing](../gameplay/contact/front_tackle.gd)

Under the posts, the game compares the timing of upright contact, diving arm contact and grounding in-goal within the same physics tick. If the defender arrives first, the tackle continues and can still produce a try when the carrier slides over and grounds. A late fingertip brush from behind can turn into a stumble. A wrist catching the thigh can complete the wrap. [Contact sweep](../gameplay/contact/dive_contact.gd) · [Under-posts replay test](../tests/chase_grounding.gd)

## Proposed attacking experiment

In a 3 v 2, drift toward the first defender with both teammates on the same side. If the second defender steps in, the outside runner is already useful holding width. If the defenders separate and leave a reachable inside shoulder, one runner can show a straight stride and cut through it. World Rugby asks runners to read gaps and defenders’ alignment, keep watching as the defence changes, and preserve width and depth in support. [Recognising and attacking space](https://passport.world.rugby/coaching/key-factor-analysis/running/running-in-attack-recognising-and-attacking-space/)

The current down line only considers the adjacent runner. For a first experiment, consider the first two *legal pass options* on each side and choose at most one runner across the whole line. Use the actual pass flight to predict a catch point and then the runner’s first stride beyond it. At five metres the adjacent pass takes about 0.53 seconds, and the skip takes 0.78 seconds. A good offer lets the runner meet the ball legally in stride and attack the shoulder before cover arrives. Give the adjacent runner the offer when both reads are equally good. [Down-line read](../gameplay/attack/down_line.gd) · [Support movement](../gameplay/attack/support_run.gd) · [Pass targeting and flight](../gameplay/ball/passing.gd)

Cancel a closing gap while the runner is showing the first stride. Once the pass is on its way, honour the catch the passer aimed at. Everyone else keeps their channel and depth, including the third player out, who reads again when possession moves. The first comparison should be the same mirrored draw-and-skip with scanning on and off. Record who offered, who actually received, whether the outside pass stayed available, and whether the other runners retained depth.

## Turnover chase in coach drills

When a defender gathers a pass or kick, the ball stays with the interceptor as they turn back toward the entry gate. In a team drill, one former attacker closes the carrier, the others recover into cover, and the interceptor’s teammates run in support. A tackle by the user or a teammate ends the rep on grounding. Reaching the return target ends an uncontested rep. The solo drill keeps its three-second chase window.

The thin white ring marks the next LB or Tab switch. Selection estimates arrival from position, speed and facing, projecting the carrier’s movement or the ball’s landing. A called pass prioritizes its receiver. Taps within 0.55 seconds cycle through the available shortlist. The incoming pass still belongs to its intended receiver when the user changes control. [Turnover pursuit](../gameplay/defense/turnover_chase.gd) · [Switch selection](../gameplay/control/player_switch.gd) · [7v5 replay](../tests/turnover_switch.gd)
