#!/usr/bin/env bash
set -euo pipefail

# Static checks for the Droidspaces packaging rules.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd -- "$script_dir/.." && pwd -P)"

die() {
    printf 'check-packaging.sh: %s\n' "$*" >&2
    exit 1
}

required_files=(
    .packaging/ubuntu2204/Dockerfile
    .packaging/ubuntu2204/fexpe/Dockerfile
    .packaging/ubuntu2204/fexpeec/Dockerfile
    .packaging/ubuntu2204/boxpe/Dockerfile
    .packaging/ubuntu2404/Dockerfile
    .packaging/ubuntu2404/wine/Dockerfile
    .packaging/ubuntu2404/wine/debian/changelog
    .packaging/ubuntu2404/wine/debian/control
    .packaging/ubuntu2404/wine/debian/rules
    .packaging/ubuntu2510/Dockerfile
    .packaging/ubuntu2510/wine/Dockerfile
    .packaging/ubuntu2510/wine/debian/changelog
    .packaging/ubuntu2510/wine/debian/control
    .packaging/ubuntu2510/wine/debian/rules
    .packaging/ubuntu2604/Dockerfile
    .packaging/ubuntu2604/wine/Dockerfile
    .packaging/debian13/Dockerfile
    .packaging/debian13/wine/Dockerfile
    .packaging/fedora43/Dockerfile
    .packaging/fedora43/wine/Dockerfile
    .packaging/arch/Dockerfile
    .packaging/arch/wine/Dockerfile
)

for file in "${required_files[@]}"; do
    [[ -s "$root/$file" ]] || die "missing packaging file: $file"
done

[[ -f "$root/.packaging/ubuntu2404/Dockerfile" ]] || die 'missing Debian cross-build base'

# All packaging Dockerfiles must use the same LLVM-MinGW release.
llvm_dates="$(grep -RhoE 'LLVMMINGW_DATE=[0-9]{8}' "$root/.packaging" | sort -u)"
[[ "$llvm_dates" == 'LLVMMINGW_DATE=20261202' ]] || \
    die "unexpected LLVMMINGW_DATE values: ${llvm_dates:-<none>}"
if grep -Rqs '20260826' "$root/.packaging"; then
    die 'stale LLVM-MinGW 20260826 reference remains in .packaging'
fi

# Fedora 44/45 reuse the Fedora 43 template through the substitutions used by
# the packaging workflow; verify those anchors are present.
fedora_base="$root/.packaging/fedora43/Dockerfile"
fedora_wine="$root/.packaging/fedora43/wine/Dockerfile"
grep -Fxq 'FROM fedora:43' "$fedora_base" || \
    die 'fedora43 foundation no longer starts with FROM fedora:43'
grep -Fq 'FROM foundationfedora43' "$fedora_wine" || \
    die 'fedora43 wine Dockerfile no longer uses foundationfedora43'
grep -Fq 'hangover-wine_HOVERSION_fedora43_aarch64.tar.zst' "$fedora_wine" || \
    die 'fedora43 wine output name anchor changed'

# Ubuntu 25.10 packages are built natively and must not carry the x86_64
# cross-build flags used by Ubuntu 24.04.
if grep -Fq -- '--host=aarch64-linux-gnu' "$root/.packaging/ubuntu2510/wine/debian/rules"; then
    die 'ubuntu2510 rules unexpectedly contain cross-build flags'
fi

# Both FEX UnixLibs must be produced by the shared runtime DEBs and installed
# by the Wine packaging paths.
for file in \
    .packaging/ubuntu2204/fexpe/Dockerfile \
    .packaging/ubuntu2204/fexpeec/Dockerfile; do
    grep -Fq 'aarch64-unix' "$root/$file" || \
        die "$file no longer installs the FEX UnixLib"
    grep -Fq 'build_unixlib' "$root/$file" || \
        die "$file no longer builds the FEX UnixLib"
done

printf 'packaging rules ok\n'
