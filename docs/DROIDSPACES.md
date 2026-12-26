# Droidspaces Hangover fork notes

This branch keeps `Goldzxcbug/hangover` as the Droidspaces packaging upstream.
Upstream Hangover is still `AndreRH/hangover`; original author, copyright and
license notices remain in the tree and in the patched components.

## Branches and ownership

- `master`: tracks `AndreRH/hangover` upstream.
- `dev`: integration branch for Droidspaces changes and candidate builds.
- `droidspaces`: stable branch used by `droidspaces-package` after on-device
  validation.

`droidspaces-package` must only switch its production source to a verified
`Goldzxcbug/hangover` commit or to the verified `droidspaces` branch.

## Component pins

The Git submodule gitlinks remain the exact source pins for Wine, FEX and
Box64. This fork's current candidate baseline is:

- Wine `4ddf1ba125d126a583e064172e1c114a3f0e6de0` (`VERSION` = 12.0-rc3)
- FEX `d4cfb1374afbbda8f3c81bd447eea2c76f41fcc7` (FEX 2612.1 maintenance tree)
- Box64 `2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a` (`ptitSeb/box64` v0.4.4)

The previous production packages were built from `mikugirls/hangover`
`237a7ac7254ba6295c6571b745cd94d68001039e`, whose Wine submodule is actually
Wine 11.17. Switching to this fork is therefore a Wine baseline change
(11.17 -> 12.0-rc3), not only a source-URL change. Treat it as a candidate and
validate it on ARM64 before promoting the stable branch.

## Release version file

`version.env` is the single source of truth for the release label, Droidspaces
revision and DXVK pin:

```text
HANGOVER_BASE_VERSION=12.0-rc3
DROIDSPACES_REVISION=1
DXVK_REPO=https://github.com/mikugirls/dxvk.git
DXVK_COMMIT=1db13be41b2efcd19304036fd370019a0443f63f
```

`scripts/version.sh` derives format-legal versions:

| Value | Pre-release (`12.0-rc3`, revision 1) | Final (`12.0`, revision 0) | Final revision (`12.0`, revision 1) |
| --- | --- | --- | --- |
| human / archive / manifest | `12.0-rc3-ds.1` | `12.0` | `12.0-ds.1` |
| DEB | `12.0~rc3~ds.1` | `12.0` | `12.0+ds.1` |
| RPM | `12.0~rc3~ds.1` | `12.0` | `12.0+ds.1` |
| Arch | `12.0rc3.ds.1` | `12.0` | `12.0.ds.1` |

The ordering old package < first candidate < later revision < final 12.0 is
tested by `scripts/tests/run.sh` using `rpm.vercmp` and `vercmp` (and
`dpkg --compare-versions` when `dpkg` is available).

The old rolling manifest did not record the exact DXVK commit. The first
candidate therefore pins the `mikugirls/dxvk` `main` head observed at migration
time, `1db13be41b2efcd19304036fd370019a0443f63f` (`RELEASE` = 3.1), in
`version.env`; it has not yet been runtime-validated on ARM64.

## Component audit status

The previous production source (`mikugirls/hangover@237a7ac`) pinned:

- Wine `f9cab34bcee33faead36716c498bf90f2feb2dd6` (`VERSION` = 11.17)
- FEX `608b8737d319bc7306a213be162da35218b82688`
- Box64 `e2219d8facce7d6223da1a28c12388d3a05a2327`

The candidate baseline advances Wine to 12.0-rc3 and uses the candidate FEX
2612.1 and Box64 v0.4.4 gitlinks above. Wine 12 already carries ARM64EC/WoW64
support, system-header NTSync detection, server fd handoff and the
server-side synchronization fallback; the only Wine change added here is the
compatibility header fallback for older build containers. No mikugirls-only
FEX or Box64 patches were ported in this round. HODLL/HODLL64, virtual memory
and loader changes, and any mikugirls-specific FEX/Box64 commits still need an
ARM64 build/runtime audit before the candidate can be promoted.

## Patches and Wine defaults

Patches live in `patches/<component>/` and are applied by
`scripts/apply-patches.sh`:

```bash
bash scripts/apply-patches.sh check
bash scripts/apply-patches.sh apply wine
bash scripts/apply-patches.sh list
```

The script verifies the full series in a temporary git worktree first, refuses
to overwrite unrelated uncommitted changes, and is idempotent when the checkout
already matches the fully patched state.

`patches/wine/0001-ntsync-compat-header.patch` provides the final Linux 6.14
NTSync userspace ABI directly on Linux instead of including the build host's
`<linux/ntsync.h>`. This covers both containers whose headers lack the header
entirely (Ubuntu 22.04/24.04) and older experimental headers such as Debian
13's Linux 6.12 header, which only defines an incomplete, incompatible
`NTSYNC_IOC_CREATE_SEM`/`NTSYNC_IOC_SEM_POST` ABI. Non-Linux builds keep
Wine's original fallback. Client and server copies are identical. Runtime
availability still comes from Wine's
`/dev/ntsync` open path and server fd handoff: when the device is missing or
not accessible, `inproc_device_fd` stays negative and Wine uses its original
server-side synchronization path.

Wine's Wayland-first / X11 fallback driver and Chinese/English font
replacements moved to `packaging/wine-defaults.inf`; inject them with:

```bash
bash scripts/apply-wine-defaults.sh wine/loader/wine.inf.in
```

All entries use AddReg flag `2` (NOCLOBBER), so existing user values are not
overwritten. The script removes accidental duplicate default lines and only
rewrites the file when content changes.

## Packaging directories

The packaging tree contains the eight Droidspaces targets (Ubuntu 24.04,
25.10, 26.04, Debian 13, Fedora 43/44/45 and Arch Linux ARM) plus the shared
Ubuntu 22.04 runtime build environment and the upstream Debian 12 rules.

- `.packaging/{ubuntu2510,fedora43,arch}` were ported from the fixed
  `mikugirls/hangover` reference and aligned to the current
  `llvm-mingw-20261202` toolchain.
- Fedora 44/45 reuse the Fedora 43 template through the workflow's
  `FROM fedora:<ver>` and `foundationfedora43` substitutions;
  `scripts/check-packaging.sh` guards those anchors.
- Ubuntu 25.10 is EOL-era; if its default APT archive is unavailable during a
  build, use the `old-releases.ubuntu.com` fallback (the package installer
  already has that fallback). Do not substitute another distribution's
  binaries.
- The Ubuntu 22.04 runtime DEBs build both FEX UnixLibs
  (`libarm64ecfex.so`, `libwow64fex.so`); Fedora/Arch packages must include
  them under `/usr/lib/wine/aarch64-unix/`.

`.github/workflows/deb.yml` is now a manual-only test build with read-only
permissions and no release uploads. Lightweight checks run through
`.github/workflows/validate.yml`.

## Local verification

```bash
bash scripts/tests/run.sh
bash scripts/apply-patches.sh list
bash scripts/check-packaging.sh
git diff --check
```

ARM64 package builds and real Wine-prefix tests require an ARM64 Docker host
or the package repository's test workflow; they are not verified by the
static checks above.
