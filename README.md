# Tapstick

A macOS menu bar app that swaps your cursor for a comic pointer that taps on every click. Made for screen shares, demos and recordings.

## Pointers

- **Glove** on a fading stick, with four tap styles. Each style is an effect and a sound:

  | Style | Effect | Sound |
  |---|---|---|
  | Toon | smoke puff, spinning stars | boing |
  | Classic | impact ring, speed lines | wooden knock |
  | Comic | halftone starburst with POW!, BAM!, KA-POW! | punch |
  | Splat | paint blots and drops | punch |

- **Big Arrow**: ripples in the accent colour, soft tok.

Effects grow the faster you click. The stick matches light or dark mode, or can be set to black or white in Settings.

## Install

```bash
brew trust veridynn/tap
brew install --formula veridynn/tap/tapstick
```

Homebrew only loads apps from taps you trust, hence the first line. It then builds Tapstick on your Mac, so there is no security prompt. A prebuilt cask is also available; see [veridynn/homebrew-tap](https://github.com/veridynn/homebrew-tap).

## Build

Runs on macOS 15 or later. Needs only the Command Line Tools (no Xcode):

```bash
./scripts/build.sh
open build/Tapstick.app
```

## Use

- Menu bar icon: toggle the pointer, pointer and tap style, settings
- `⌃⌥T`: show or hide the pointer (change it in Settings → Shortcuts)
- `Tapstick --demo`: opens Settings and taps a few times (for testing without clicking)

## Develop

- `scripts/dev.sh`: build and run your changes. It quits the running Tapstick first, since two copies would fight over the cursor. Back to the installed one: `pkill -x Tapstick; open /Applications/Tapstick.app`.
- `--render-motion sheet.png`: a filmstrip of each tap motion, for tuning without clicking.
- App icon: `scripts/icon/main.swift` draws it from the glove; the usage line at its top shows how to rebuild `Resources/AppIcon.icns`.
- Drawings live in `Art/*.svg`. After changing one, run `swift scripts/gen-art.swift` to regenerate `Sources/Tapstick/ArtData.swift`.
- `Tapstick --render-preview sheet.png`: every pointer and tap style at three click speeds, light and dark.
- `Tapstick --export-sounds dir`: one WAV per sound (calm taps, then a fast burst).
- Sounds are synthesized in code; drawings are original. No third-party assets.

Share the entire screen, not a single window, so others see the pointer.

## Notes

- Hiding the system cursor while another app is frontmost uses the private `SetsCursorInBackground` window-server property, as in [Quiet Pointer](https://github.com/quietapps/QuietPointer) (MIT).

## Release

1. Tag the commit as `vX.Y.Z` and push the tag.
2. In [veridynn/homebrew-tap](https://github.com/veridynn/homebrew-tap), point `Formula/tapstick.rb` at the new tag's tarball and update `sha256` (`curl -sL <tarball url> | shasum -a 256`).
3. Users update with `brew upgrade tapstick`.

## License

MIT, see [LICENSE](LICENSE).
