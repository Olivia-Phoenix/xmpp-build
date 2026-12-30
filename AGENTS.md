# AGENTS.md — xmpp-build

Workspace build tool repository (local-only, no remote) holding pinned dependency
provisioning and the cross-repo preset runner for the twelve sibling C repositories
(including `madrigal`); it has no product code and no CMake project of its own.
Every repository owns a `CMakePresets.json` with the same preset names from one
shared scheme (repo-specific warnings-as-errors variable; the combined consumer
project has only `linux-debug` and `win-debug`, and `madrigal` has no
`linux-fuzz`); `xmpp-build` supplies the shared prefixes and the full-matrix
runner.

- **Layout:** `scripts/provision-deps.sh` (WSL bash) and
  `scripts/provision-deps.ps1` (Windows PowerShell 5.1), `scripts/run-tests.sh`
  and `scripts/run-tests.ps1`, `README.md`. `.gitignore` ignores `build/` (Windows
  provisioning caches); `.gitattributes` forces LF on `*.sh`.
- **Dependency prefixes:** the prefix paths and pinned versions are machine
  facts in the system-level `AGENTS.md`. Archives are SHA-256 verified before
  extraction; both scripts skip when both config packages exist and rebuild with
  `--force` / `-Force`. Linux caches live under `~/.cache/xmpp-build`, Windows
  caches under `xmpp-build\build\deps`.
- **Provisioning commands:**
  `wsl.exe -e bash /mnt/c/Users/Olivi/Dev/xmpp-build/scripts/provision-deps.sh`
  and
  `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\Olivi\Dev\xmpp-build\scripts\provision-deps.ps1`.
- **Runner:** `run-tests.sh` / `run-tests.ps1` auto-provision when the prefix is
  missing, then for each item in dependency order run `cmake --preset`,
  `cmake --build --preset`, `ctest --preset --output-on-failure`; they continue
  after failures, print a pass/fail summary and exit non-zero if anything failed.
  Dependency order and item labels: `regionq`, `xmpp-platform`, `op_hashtable`,
  `xmpp-i18n`, `xmpp-sqlite`, `xmpp-crypto`, `xmpp-persistence`, `xmpp-auth`,
  `StanzaParser`, `StanzaGenerator`, `XmppConnection`, `consumers`
  (`xmpp-sqlite/tests/consumers`), `madrigal` (dir `madrigal`).
  `--preset`/`--repo` (bash, repeatable) and `-Preset`/`-Repo` (PowerShell,
  comma-separated arrays) narrow the run by label and intersect presets with
  each item's supported set. Full Linux run: 12 repositories × 4 presets + 3
  `linux-fuzz` + `consumers linux-debug` = 52; full Windows run: 12 repositories
  + `consumers` = 13, each `win-debug`.
- **Canonical presets:** `linux-debug`, `linux-release` (Release with asserts on),
  `linux-asan` (ASan+UBSan), `linux-tsan` (TSan), `win-debug`; plus `linux-fuzz`
  (libFuzzer smoke tests, tests off) only in `XmppConnection`, `StanzaParser` and
  `StanzaGenerator`. `consumers` has `linux-debug` and `win-debug` only;
  `madrigal` has the four non-fuzz Linux presets and `win-debug`. All presets
  enable warnings-as-errors. No container, MinGW or GCC gate.
