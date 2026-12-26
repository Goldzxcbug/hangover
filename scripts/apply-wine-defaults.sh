#!/usr/bin/env bash
set -euo pipefail

# Inject the Droidspaces Wine registry defaults into loader/wine.inf.in.
# AddReg flag 2 (NOCLOBBER) preserves values already set by the user.
# The operation is idempotent and leaves unrelated content untouched.

usage() {
    cat <<'EOF'
Usage: apply-wine-defaults.sh [--defaults FILE] [--check] WINE_INF_IN

Options:
  --defaults FILE  registry defaults file (default: packaging/wine-defaults.inf)
  --check          do not modify WINE_INF_IN; exit 1 if it would change
EOF
}

die() {
    printf 'apply-wine-defaults.sh: %s\n' "$*" >&2
    exit 1
}

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
defaults_file="$script_dir/../packaging/wine-defaults.inf"
check_only=false
target=''

while (($#)); do
    case "$1" in
        --defaults)
            (($# >= 2)) || die '--defaults requires a path'
            defaults_file="$2"
            shift 2
            ;;
        --check)
            check_only=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            while (($#)); do
                [[ -z "$target" ]] || die 'only one WINE_INF_IN may be given'
                target="$1"
                shift
            done
            ;;
        -*)
            die "unknown option: $1"
            ;;
        *)
            [[ -z "$target" ]] || die 'only one WINE_INF_IN may be given'
            target="$1"
            shift
            ;;
    esac
done

[[ -n "$target" ]] || die 'WINE_INF_IN is required'
[[ -f "$target" && ! -L "$target" ]] || die "input file not found: $target"
[[ -s "$defaults_file" ]] || die "defaults file not found or empty: $defaults_file"
[[ "$(grep -c '^\[CurrentVersion\]$' "$target" || true)" -eq 1 ]] || \
    die "expected exactly one [CurrentVersion] section in $target"

# Keep the defaults file strict: one registry assignment per line.
while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" == HKCU,* ]] || die "invalid defaults line: $line"
done < "$defaults_file"

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/hangover-wine-defaults.XXXXXXXX")"
trap 'rm -rf -- "$tmp_dir"' EXIT
updated="$tmp_dir/wine.inf.in"

awk -v defaults_file="$defaults_file" '
    BEGIN {
        while ((getline line < defaults_file) > 0) {
            sub(/\r$/, "", line)
            if (line == "" || line ~ /^#/) continue
            defaults[line] = 1
        }
        close(defaults_file)
    }
    {
        line = $0
        sub(/\r$/, "", line)
        if (line in defaults) next
        if (line == "[CurrentVersion]" && !inserted) {
            print line
            while ((getline default_line < defaults_file) > 0) {
                sub(/\r$/, "", default_line)
                if (default_line == "" || default_line ~ /^#/) continue
                print default_line
            }
            close(defaults_file)
            inserted = 1
            next
        }
        print
    }
    END {
        if (!inserted) exit 1
    }
' "$target" > "$updated" || die "failed to update $target"

if ! cmp -s "$target" "$updated"; then
    if [[ "$check_only" == true ]]; then
        die "$target is missing Droidspaces registry defaults or contains duplicates"
    fi
    chmod --reference="$target" "$updated"
    mv -f -- "$updated" "$target"
fi

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$(grep -Fxc -- "$line" "$target")" -eq 1 ]] || \
        die "default entry is not present exactly once in $target: $line"
done < "$defaults_file"

if [[ "$check_only" == true ]]; then
    printf 'wine defaults ok: %s\n' "$target"
else
    printf 'applied wine defaults: %s\n' "$target"
fi
