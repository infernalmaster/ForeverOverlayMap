# How to release

Pushing a tag such as `v0.7.16` does the whole release: GitHub Actions (`.github/workflows/release.yml`) checks and packs the addon, makes the release on GitHub and uploads the same zip to [CurseForge](https://www.curseforge.com/wow/addons/forever-overlay-map).

## Before

1. If any tile changed, regenerate `Masks.lua` (see [tools/README.md](../tools/README.md)).
2. Run the offline test; it has to end with `ok`:

   ```
   luajit tests/addon_test.lua ForeverOverlayMap "$(mktemp -d)"
   ```

3. Try the addon in the game.
4. In `ForeverOverlayMap/ForeverOverlayMap.toc`:
   - raise `## Version`;
   - if the game has a new version, add its number to `## Interface`, for example `16001, 16002`. In the game, `/dump (select(4, GetBuildInfo()))` shows it. Change the versions in the README too.
5. If data of another project was added, name it in `THIRD-PARTY-LICENSES` and in the README's credits.

## Release

```
git commit -am "0.7.16: what is new"
git push origin master
git tag -a v0.7.16
git push origin v0.7.16
```

The tag has to be `v` and the version in the `.toc`, or the release stops. `git tag -a` opens an editor: its text, in Markdown, becomes the text of the release and the changelog on CurseForge. Lines that begin with `#` are dropped, so use no headings. Say there:

- what is new;
- what has not been tried in the game;
- how to update: quit the game first if there are new pictures, otherwise `/reload` is enough.

`git show v0.7.15` shows an example.

## After

It takes about a minute: `gh run watch`, or the Actions tab on GitHub. Then look at

- the [release](https://github.com/infernalmaster/ForeverOverlayMap/releases): `ForeverOverlayMap.zip` and `update-from-….zip` with only the changed files;
- the Files tab on CurseForge, where a new file may wait for moderation.

## If something fails

- **Before the release was made** (wrong version, a Lua error): fix it, commit and push, then move the tag:

  ```
  git push origin --delete v0.7.16
  git tag -d v0.7.16
  ```

  and tag again.
- **Only the CurseForge part:** "Re-run failed jobs" on the page of the run. First see in the Files tab that the file is not there already.
- **CurseForge answers 401 or 403:** the token no longer works. Make a new one in the [author's settings](https://authors.curseforge.com/#/settings/api-tokens) and run `gh secret set CF_API_TOKEN`.
- **"CurseForge does not know all of the interfaces":** a number in `## Interface` is not in CurseForge's list of game versions yet. Wait for it, or take it out.
- **A mistake in a version already released:** release the next version; do not move its tag.
