#!/usr/bin/env bash
set -euo pipefail

# Inspect and apply per-component patch series stored in patches/<component>/.
# Patches are verified in a temporary git worktree first so a failing series
# never leaves the real checkout half-patched. Re-running is idempotent when
# the working tree exactly matches the fully patched state.

usage() {
    cat <<'EOF'
Usage: apply-patches.sh [--root DIR] <check|apply|list> [component...]

Components default to: wine fex box64

Commands:
  list    show ordered patches for each component
  check   verify the patch series in a temporary worktree (no changes)
  apply   verify in a temporary worktree, then apply to the clean checkout
EOF
}

die() {
    printf 'apply-patches.sh: %s\n' "$*" >&2
    exit 1
}

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd -- "$script_dir/.." && pwd -P)"
command_name=''
components=()

while (($#)); do
    case "$1" in
        --root)
            (($# >= 2)) || die '--root requires a path'
            root="$(cd -- "$2" && pwd -P)" || die "root not found: $2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            while (($#)); do
                if [[ -z "$command_name" ]]; then
                    command_name="$1"
                else
                    components+=("$1")
                fi
                shift
            done
            ;;
        -*)
            die "unknown option: $1"
            ;;
        *)
            if [[ -z "$command_name" ]]; then
                command_name="$1"
            else
                components+=("$1")
            fi
            shift
            ;;
    esac
done

[[ -n "$command_name" ]] || { usage >&2; exit 2; }
case "$command_name" in
    list|check|apply) ;;
    *) die "unknown command: $command_name" ;;
esac

if ((${#components[@]} == 0)); then
    components=(wine fex box64)
fi

for component in "${components[@]}"; do
    [[ "$component" =~ ^[A-Za-z0-9_.-]+$ ]] || die "invalid component name: $component"
done

patch_files=()
collect_patches() {
    local component="$1"
    local patch_dir="$root/patches/$component"
    local file
    patch_files=()
    [[ -d "$patch_dir" ]] || return 0
    while IFS= read -r file; do
        [[ -n "$file" ]] && patch_files+=("$file")
    done < <(find "$patch_dir" -maxdepth 1 -type f -name '*.patch' -print | LC_ALL=C sort)
    ((${#patch_files[@]} > 0)) || return 0
    return 1
}

if [[ "$command_name" == list ]]; then
    for component in "${components[@]}"; do
        if collect_patches "$component"; then
            printf '%s: (none)\n' "$component"
        else
            printf '%s:\n' "$component"
            for file in "${patch_files[@]}"; do
                printf '  %s\n' "${file#"$root/patches/$component/"}"
            done
        fi
    done
    exit 0
fi

state_diff_matches_expected() {
    local dir="$1" temp_index="$2" expected_file="$3"
    local actual_file="$4"
    : > "$temp_index"
    rm -f -- "$temp_index"
    if ! GIT_INDEX_FILE="$temp_index" git -C "$dir" read-tree HEAD >/dev/null 2>&1; then
        return 1
    fi
    if ! GIT_INDEX_FILE="$temp_index" git -C "$dir" add -A >/dev/null 2>&1; then
        return 1
    fi
    if ! GIT_INDEX_FILE="$temp_index" git -C "$dir" diff --cached --binary --no-ext-diff HEAD > "$actual_file" 2>/dev/null; then
        return 1
    fi
    cmp -s "$expected_file" "$actual_file"
}

tmp_parent=''
tmp_wt=''
component_dir=''
cleanup_temp() {
    if [[ -n "$tmp_parent" && -n "$tmp_wt" && -n "$component_dir" ]]; then
        git -C "$component_dir" worktree remove --force "$tmp_wt" >/dev/null 2>&1 || true
    fi
    if [[ -n "$tmp_parent" ]]; then
        rm -rf -- "$tmp_parent"
    fi
    tmp_parent=''
    tmp_wt=''
}
trap cleanup_temp EXIT

for component in "${components[@]}"; do
    if collect_patches "$component"; then
        printf '[patches] %s: no patches\n' "$component"
        continue
    fi
    component_dir="$root/$component"
    [[ -d "$component_dir" ]] || die "$component: directory not found: $component_dir"
    git -C "$component_dir" rev-parse --git-dir >/dev/null 2>&1 || \
        die "$component: not a git checkout (submodule not initialized?): $component_dir"
    git -C "$component_dir" rev-parse --verify HEAD >/dev/null 2>&1 || \
        die "$component: checkout has no HEAD"

    tmp_parent="$(mktemp -d "${TMPDIR:-/tmp}/hangover-patches.XXXXXXXX")"
    tmp_wt="$tmp_parent/worktree"
    expected_diff="$tmp_parent/expected.diff"
    actual_diff="$tmp_parent/actual.diff"
    temp_index="$tmp_parent/index"

    if ! git -C "$component_dir" worktree add --quiet --detach "$tmp_wt" HEAD >/dev/null 2>&1; then
        die "$component: failed to create temporary worktree from HEAD"
    fi

    for patch in "${patch_files[@]}"; do
        patch_name="${patch#"$root/patches/$component/"}"
        if ! git -C "$tmp_wt" apply --check "$patch" >/dev/null 2>&1; then
            die "$component: patch does not apply cleanly: $patch_name"
        fi
        if ! git -C "$tmp_wt" apply "$patch" >/dev/null 2>&1; then
            die "$component: failed to apply in temporary worktree: $patch_name"
        fi
    done

    git -C "$tmp_wt" add -A >/dev/null 2>&1
    git -C "$tmp_wt" diff --cached --binary --no-ext-diff HEAD > "$expected_diff"

    real_dirty=false
    if [[ -n "$(git -C "$component_dir" status --porcelain --untracked-files=all)" ]]; then
        real_dirty=true
    fi

    if [[ "$real_dirty" == false ]]; then
        if [[ "$command_name" == check ]]; then
            printf '[patches] %s: ok (%d patch(es), clean checkout)\n' "$component" "${#patch_files[@]}"
            cleanup_temp
            continue
        fi
        for patch in "${patch_files[@]}"; do
            patch_name="${patch#"$root/patches/$component/"}"
            git -C "$component_dir" apply --check "$patch" >/dev/null 2>&1 || \
                die "$component: patch does not apply to checkout: $patch_name"
            git -C "$component_dir" apply "$patch" || \
                die "$component: failed to apply patch: $patch_name"
        done
        if ! state_diff_matches_expected "$component_dir" "$temp_index" "$expected_diff" "$actual_diff"; then
            die "$component: applied result does not match verified temporary worktree"
        fi
        printf '[patches] %s: applied %d patch(es)\n' "$component" "${#patch_files[@]}"
        cleanup_temp
        continue
    fi

    if state_diff_matches_expected "$component_dir" "$temp_index" "$expected_diff" "$actual_diff"; then
        printf '[patches] %s: already applied (%d patch(es))\n' "$component" "${#patch_files[@]}"
        cleanup_temp
        continue
    fi

    die "$component: working tree has local changes or a partial patch state; refusing to modify it"
done
