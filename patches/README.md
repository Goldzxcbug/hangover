# Component patches

Patches are grouped by submodule component and applied in deterministic
filename order:

```text
patches/wine/*.patch
patches/fex/*.patch
patches/box64/*.patch
```

Use `scripts/apply-patches.sh check` to verify a series in a temporary git
worktree, and `scripts/apply-patches.sh apply` to apply it to a clean component
checkout. The script is idempotent when the checkout exactly matches the fully
patched state and refuses to overwrite unrelated uncommitted changes.

Current series:

- `wine/0001-ntsync-compat-header.patch`: prefer a complete system
  `<linux/ntsync.h>`, otherwise provide the missing NTSync ABI through
  identical compatibility headers in `dlls/ntdll/unix/` and `server/`.
  Runtime availability is still decided by opening `/dev/ntsync`; Wine keeps
  its server-side synchronization fallback when the device is missing or not
  accessible.

When adding a patch, record the upstream source commit, author and license in
the patch header. Keep the Wine compatibility header copies identical.
