# Design: dark mode

**Status: agreed by the owner, 30 Dec 2026; being built** on `feat/tend-v1.x`. When it is built, the colours move to UX spec section 8 and this file is deleted.

---

## 1. What a person sees

- Tend follows the phone: dark when the phone is dark.
- Settings gets **Look**: Same as phone (the default), Light, Dark. It is kept on the phone and does not sync, since two phones can want different looks.
- The home-screen widget follows the phone, not this setting: Android draws it, and the rest of the home screen follows the phone too.
- The same screens, sizes and words. Only colours change.

## 2. The colours

Near-black with a little blue in it, like today's ink. Not pure black, so cards can be lighter than the page without lines or shadows. First values; the last word is how they look on a phone.

| Token | Light | Dark | Dark: contrast on card |
| ----- | ----- | ---- | ---- |
| paper | `#F4F3EF` | `#111215` | |
| card | `#FFFFFF` | `#222329` | |
| ink | `#17181C` | `#F1F0EC` | 13.7 |
| secondary | `#5F6068` | `#A9A8A3` | 6.6 |
| accent (button, ring) | `#D4462A` | `#E8603F` | 4.6 |
| accent text | `#B83C22` | `#FF9A82` | 7.6 |
| waiting | `#A35700` | `#E9A45A` | 7.4 |
| success, on | `#18805A` | `#5DBE93` | 6.9 |
| later | `#2463D1` | `#8DB0F5` | 7.2 |
| warning | `#9A4A00` | `#F0A868` | 7.8 |
| danger | `#B3261E` | `#FF8F85` | 7.1 |

The quiet ones (hairline, field, tracks, tints, scrim, the Undo message) are picked in step 2, against these.

**Item colours need two dark values.** One shade cannot do both jobs: the light mode's oxblood is 1.9:1 on a dark card, and a shade light enough for an icon makes a done tile look pastel. So a done tile stays deep with white text, and icons use a lighter partner.

| Key | Name | Light | Dark: done tile | Dark: icon |
| --- | ---- | ----- | --------------- | ---------- |
| rose | Tyrian | `#97206F` | `#AC3782` | `#DB6FB4` |
| blue | Lapis | `#2A3E9E` | `#455FC2` | `#8296EE` |
| amber | Cognac | `#94481A` | `#9E5125` | `#DB8A55` |
| violet | Heliotrope | `#7E55B0` | `#7E55B0` | `#B592E0` |
| green | Malachite | `#0B663C` | `#217449` | `#4FAF80` |
| teal | Verdigris | `#17786F` | `#17786F` | `#4DB8AB` |
| coral | Oxblood | `#912435` | `#AF404D` | `#D9707A` |
| prussian | Prussian | `#175B83` | `#2B6B94` | `#5FA3C7` |
| absinthe | Absinthe | `#69700F` | `#69700F` | `#B4BA4A` |
| rosewood | Rosewood | `#A8566A` | `#A8566A` | `#E0A0AC` |

White text is at least 5:1 on every done tile. Done tiles are about 2.7:1 or more against the card, and icons 3.9:1 or more on their tint. Oxblood and rosewood done tiles are the closest pair and may need moving apart.

## 3. What has to change in the code

- **`card` does two jobs**: the white surface, and white text or ticks on a colour. In dark mode the first turns dark and the second must not. Every use is sorted into `card`, a new `onItem` (on an item colour), and a new `onInk` (on an ink button). This is most of the work, and light mode must look the same after it.
- **Item colours are asked for without a theme** (`ItemPalette.of(key)`, about 20 places), and the tints are mixed with white. They have to come from the theme, with separate answers for a fill and for an icon or line.
- **People** borrow item colours for their round faces, so they follow the same change.
- **The theme** (`theme.dart`) is built from the light colours only, with dark status bar icons. It takes the colours as an argument.
- **The widget** gets light colours from the app and has its own in Kotlin and XML. The app sends both sets, the widget picks by the phone's mode, and the fixed ones move to `values` and `values-night`. It must also redraw when the phone switches; to be checked on HyperOS.
- **Opening the app**: the launch screen's night style exists but is plain black; it takes the dark paper, so there is no flash.
- The notification's accent stays as it is. The invite page can follow later.

## 4. Steps

Each one leaves the app working and passes `tool/check.sh`.

1. **Sort the colours**, light only: `onItem`, `onInk`, and item colours from the theme. Nothing may look different.
2. **The dark set** and both themes. Tests: every text and icon pair passes its contrast in both, and no screen uses a fixed colour.
3. **The setting**, and the status bar and launch screen.
4. **Every screen looked at in dark**, at normal and largest text: tiles, sheets, the calendar, People, the Undo message, empty and error states.
5. **The widget.**
6. **On a phone**: outdoors, at night, and switching while the app is open. Tune the values.

Steps 1 to 3 give a dark mode that can be tried; 4 to 6 make it good.

## 5. Decided (30 Dec 2026)

1. **Done tiles stay deep with white text.** Light ones with dark text stand out more, but look pastel.
2. **Near-black**, not pure black, which makes cards look cut out.
3. **Built now, on this branch**, not after the v0.3 trial. Step 1 touches most screens, so fixes merged forward from v0.2 and v0.3 will clash more often.
