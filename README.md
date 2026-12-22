# Novrin Launch

Open apps, files, settings and quick actions on the Mac from one search box. macOS 14 or later. Press ⌥Space in any app; if another app has that shortcut, Launch picks a free one and shows it.

- **Opens** apps, System Settings pages, and files and folders in your home folder. ⌘↩ shows a file in Finder.
- **Works out** sums (`15% of 80`, `2^10`) and units (`5 ft 6 in to cm`, `72 f to c`). ↩ copies the answer. An answer is exact, or marked “≈” when it had to be rounded. Pints, gallons, cups and spoons are US ones unless you write `uk pint` or `uk gallon`.
- **Quick actions**: your own keyword for a web address, a file or an Apple Shortcut. `yt lofi` searches YouTube.
- **Learns** what you open often and puts it first.

It does not convert currencies, since that needs live rates.

## Build

- `macos/Sources/LaunchCore`: finding, sums, units and actions, without the user interface.
- `macos/Sources/NovrinLaunch`: the app. It uses [novrin-kit](../novrin-kit), which must be in the folder next to this one.

```bash
cd macos && swift test
```

```bash
../novrin-kit/scripts/package-app.sh macos
```

## Privacy

- Launch never goes online itself. Your words go to a website only when you choose a web row, and your browser opens it.
- File search asks the index macOS already keeps, for names only. The Library, hidden folders and the insides of apps are left out.
- What you open, and what you typed to find it, is kept in `~/Library/Application Support/Novrin Launch`, readable by your account only and not encrypted. Settings can switch this off and clear it. Words after a keyword, such as `lofi`, are not kept.
- It needs no special permissions.

## Trying things out

A debug build keeps its data in the folder named by `NOVRIN_DATA`. `NOVRIN_SECTION` picks the page, and `NOVRIN_SNAPSHOT=out.png` draws the window, or with `NOVRIN_QUERY` the search panel, to a file and quits.
