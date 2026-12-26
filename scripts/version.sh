#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: version.sh [--version-file PATH] [--format FMT]

Reads version.env and prints one of:
  human, deb, rpm, arch, revision, base, dxvk-repo, dxvk-commit, kv, all
EOF
}

die() {
    printf 'version.sh: %s\n' "$*" >&2
    exit 1
}

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
version_file="$script_dir/../version.env"
format=human

while (($#)); do
    case "$1" in
        --version-file)
            (($# >= 2)) || die '--version-file requires a path'
            version_file="$2"
            shift 2
            ;;
        --format)
            (($# >= 2)) || die '--format requires a value'
            format="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "unknown argument: $1"
            ;;
    esac
done

[[ -f "$version_file" ]] || die "version file not found: $version_file"

HANGOVER_BASE_VERSION=
DROIDSPACES_REVISION=
DXVK_REPO=
DXVK_COMMIT=

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" == *=* ]] || die "invalid line in $version_file: $line"
    key="${line%%=*}"
    value="${line#*=}"
    case "$key" in
        HANGOVER_BASE_VERSION) HANGOVER_BASE_VERSION="$value" ;;
        DROIDSPACES_REVISION) DROIDSPACES_REVISION="$value" ;;
        DXVK_REPO) DXVK_REPO="$value" ;;
        DXVK_COMMIT) DXVK_COMMIT="$value" ;;
        *) die "unknown key in $version_file: $key" ;;
    esac
done < "$version_file"

[[ "$HANGOVER_BASE_VERSION" =~ ^[0-9]+(\.[0-9]+)*(-[A-Za-z0-9.]+)?$ ]] || \
    die "invalid HANGOVER_BASE_VERSION: ${HANGOVER_BASE_VERSION:-<empty>}"
[[ "$DROIDSPACES_REVISION" =~ ^[0-9]+$ ]] || \
    die "invalid DROIDSPACES_REVISION: ${DROIDSPACES_REVISION:-<empty>}"
[[ "$DXVK_REPO" =~ ^[A-Za-z0-9._+:/@-]+$ ]] || \
    die "invalid DXVK_REPO: ${DXVK_REPO:-<empty>}"
[[ "$DXVK_COMMIT" =~ ^[0-9a-f]{40}$ ]] || \
    die "invalid DXVK_COMMIT (expected full lowercase SHA-1): ${DXVK_COMMIT:-<empty>}"

base="${HANGOVER_BASE_VERSION}"
revision="$DROIDSPACES_REVISION"

if [[ "$base" == *-* ]]; then
    prerelease="${base#*-}"
    release="${base%%-*}"
    deb_base="${release}~${prerelease}"
    arch_base="${release}${prerelease}"
else
    release="$base"
    deb_base="$base"
    arch_base="$base"
fi

if [[ "$revision" == 0 ]]; then
    human_version="$base"
    deb_version="$deb_base"
    rpm_version="$deb_base"
    arch_version="$arch_base"
else
    human_version="${base}-ds.${revision}"
    if [[ "$base" == *-* ]]; then
        deb_version="${deb_base}~ds.${revision}"
        rpm_version="${deb_base}~ds.${revision}"
        arch_version="${arch_base}.ds.${revision}"
    else
        deb_version="${deb_base}+ds.${revision}"
        rpm_version="${deb_base}+ds.${revision}"
        arch_version="${arch_base}.ds.${revision}"
    fi
fi

case "$format" in
    human) printf '%s\n' "$human_version" ;;
    deb) printf '%s\n' "$deb_version" ;;
    rpm) printf '%s\n' "$rpm_version" ;;
    arch) printf '%s\n' "$arch_version" ;;
    revision) printf '%s\n' "$revision" ;;
    base) printf '%s\n' "$base" ;;
    dxvk-repo) printf '%s\n' "$DXVK_REPO" ;;
    dxvk-commit) printf '%s\n' "$DXVK_COMMIT" ;;
    kv)
        printf 'hangover_base_version=%s\n' "$base"
        printf 'droidspaces_revision=%s\n' "$revision"
        printf 'human_version=%s\n' "$human_version"
        printf 'deb_version=%s\n' "$deb_version"
        printf 'rpm_version=%s\n' "$rpm_version"
        printf 'arch_version=%s\n' "$arch_version"
        printf 'dxvk_repo=%s\n' "$DXVK_REPO"
        printf 'dxvk_commit=%s\n' "$DXVK_COMMIT"
        ;;
    all)
        printf 'hangover_base_version=%s\n' "$base"
        printf 'droidspaces_revision=%s\n' "$revision"
        printf 'human_version=%s\n' "$human_version"
        printf 'deb_version=%s\n' "$deb_version"
        printf 'rpm_version=%s\n' "$rpm_version"
        printf 'arch_version=%s\n' "$arch_version"
        printf 'dxvk_repo=%s\n' "$DXVK_REPO"
        printf 'dxvk_commit=%s\n' "$DXVK_COMMIT"
        ;;
    *)
        die "unsupported format: $format"
        ;;
esac
