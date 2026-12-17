# Getting the pictures

Options for the Forest Crawler art, written so you can pick one without learning Aseprite first.

The visual notes already say what has to exist. The first file is `graphics/icons/saw-blade.png`, a plain 64×64 square. After that: a 64×64 vehicle icon, a 256×256 technology icon drawn at that size, then much later a body sheet (64 facings), a hip ring, shadows, and two 128×128 map icons. Full list and the reasons: [visual-design.md](visual-design.md), section 6. v0.1 does not wait on any of this. The saw blade is the piece worth making as soon as you want the crafting list to stop looking borrowed.

Checked December 2026 against current tool docs and public commission posts. Prices move. Treat the dollar figures as the order of magnitude, then confirm on the page before you pay.

---

## Two different jobs

The requirements split, and mixing them up is why a generator feels unusable.

**The file has to obey the engine.** PNG. Exact width and height. Transparent background (a real alpha channel, not a painted checkerboard and not white). No black border, because the game draws an outline from the alpha and a hand-drawn one becomes a second outline. No mipmap strip packed on the right. Item icons 64×64. Technology icons 256×256. Paths are case-sensitive.

A text-to-image model will not reliably hit those numbers. That is fine. A short Python script will, every time, after the picture exists: read the file, crop to the opaque pixels, pad to a square, resize to 64 or 256, write PNG, and refuse the file if the size or the alpha is wrong. The script is the spec. The model is only the sketch.

**The picture has to read in the inventory.** Bold shape, copper and iron, three-quarter view like the chest and the spidertron, recognizable when the slot is small. Fine engraved lines disappear at normal zoom. The saw has to be a big disc with teeth, not a detailed machine. Wube's own icons are soft 3D renders shrunk down, not crisp pixel art. A chunky pixel icon can sit next to them if the silhouette is obvious. It will not match the spidertron's shading, and it does not have to.

The image tool in this chat can make a square picture from a prompt. It takes an aspect ratio (1:1 and a few others). It does not take "64 pixels" or "transparent PNG" as a setting. Use it as a sketch source, then run the file through the checker. Do not drop its output straight into `graphics/`.

Anything you draw, generate, or commission yourself is your art. Anything copied out of the base game is still Wube's, and they can ask you to remove it. Keep referencing `__base__` for legs, sounds, and the current copper-tinted spidertron. Do not paste their PNGs into the repo to edit them.

---

## What you already have

The vehicle and the technology still use the stock spidertron icon with a copper tint on the mask. That is the right v0.1 picture: no new file, and it matches the machine in the world, which is still a small spidertron.

`graphics/icons/saw-blade.png` is already wired up in `data.lua`. Replacing that one file, at 64×64 with a clean alpha, is the whole first art delivery. The inventory, the crafting list, and the recipe all pick it up.

---

## The options

Eight. The first four get you icons this week. The last two are for the body sheet, which is a different project. You can mix them: a coded saw now, a commissioned vehicle icon later, a Blender body only after the harvest loop is worth keeping.

### 1. Draw the saw in code

A circular blade is geometry. A Python script with Pillow can paint a copper disc, a ring of teeth, a hole in the middle, and a soft highlight, then save exactly 64×64 RGBA. No prompt, no leftover background, no baked outline. Runtime is seconds. You already have an agent that can write the script and drop the PNG on the item.

This is the strongest fit for the first icon. It will look like a diagram of a blade, which is what a 64px slot needs. It gets weaker as the subject stops being a simple shape. A four-legged copper walker with a saw on the front is a poor thing to construct out of circles. Use this for the blade. Use something else for the vehicle icon and the technology icon.

### 2. A generator that takes pixel width, height, and transparency as inputs

[PixelLab](https://www.pixellab.ai/pixellab-api) is built for game sprites. Its Pixflux and Bitforge endpoints take `image_size` (64×64 is inside the allowed range) and `no_background: true`, and they return a PNG. Their own docs say a transparent request above a certain area can occasionally come back opaque, and that you should key the corner color out yourself if that happens. So you still run the checker from the top of this note. Published per-image estimates in December 2026 were under two cents for a 64×64, and about three cents for a 256×256 on their newer Pro Flash model (256 is marked beta there). Pixflux's stated maximum area is 400×400, so the technology icon at 256×256 fits; a body frame sheet does not.

The look is pixel art. That satisfies "readable at small size" more often than a photoreal generator does, and it will not look like a Wube render. Ask for a big silhouette, a limited copper-and-steel palette, and no border. Generate several, keep the one whose shape is obvious at arm's length, then assert the file.

This is the "switch to an AI that can enforce the spec" option. It enforces size and alpha at generation time. It does not enforce "looks like Factorio." You still pick.

### 3. Any good image model, then a script that enforces the file

Use this when you want the soft, rendered look of a real Factorio icon.

Models that can actually emit transparency, as of their December 2026 docs:

- [Ideogram 4.6](https://docs.ideogram.ai/create/image-settings) has a Background setting of Transparent, and a custom size. Each side must be a multiple of 32, from 256 up. So 256×256 is a legal technology icon straight from the tool. 64×64 is below the minimum, so you generate 256 or 1024 and scale down. Download PNG. A subscription is required for the PNG download on a transparent result; without one, the transparent download path they document is Remove Background, then a 1K PNG.
- Recraft's generation API does not take a transparent background. It has a separate remove-background call, and its exact pixel sizes are a fixed list (1024×1024 and other large sizes, not 64). It also has vector models that return SVG. An SVG has no pixel grid until you rasterize it, so a script can render that SVG to exactly 64×64 or 256×256 with a transparent canvas. Vectors come out flatter than a Wube icon. Good for the blade and for simple symbols. Thin for a machine.

The pipeline, same every time:

1. Prompt for one object, three-quarter view, copper and iron, plain background, no text, no border, no floor shadow baked into the picture.
2. Remove the background if the model did not.
3. Crop to the opaque bounds, pad so the object sits in the middle with a margin (the game's outline needs a few transparent pixels at the edge), resize to the target, save PNG.
4. Fail the build if width, height, or "has any transparent pixel" is wrong.

Downscaling a large soft render to 64 pixels is close to how the base game icons were made. Do the technology icon as its own 256px render. Scaling the 64px file up looks soft and empty, which the visual notes already warn about.

The script can live in this repo and run on every icon you add. That is the rigorous part. Expect to throw away most generations. Budget an evening of prompts for three keepers, not one click.

### 4. Use renders other modders already published

People have released Factorio-style icon sets you can ship if you follow the license.

- [malcolmriley/unused-renders](https://github.com/malcolmriley/unused-renders) (the pack posted on the forums by CmmdrNeverborn, June 2024): 400+ item, fluid, and technology renders made in Blender, including smaller and mipmapped copies. License is Creative Commons Attribution 4.0. You can edit and ship them, including in a mod others download. You must credit Malcolm Riley. Search the tree for a blade, a gear, a saw, or a small vehicle before you draw one. Many files are the same object from several angles.
- [snouz/factorio_free_graphics_for_modders](https://github.com/snouz/factorio_free_graphics_for_modders) is a catalog of previews from other mods. Each source mod has its own license (MIT, CC-BY, GPL, and others). Read the one you take from, and keep their copyright notice. The repo is for browsing and kitbashing. The real files live in the linked mods.
- [CMA Graphics](https://mods.factorio.com/mod/cma-graphics) is CC0 machine sprites (buildings, not a saw or a walker), with 64px icons included. Public domain, no credit required. Useful only if you later want a building. The author states the art direction was done with an AI model. Irrelevant to the saw.

This is the fastest way to a picture that already looks like it belongs in the game, when a file in the pack is actually the object you need. A forest crawler is specific enough that you will probably not find it. A metal saw blade is common enough that you might. If you only find a gear or a disc, that is still a legal placeholder that matches the style better than a random generator, and you can replace it later.

Put the credit in the mod description and in a short note next to the file. CC-BY is not "drop the PNG in and forget."

### 5. Commission the three icons

Hire someone to deliver the files. You write the spec; they paint. You never open Aseprite.

Public rates seen while looking this up:

- Fiverr pixel-icon gigs: one seller lists 64×64 at $25 plus $10 per extra animation frame (static icon means the $25). Another lists five 32×32 items for $10 and says custom sizes are a message away. These are marketplace prices for generic pixel icons. Ask for PNG, exact size, transparent background, no outline, and a revision if the silhouette fails at small size.
- A Factorio-specific job on r/HungryArtists in August 2026 offered $200 for a belt-balancer sprite sheet, its icon, an arrow sheet, and a logo, MIT licensed, two weeks, half up front. The poster marked it filled within about a week. r/gameDevClassifieds threads for Factorio-like sheets draw working artists; one reply in a 2025 thread quoted 30 EUR/hour and another offered a Blender-to-sprite workflow.

For this mod, a sensible first commission is three files and nothing else: saw blade 64, vehicle 64, technology 256. Same design on the vehicle and the technology, the technology one drawn large. No mipmaps. No border. Copper body, four legs, a saw big enough to see. Attach the checklist table from the visual notes and one screenshot of a spidertron icon so they see the camera angle. Require the license in writing: you can ship the PNGs in the mod, and the license on the pixels is whatever you are comfortable putting on the mod page. The $200 belt-balancer post asked for MIT. Say that up front so you are not stuck with a file you cannot redistribute.

Expect something in the tens of dollars for three icons from a general pixel artist, and closer to the low hundreds if you want someone who has already matched Factorio and will revise against an in-game screenshot. Turnaround for icons alone is days, not weeks. You still drop the files in and load the game. That review is the actual feedback they need, because a PNG on a white page hides the outline problem and the "too small to read" problem.

Where to post: r/gameDevClassifieds, r/HungryArtists, the Factorio Discord and the modding subforum. Ask for a portfolio that includes small icons, and say whether they have played the game. The belt-balancer post used that question to see who read the brief.

### 6. Stay on the tinted spidertron until the loop is fun

The vehicle icon you have is already legal, already the right size, and already copper. The plan says the world sprite stays a spidertron for v0.1 on purpose. An original vehicle icon of a four-leg saw-walker, sitting on a machine that is still an eight-socket spidertron, will look like a different item than the one you place.

Leave the vehicle and technology icons on the layered base files until the new body exists. Spend the art effort on the saw blade only, since that item has no stock picture and shows up in the craft list on its own. This is the option that ships the mod with one new PNG instead of a set.

### 7. One Blender model, rendered to every size you need

This is how Wube makes the art. [Friday Facts #146](https://factorio.com/blog/post/fff-146) is the writeup: model in Blender, render layers (color, shadow, and later a mask), then a script that packs frames onto a sheet. The same camera that renders 64 facings of the body can render one frame at 64px and one frame at 256px. Icons and the machine then match, which none of the icon-only options give you.

You do not have to learn the viewport by hand. A headless Blender script can build a box, four legs, and a disc, spin it 64 times, and write the sheet at a known frame size (`96×96` frames, 8 per row, is the starting size in the visual notes). An agent can write that script. The first version will look like colored primitives. That is still more consistent than 64 separate image-generator calls, which will not keep the saw on the same side of the cabin.

Cost is time, not a subscription. A crude model and a turntable is a few evenings of script debugging, then you look at it in game. A body that holds up next to the spidertron is the "few weeks" tier already written in the visual notes. Do the saw-blade icon before this. The visual notes are explicit that spidertron is a bad first sprite, and a full turntable is that sprite.

Use this when you are ready for tier E (new body, stock legs kept by reference). It is the wrong tool for "I need the blade to show up in the crafting list tonight."

### 8. Hire the body, not the icons

Same market as option 5, different scope. You are paying for someone who already has a Blender-to-sheet pipeline, or who will follow the frame table you hand them: 64 frames, line length 8, shadow as a separate image, four sockets at positions you specify, saw baked into the cabin, no gun pods. Icons fall out of that job if you ask for a single hero frame exported at 64 and at 256.

The August 2026 belt-balancer commission at $200 was one building sheet plus an icon, for a shape simpler than a 64-facing walker. A crawler body is more frames and more alignment (the sockets have to meet `mount_position`). Budget several hundred dollars and a written frame spec, or hourly in the 30 EUR range that showed up on the 2025 factory-sprite thread, and expect revisions after you place it in game. Pay for the sheet and the shadow. Leave the legs as `__base__` references so you are not buying an eight-column leg redraw you do not need.

Sign the license before they start, the same as option 5. Give them the mount positions from the prototype so the painted sockets and the walking legs land in the same place. That number is the difference between a pretty picture and a machine that looks like its legs are attached.

---

## What I would do, in order

1. **Saw blade this week, option 1.** A script-drawn 64×64 blade replaces `graphics/icons/saw-blade.png`. If it looks too bare in the crafting list, redo that one file with option 2 or 3 and keep the checker.
2. **Leave the vehicle and technology icons** on the copper-tinted spidertron (option 6) until a new body is actually in the game.
3. **Add the file checker** whichever option produces the PNG, so a later icon cannot land at the wrong size or with a solid background.
4. **When the harvest loop is worth a real body,** choose between a scripted Blender turntable (option 7) and a commissioned sheet (option 8). Generate the 64 and 256 icons from that same model so the item, the tech, and the machine agree.
5. **Skip Aseprite** until you want to nudge a single pixel the script got wrong. It is the community's tool for sheets and frames. It is not on the path to the first icon.

Option 4 is the one to spend twenty minutes on before paying anyone: search the unused-renders repo for a blade. If a CC-BY file is close, ship it with credit and move on.
