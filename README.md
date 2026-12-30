# xmpp-build

Provisioning and preset-runner scripts for the twelve sibling C repositories
and the combined consumer project (`xmpp-sqlite/tests/consumers`):

`XmppConnection`, `StanzaParser`, `StanzaGenerator`, `xmpp-auth`, `xmpp-crypto`,
`xmpp-i18n`, `madrigal`, `xmpp-persistence`, `xmpp-platform`, `xmpp-sqlite`,
`regionq`, and `op_hashtable`.

Each repository carries its own `CMakePresets.json`. This repository holds the
shared pinned dependency provisioning and the runner that executes the presets in
dependency order.

## Canonical toolchains

- **Linux/WSL:** Clang 18 at `/usr/bin/clang-18`, Ninja generator.
- **Windows:** MSVC 19.44 ARM64 via generator `Visual Studio 17 2022`, architecture `ARM64`.

## Shared dependency prefixes

| Platform | Prefix | Contents |
| --- | --- | --- |
| Linux/WSL | `$HOME/.local/xmpp-deps` (`~/.local/xmpp-deps`) | mbedTLS 3.6.4 (`lib/cmake/MbedTLS/MbedTLSConfig.cmake`), Expat 2.7.1 (`lib/cmake/expat-2.7.1/expat-config.cmake`), static Release libraries |
| Windows | `C:\Users\Olivi\Dev\deps\msvc-arm64` (from each repo: `${sourceDir}/../deps/msvc-arm64`) | mbedTLS 3.6.4 Debug+Release (`MbedTLSConfig.cmake`, `mbedcrypto*.lib`), Expat 2.7.1 Debug+Release (`expat-config.cmake`, `expat-debug.cmake`/`expat-release.cmake`) |

Pinned archives (SHA-256 verified before extraction):

- mbedTLS 3.6.4: `https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.4/mbedtls-3.6.4.tar.bz2`
  SHA-256 `ec35b18a6c593cf98c3e30db8b98ff93e8940a8c4e690e66b41dfc011d678110`
- Expat 2.7.1: `https://github.com/libexpat/libexpat/releases/download/R_2_7_1/expat-2.7.1.tar.gz`
  SHA-256 `0cce2e6e69b327fc607b8ff264f4b66bdf71ead55a87ffd5f3143f535f15cfa2`

## Provisioning dependencies

Linux/WSL (downloads, sources and build trees go under `~/.cache/xmpp-build`):

```bash
wsl.exe -e bash /mnt/c/Users/Olivi/Dev/xmpp-build/scripts/provision-deps.sh
wsl.exe -e bash /mnt/c/Users/Olivi/Dev/xmpp-build/scripts/provision-deps.sh --force
```

Windows (downloads, sources and build trees go under `xmpp-build\build\deps`,
which is git-ignored):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\Olivi\Dev\xmpp-build\scripts\provision-deps.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\Olivi\Dev\xmpp-build\scripts\provision-deps.ps1 -Force
```

Both scripts skip with a message and exit 0 when both dependency CMake config
files already exist under the prefix. `--force` / `-Force` rebuilds and
reinstalls both projects.

## Running the preset matrix

Linux/WSL:

```bash
wsl.exe -e bash /mnt/c/Users/Olivi/Dev/xmpp-build/scripts/run-tests.sh
wsl.exe -e bash /mnt/c/Users/Olivi/Dev/xmpp-build/scripts/run-tests.sh --preset linux-debug --repo xmpp-platform
```

Windows:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\Olivi\Dev\xmpp-build\scripts\run-tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\Olivi\Dev\xmpp-build\scripts\run-tests.ps1 -Preset win-debug -Repo xmpp-platform
```

`--repo` / `-Repo` keeps only items with a matching label; `--preset` /
`-Preset` intersects the requested presets with each item's supported presets,
skipping items whose intersection is empty. With neither option, every
supported preset of every item runs. In Bash, repeat the flag to pass several
values (`--preset linux-debug --preset linux-release --repo StanzaParser --repo
XmppConnection`). In PowerShell, a named parameter can be given only once
(repeating `-Preset a -Preset b` fails parameter binding), so pass
comma-separated values instead (`-Preset win-debug`, `-Repo
StanzaParser,XmppConnection`, or `-Preset NAME1,NAME2`); comma-separated values
are split into a list both in a PowerShell session and when passed through
`powershell -File`. The Windows runner supports `win-debug`; the Linux runner supports
`linux-debug`, `linux-release`, `linux-asan`, `linux-tsan` and (for the
fuzz-capable items) `linux-fuzz`.

If the platform prefix is missing, the runner runs the corresponding provisioning
script first. For each `(item, preset)` it runs `cmake --preset`, then
`cmake --build --preset`, then `ctest --preset --output-on-failure`. It continues
after failures, prints a pass/fail summary with the failed pairs, and exits
non-zero if anything failed.

### Item labels, in dependency order

1. `regionq`
2. `xmpp-platform`
3. `op_hashtable`
4. `xmpp-i18n`
5. `xmpp-sqlite`
6. `xmpp-crypto`
7. `xmpp-persistence`
8. `xmpp-auth`
9. `StanzaParser`
10. `StanzaGenerator`
11. `XmppConnection`
12. `consumers` (`xmpp-sqlite/tests/consumers`)
13. `madrigal`

### Preset names

- Linux/WSL: `linux-debug`, `linux-release` (asserts on), `linux-asan` (ASan+UBSan), `linux-tsan` (TSan); `linux-fuzz` (tests off, libFuzzer targets) on `StanzaParser`, `StanzaGenerator` and `XmppConnection` only. `consumers` has `linux-debug` only; `madrigal` supports the four non-fuzz Linux presets.
- Windows: `win-debug` (Debug, MSVC ARM64) on every item.

### Full-run counts

With neither `--repo`/`-Repo` nor `--preset`/`-Preset` given:

- Linux/WSL: 12 repositories × 4 presets + 3 `linux-fuzz` + `consumers` (`linux-debug`) = **52** runs (`Summary: 52 passed, 0 failed`).
- Windows: 12 repositories + `consumers`, each `win-debug` = **13** runs (`Summary: 13 passed, 0 failed`).
