# Tend design files

The screen designs for the Tend redesign (look A, approved 5 Dec 2026). The words are in [../tend-ux-spec.md](../tend-ux-spec.md): sections 3 (screens), 8 (visual identity) and 9 (which file is which screen). These files show the same screens drawn and clickable.

**This folder is the source of truth for the designs.** The Claude canvas they were drawn on ("Tend redesign directions", `https://claude.ai/artifact/MfQNR2TGqikRKjzqc8Q8A6`) is private to the owner's claude.ai account, so another account or session cannot open it. Anyone can work from the files here.

## What is in `screens/`

- One `*.dc.html` file per screen, 390 × 844 (a phone).
- `canvas.json`: where each screen sits on the board, its title, and the sticky notes. The notes summarise the decisions; the UX spec has them in full.
- The names, numbers and dates on screen are sample data, not real content.

## Reading a design file

Each file is a small HTML page in the Claude design-canvas format:

- The markup between `<x-dc>` and `</x-dc>` is the screen. Every style is inline, so exact sizes, colours, radii and spacing can be read straight from it.
- `{{name}}` is a value from the script at the bottom (`renderVals()`). `<sc-for>` repeats a block for each item in a list, and `<sc-if>` shows a block only when its value is true.
- The script holds the sample data and what each tap does (for example, tapping a tile marks it done and shows Undo). Read it to see the intended behaviour.
- `<script src="./support.js">` is the canvas runtime. It is not in this folder, so **opening a file directly in a browser shows the raw template, not the screen.** To see it rendered, use the canvas (next section).

## Viewing and editing on a canvas

**The owner's account:** open the canvas link above. Changes made there must be copied back here (below).

**Any other Claude account or session:** make your own canvas from these files.

1. In a Claude session that has the claude.ai artifacts tools, create a canvas from the **Design** artifact type, titled "Tend redesign directions".
2. Publish every file in `screens/` to it, each at `project/<file name>` (for example `project/TodayRefined.dc.html`), with `project/canvas.json` included. The canvas then shows the same board.
3. Edit there by asking Claude, or by hand in the canvas editor.

**Editing the files directly** (no canvas) also works: change the HTML and keep the format rules below.

## Rules when changing a design

1. **Use the tokens.** Colours, type sizes, spacing and radii come from UX spec section 8. A new value goes into section 8 first.
2. **Keep the format.** Keep the `<script src="./support.js"></script>` line, close every tag, use `{{name}}` only for plain names from `renderVals()` (no expressions), and keep the script as `class Component extends DCLogic`. Use real `<button>` and `<a href>` elements, keep tap targets at 44 px or more, and give icon-only buttons an `aria-label`.
3. **A new screen** gets its own `.dc.html` file, an entry in `canvas.json` (`boards` and `order`), and a row in UX spec section 9.
4. **Then update the words.** If the change alters what a screen shows or does, update UX spec section 3 in the same change. If it changes behaviour (what is computed), the domain spec decides first.
5. **Copy canvas edits back here.** After editing on a canvas, download every changed file (and `canvas.json`) into `screens/` and commit. If the files here and a canvas differ, these files win unless the owner says otherwise.

## Building the Flutter screens from them

1. `app/lib/ui/kit/tokens.dart` holds the values in UX spec section 8 (tech spec TX67). Change tokens there, never inline.
2. For each screen, read its design file and its UX spec section, then build the screen from tokens and shared widgets: tile, group header, sheet, stepper, chip, Undo message, the add button.
3. Where a design file and a Flutter screen differ, change the screen to match, or change the design (and the spec) first, then the screen.
4. Progress goes in [../tend-delivery.md](../tend-delivery.md).
