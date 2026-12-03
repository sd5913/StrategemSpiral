# Development process

## How the idea developed

StrategemSpiral began with the goal of making turn-based combat feel more active and demanding than a conventional menu-driven battle. The initial concept explored timed inputs, combos, and pressure from enemy encounters. The project developed into a pixel-art combat game built around cards, enemy actions, and tactical decisions, with a boss battle and an endless mode.

The project’s direction combines readable turn-based choices with moments that reward quick reactions. New mechanics, enemies, presentation, and game modes were added as the team developed and refined the game.

## Development approach

The core foundation of the game was manually coded in GDScript. This was a deliberate learning choice: writing and working through the code directly helped the team learn to read, understand, and debug GDScript, while building a clean and understandable file structure.

Tutorials and other references supported the learning process, but the team worked with the project code directly rather than treating a generated codebase as a black box. As the project grew, keeping related scripts and assets organized made it easier to understand the game and build on existing systems. Later on to speed up the workflow, it was significant to precision prompt the AI to create new features since we know how the game worked internally, reducing the time wasted pulling the slot machine and praying that it works

Collaboration also evolved during development. Early work was more centralized; later, the team divided tasks more deliberately and used Git branches and pull requests to review and combine changes. Keeping work isolated until it was ready to merge helped reduce the risk of breaking shared systems.

## Team responsibilities

- **TanChingHsi** — Core programmer, system merger, and gameplay designer.
- **CHEUNG1206** — Project manager, build and release optimizer, boss battle and endless mode developer, and music contributor.
- **zoujinrun** — Asset artist, main menu, game polish, and AI playtest system developer.
- **KennVist-CHEN** — Asset artist, main menu, game polish, enemy randomization, and enemy system refinement.

These roles describe each teammate’s primary areas of responsibility; development and refinement were collaborative.

## What we learned

### TanChingHsi

As the initiator of the idea and a first-time collaborative project, I learned how essential clear documentation and an orderly workflow are to successful teamwork. Keeping changes isolated and reviewing them before merging helps protect the project from regressions. Early in development, I handled much of the programming myself and had limited experience with Git; learning to use branches and pull requests, and later delegating work to teammates, significantly improved our collaboration and productivity.

I also learned that a hybrid workflow can be effective: a clear file structure and well-named functions make the code easier for both people to navigate, and AI can fill in the boilerplate parts left empty in the functions. While human review and debugging remain important parts of the process.

### CHEUNG1206

I designed the first battle music loop and four original sound effects for playing a card, landing a hit, exploiting an enemy weakness, and failing a combo. Working on both audio and combat feedback taught me how much timing affects the feel of an attack. In an early build, the knight moved forward and back near its starting point, which made the attack feel like a delay. I helped change it so the knight reaches the selected enemy and the damage lands at the moment of contact. I also reported when the targeting arrow and damage pointed to different enemies, when the goblin failed to return to its position, and when the Ultimate Card input prompts displayed unreadable symbols.

I designed and helped implement the Demon King encounter. My goal was to make card play depend on a timed defensive action during the boss fight. The player reads a randomized direction sequence, reflects the fireball, and gets five seconds to play cards once the fireball hits the boss. A failed parry deals damage and leads to another cast if the player survives. I selected a pixel-art reference and directed the visual changes around the existing knight sprite, including the boss’s larger silhouette, kneeling stun pose, and defeat effects. I kept the reflected-fireball mechanic because the impact gives the player a clear signal that the counter window has opened.

I also designed and helped implement Endless mode, including randomized enemy formations, increasing difficulty, and a choice of three pixel-art rewards after each wave. The rewards improve attack, add starting block each turn, or restore health. I moved the Endless choice to the end of the campaign so the player clears the normal encounter, defeats the Demon King, and then chooses whether to continue.

As project manager, I tracked work on the GitHub Projects board and used branches and pull requests to coordinate review. I added Godot export presets, a setup script, and a GitHub Actions workflow for Windows and Linux. I used Codex to assist with GDScript changes, debugging, preparing pixel-art assets, and writing automated tests. I defined the mechanics, reviewed the results against playtest observations and team feedback, and helped integrate the release fixes. Before publishing `v1.2.0`, I verified the boss and Endless tests and the two platform exports from `main`, and checked that the Windows build could launch. The work is documented in [PR #27](https://github.com/sd5913/StrategemSpiral/pull/27), [PR #29](https://github.com/sd5913/StrategemSpiral/pull/29), [PR #30](https://github.com/sd5913/StrategemSpiral/pull/30), and [PR #31](https://github.com/sd5913/StrategemSpiral/pull/31).

### zoujinrun

Regarding this group game, I learned how to better divide the work and collaborate with team members. As I was responsible for the development of all the AI testing systems, during my three iterations of the AI testing systems, I also learned how to enable artificial intelligence to detect defects in the code faster than humans and assist humans in testing together to improve efficiency. This also enables other team members to further improve the game itself based on the feedback reports provided by some AI tests.

Through such a project, I also gained a deeper understanding of programming and collaboration on GitHub. From the perspective of a student with an undergraduate degree in design, programming does indeed have his very unique charm and presentation skills. He builds systems in an extremely rational way, allowing people to experience another kind of beaut.

### KennVist-CHEN

Before this project, I was usually responsible for creating art assets in group projects. Through StrategemSpiral, I became more involved in programming and worked with AI tools to implement gameplay features and achieve specific effects. This helped me gain practical experience with coding workflows and better understand how game systems are built.

I also learned how to use Git branches, commit changes, and create pull requests for review before merging. The workflow made development more organized and showed me how a small game development team can collaborate efficiently while working on different parts of the same project.

## What we could have done better

### TanChingHsi

I could have utilized AI tools earlier, while also establishing project-specific guidance for how they should be used. In particular,a internal file for AI to read with clear instructions about core architecture, files and systems that should not be changed without review, and readability expectations could have reduced accidental breakage when AI tools assisted with edits. Defining those boundaries early would have helped us benefit from AI support without compromising the stability or clarity of the codebase. Also, my project management skills were quite lacking for the duration for the work, if I stopped worrying about code integirty and handing all the code on my own earlier, perhaps by inplementing the prompt injection idea I only got far too late into the project, I believe the productivity boost would've allowed a slightly bigger scope and more polish by the end. My communication skills also need some work, along with the leadership role and delegating work. And this has been a valuable experience for such things.

### CHEUNG1206

I could have written the acceptance criteria for the boss and Endless flow earlier. We had to revisit questions such as when players could access Endless, whether a failed parry should open the hand, and how long the counter should last. Recording those decisions beside the task and updating them after playtests would have made it easier to review parallel changes and keep the builds aligned.

I would also add the gameplay checks to GitHub Actions earlier. An export check can pass while a gameplay test fails to load. Running the parry and Endless tests before packaging caught issues that a successful export alone could miss. I would follow those checks with a playtest of the packaged build to assess things the tests cannot judge, such as whether the casting cue is readable and whether five seconds feels fair.

### zoujinrun

Of course, in the early stage of this teamwork assignment, since everyone hoped to adapt to all their undergraduate experiences and focus on the fields they were good at. In the early stage, my main focus was on game art and game process planning. Until the middle and later stages that I shifted my main direction to programming. I believe that in the future, I should develop more comprehensively. Meanwhile, in the early stage, everyone should communicate more to better solve the problems of expertise in various fields. 

### KennVist-CHEN

At the beginning of the project, I mainly focused on art assets while most of the programming work was handled by TanChingHsi. Although the team became more involved after discussing the project with our instructor, I believe I could have participated in coding much earlier.


## Tools and credits

- **Godot** — Game engine and development environment.
- **GodotGameLab** — Tutorial videos that informed the project.
- **Kenney** — Tiny Dungeon assets and font used as placeholder or project art assets; see the [Kenney Tiny Dungeon asset page](https://kenney.nl/assets/tiny-dungeon).
- **GitHub Copilot Free** - Bug Hunting, Feature Merging, and github shinanigans.
