# Publishing the RugbyLabs prototype

RugbyLabs has its own Godot movement, ball physics and defensive decisions. Those systems can be developed independently. The U.S. Copyright Office distinguishes a game idea or method of play from the particular expression recorded in software, artwork or audio. A developer can write a system for drawing a defender and releasing a pass without copying another game's recorded pass animation. [U.S. Copyright Office guidance](https://www.copyright.gov/help/faq/faq-protect.html)

## What other projects actually ship

Super Mario 64's decompilation asks the builder to supply a local game ROM so its tools can extract the missing assets. Zelda 64: Recompiled asks the player to select a compatible copy of Majora's Mask at first launch. Both examples show how to keep game data out of a public download. Neither project can grant anyone permission to use Rugby 08 material. [Super Mario 64 build instructions](https://github.com/n64decomp/sm64) · [Zelda 64: Recompiled setup](https://github.com/Zelda64Recomp/Zelda64Recomp)

## What that means for RugbyLabs

EA's published content policy expressly excludes fan games and revivals of older EA titles. It also addresses asset mining and says third-party music, brands and talent have separate rights. A disc requirement, credit or free download cannot supply the missing permissions. U.S. law distinguishes ownership of the physical copy from copyright, and a court weighs four factors in assessing a fair-use claim. [EA content policy](https://help.ea.com/en/articles/security-and-rules/ea-content-policy/) · [17 U.S.C. § 202](https://www.copyright.gov/title17/92chap2.html#202) · [Copyright Office fair-use guidance](https://www.copyright.gov/fair-use/more-info.html)

The practical release choice is to publish the independently written game systems and assets with documented redistribution rights. Use original or licensed motion, characters, scenery, photos and sound for a downloadable game. Where the project specifically wants to ship material from Rugby 08, obtain permission covering that use and any separate licensors. Converting a file into Godot's format, editing its proportions or recording a fresh soundtrack over it does not establish its provenance. Review the full Git history and exported builds as well as the current asset directory.

## Handling a report

The README should give a rights holder a working contact route. Ask for the affected path or release URL and the work it came from. Review the report promptly and remove or replace affected material in downloads under the project's control when warranted. A claimant may also use GitHub's formal channel directly. GitHub's notice-and-takedown process protects its role as a hosting provider and gives the parties procedures for addressing a claim. Agreeing to respond to a future complaint grants no publishing rights today. [GitHub DMCA policy and reporting instructions](https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy)

## Updating the public edition

The full development checkout tracks the exact public paths in `tools/public-files.txt`. Review additions for provenance before listing them. From that checkout, run `python3 tools/export_public_source.py /path/to/new-empty-staging-directory` using a new destination. This stages a committed revision and sets the public default scene to the procedural kick example.

Compare the staged files with a clone of the public repository. Apply the reviewed changes there, including intentional removals. Import and launch that checkout in Godot, then push its own branch. The full development branch contains historical media, so it stays local. The two repositories have separate root commits.
