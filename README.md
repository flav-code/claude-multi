# claude-multi

Run several Claude Desktop apps side by side on macOS, one per account: **Claude 2**, **Claude 3**, **Claude 4**… Each one has its own Dock icon, its own sign-in and its own data.

> **Unofficial.** Not affiliated with or endorsed by Anthropic. It makes a modified local copy of Claude Desktop on your Mac, and any Claude update may break it.

## Install

Requires Claude Desktop in `/Applications/Claude.app`.

```bash
git clone https://github.com/flav-code/claude-multi.git ~/claude-multi
~/claude-multi/build.sh   # creates Claude 2
~/claude-multi/build.sh   # creates Claude 3, then 4, 5...
```

Keep the folder where it is: each app calls `build.sh` from there to rebuild itself after a Claude update.

## Sign in

The copies don't receive `claude://` links, so "Continue with Google" would land in the official app. Sign in through the official app instead, once per copy:

1. Quit Claude **and** Claude N (Cmd+Q).
2. Start the official app on Claude N's data folder (an orange Claude window opens, that's expected):
   ```bash
   open -n -a /Applications/Claude.app --args --user-data-dir="$HOME/Library/Application Support/Claude-N"
   ```
3. Sign in, then Cmd+Q.
4. Open Claude N. If macOS asks for access to the "Claude Safe Storage" keychain item, click **Always Allow** (otherwise the app can't read its session).

## Custom icon

Put a `ClaudeN.icns` next to `build.sh` (e.g. `Claude3.icns`) and run `build.sh N`. Without it, the app keeps Claude's icon but still gets its own Dock entry.

## Updates

The official Claude updates itself as usual. Each copy notices the new version on its next launch and rebuilds itself (about 5 seconds; log in `~/Library/Logs/claude-N-build.log`). Since the binary changed, macOS asks once more for keychain access: **Always Allow**.

To rebuild by hand: quit the app, run `build.sh N`, reopen it. The data folder is untouched, the session stays signed in.

If a copy closes right at launch after a Claude update, that update most likely added an entitlement that only the official signature may carry (Claude 19.6480 added `associated-domains`). Pull this repo, then rebuild by hand.

## How it works

1. APFS clone of `Claude.app` (`cp -cR`), which takes almost no disk space.
2. Patches the clone's `Info.plist`:
   - its own `CFBundleIdentifier` (`local.claude-multi.claude-N`), so the Dock and Cmd-Tab treat it as a separate app;
   - display name `Claude N`, optional icon;
   - **`CFBundleName` stays `Claude`**: Electron uses it to find its "Claude Helper" apps (otherwise `FATAL ... Unable to find helper app`);
   - removes `CFBundleURLTypes` (`claude://`) and `CFBundleDocumentTypes`, so the official app keeps them.
3. Replaces the main executable with a small `claude-N` script that:
   - refuses to start if its data folder is already used by another Claude window (Claude has no lock, two instances on one folder would corrupt it);
   - rebuilds the app when `Claude.app`'s `CFBundleVersion` changed;
   - starts the real binary with `--user-data-dir=~/Library/Application Support/Claude-N`.
4. Re-signs locally (ad hoc), without the 4 entitlements tied to Anthropic's provisioning profile (`application-identifier`, `team-identifier`, `keychain-access-groups`, `associated-domains`) and without `embedded.provisionprofile`. Otherwise macOS kills the app at launch, since the patched `Info.plist` breaks the official signature.

## What doesn't work (already tried)

- Starting `Claude.app` twice with `open -n ... --args --user-data-dir=...`: works, but the Dock mixes both windows (same icon, a click always opens the latest).
- A wrapper app that starts `/Applications/Claude.app`'s binary: macOS attaches it to the official Claude.
- A bundle of symlinks to `Claude.app`: helper processes crash (SIGTRAP).
- The `CLAUDE_USER_DATA_DIR` environment variable: ignored by the released app.

## Good to know

- `~/.claude` (the Code tab's settings and sessions) is shared by all the apps.
- Connectors whose sign-in relies on a URL scheme (e.g. Office 365's `msauth`) may not sign in from a copy.
- The copies' built-in updater can't install anything (different signature); at worst it downloads for nothing.

## Uninstall

For each copy N:

```bash
rm -rf "/Applications/Claude N.app" "$HOME/Library/Application Support/Claude-N"
```

Optional: `~/Library/Preferences/local.claude-multi.claude-N.plist`, `~/Library/Caches/local.claude-multi.claude-N`, `~/Library/Logs/claude-N-build.log`. Then delete this folder.

## License

MIT
