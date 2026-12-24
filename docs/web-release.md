# Web release

How to give judges a link they can play. **Nothing has been published.** Publishing is a decision for the entrants, and each step under "Publish" is theirs to take.

## Make the package

```
bash scripts/build_html5.sh
python scripts/package_web.py
python scripts/package_web.py serve
```

The first line makes a release build. The second checks it (relative paths, every file present with the right capitals, no debug files, itch.io's limits) and writes `dist/TheOpportunityAtlas-web.zip`, with the commit in `version.txt`. The third plays the ZIP's contents from a sub-folder, which is how GitHub Pages serves a project. `dist/` is not committed.

## Which host

| | itch.io (recommended) | GitHub Pages |
|---|---|---|
| Setup | Upload the ZIP, tick "This file will be played in the browser" | Put the unpacked files on a branch or have a workflow publish them |
| Access | Can stay a draft or restricted until ready | Public at once, even from a private repository |
| Limits | 1,000 files, 500 MB in all, 200 MB a file | 1 GB, about 100 GB of traffic a month |
| Risk | The game runs in a frame: some privacy settings block its storage | Git can change line endings inside build files and break them |

The package is about 4 MB, so neither set of limits matters. itch.io is recommended because the build stays out of the source repository, and the page can be tested privately first. Sources: [itch.io HTML5](https://itch.io/docs/creators/html5), [GitHub Pages limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits), [Defold HTML5](https://defold.com/manuals/html5/).

## Look for hidden errors first

A release build keeps script errors to itself, so an empty browser console proves little. Before packaging, make a debug build (`VARIANT=debug bash scripts/build_html5.sh`), play a semester in it, including some campus activities, and read the console there: script errors start with `ERROR:SCRIPT`. The package itself is always made from the release build.

## Publish

**itch.io**

1. Create a new project. Kind of project: HTML.
2. Upload the ZIP and tick "This file will be played in the browser".
3. Viewport 1280 x 762 (the picture is 1280 x 720; the rest is the bar below it). Turn on the fullscreen button. Leave "SharedArrayBuffer support" off: the build does not use threads.
4. Save as a draft, open it in a private window, and go through the checks below.
5. Make it public only when both entrants agree.

**GitHub Pages**

1. On a branch that holds only the site, add the unpacked files, an empty `.nojekyll`, and a `.gitattributes` containing `* -text`. That last file stops Git changing the build.
2. In the repository settings choose Pages, and that branch.
3. Go through the checks below at the address it gives.

**Any other host** needs to serve `.wasm` as `application/wasm`. No special headers are needed.

## Check after uploading

- It loads in a private window, on a computer that has never run it.
- Start a semester, reload the page, and check that the day is the same.
- Enter works after one click on the game (a frame has no keyboard until it is clicked).
- The browser console shows no errors.
- `version.txt` at the same address names the commit you meant to publish.

## Saves

A save lives in one browser, on one address. Moving the game to another address starts afresh. If the browser refuses storage (a private window in some browsers, or blocked third-party storage inside a frame), the game says so and can still be played to the end. With two tabs open the newer one keeps the save, and the older one says it has stopped saving.
