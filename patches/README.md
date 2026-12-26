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

- `wine/0001-ntsync-compat-header.patch`: provide the final Linux 6.14 NTSync
  ABI on Linux through identical compatibility headers in
  `dlls/ntdll/unix/` and `server/`, without including the build host's
  `<linux/ntsync.h>`. This handles both missing headers and older
  experimental headers (such as Debian 13's Linux 6.12 header) whose partial
  `NTSYNC_IOC_CREATE_SEM` ABI conflicts with the final one. Non-Linux builds
  keep Wine's original fallback. Runtime availability is still decided by
  opening `/dev/ntsync`; Wine keeps its server-side synchronization fallback
  when the device is missing or not accessible.

When adding a patch, record the upstream source commit, author and license in
the patch header. Keep the Wine compatibility header copies identical.
