#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd -- "$script_dir/../.." && pwd -P)"
work="$(mktemp -d "${TMPDIR:-/tmp}/hangover-tests.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

pass() {
    printf 'ok - %s\n' "$*"
}

assert_eq() {
    local expected="$1" actual="$2" message="$3"
    [[ "$expected" == "$actual" ]] || fail "$message: expected '$expected', got '$actual'"
}

echo '== shell syntax =='
while IFS= read -r file; do
    bash -n "$file" || fail "bash -n $file"
done < <(find "$root/scripts" -type f -name '*.sh' -print | LC_ALL=C sort)
pass 'bash -n'

echo '== version mapping =='
VERSION_SCRIPT="$root/scripts/version.sh"
assert_eq '12.0-rc3-ds.1' "$(bash "$VERSION_SCRIPT" --format human)" 'human version'
assert_eq '12.0~rc3~ds.1' "$(bash "$VERSION_SCRIPT" --format deb)" 'deb version'
assert_eq '12.0~rc3~ds.1' "$(bash "$VERSION_SCRIPT" --format rpm)" 'rpm version'
assert_eq '12.0rc3.ds.1' "$(bash "$VERSION_SCRIPT" --format arch)" 'arch version'
assert_eq '1db13be41b2efcd19304036fd370019a0443f63f' \
    "$(bash "$VERSION_SCRIPT" --format dxvk-commit)" 'dxvk commit'

cat > "$work/final-version.env" <<'EOF'
HANGOVER_BASE_VERSION=12.0
DROIDSPACES_REVISION=0
DXVK_REPO=https://github.com/mikugirls/dxvk.git
DXVK_COMMIT=1db13be41b2efcd19304036fd370019a0443f63f
EOF
assert_eq '12.0' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-version.env" --format human)" 'final human'
assert_eq '12.0' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-version.env" --format deb)" 'final deb'
assert_eq '12.0' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-version.env" --format rpm)" 'final rpm'
assert_eq '12.0' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-version.env" --format arch)" 'final arch'

cat > "$work/final-rev.env" <<'EOF'
HANGOVER_BASE_VERSION=12.0
DROIDSPACES_REVISION=1
DXVK_REPO=https://github.com/mikugirls/dxvk.git
DXVK_COMMIT=1db13be41b2efcd19304036fd370019a0443f63f
EOF
assert_eq '12.0-ds.1' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-rev.env" --format human)" 'final revision human'
assert_eq '12.0+ds.1' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-rev.env" --format deb)" 'final revision deb'
assert_eq '12.0+ds.1' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-rev.env" --format rpm)" 'final revision rpm'
assert_eq '12.0.ds.1' "$(bash "$VERSION_SCRIPT" --version-file "$work/final-rev.env" --format arch)" 'final revision arch'
pass 'version script outputs'

echo '== version ordering =='
deb_new='12.0~rc3~ds.1'
deb_rev='12.0~rc3~ds.2'
deb_final='12.0'
deb_final_rev='12.0+ds.1'
deb_old='11.16-10-g237a7ac7~noble'

rpm_new='12.0~rc3~ds.1'
rpm_rev='12.0~rc3~ds.2'
rpm_final='12.0'
rpm_final_rev='12.0+ds.1'
rpm_old='11.16.10.g237a7ac7'

arch_new='12.0rc3.ds.1'
arch_rev='12.0rc3.ds.2'
arch_final='12.0'
arch_final_rev='12.0.ds.1'
arch_old='11.16.10.g237a7ac7'

if command -v vercmp >/dev/null 2>&1; then
    check_arch_lt() {
        local older="$1" newer="$2"
        [[ "$(vercmp "$older" "$newer")" == -1 ]] || \
            fail "vercmp: expected $older < $newer"
    }
    check_arch_lt "$arch_old" "$arch_new"
    check_arch_lt "$arch_new" "$arch_rev"
    check_arch_lt "$arch_rev" "$arch_final"
    check_arch_lt "$arch_final" "$arch_final_rev"
    pass 'Arch vercmp ordering'
else
    printf 'skip - vercmp not installed\n'
fi

if command -v rpm >/dev/null 2>&1; then
    rpm_vercmp() {
        rpm --eval "%{lua: io.write(rpm.vercmp('$1','$2'))}" | tr -d ' \n'
    }
    check_rpm_lt() {
        local older="$1" newer="$2"
        [[ "$(rpm_vercmp "$older" "$newer")" == -1 ]] || \
            fail "rpm.vercmp: expected $older < $newer"
    }
    check_rpm_lt "$rpm_old" "$rpm_new"
    check_rpm_lt "$rpm_new" "$rpm_rev"
    check_rpm_lt "$rpm_rev" "$rpm_final"
    check_rpm_lt "$rpm_final" "$rpm_final_rev"
    pass 'RPM rpm.vercmp ordering'
else
    printf 'skip - rpm not installed\n'
fi

if command -v dpkg >/dev/null 2>&1; then
    check_deb_lt() {
        local older="$1" newer="$2"
        dpkg --compare-versions "$older" lt "$newer" || \
            fail "dpkg: expected $older < $newer"
    }
    check_deb_lt "$deb_old" "$deb_new"
    check_deb_lt "$deb_new" "$deb_rev"
    check_deb_lt "$deb_rev" "$deb_final"
    check_deb_lt "$deb_final" "$deb_final_rev"
    pass 'Debian dpkg --compare-versions ordering'
else
    # Local Manjaro hosts do not ship dpkg; keep a strict check using the
    # Debian version comparison rules as a fallback and print the equivalent
    # dpkg commands for validation on Debian/Ubuntu.
    python3 - "$deb_old" "$deb_new" "$deb_rev" "$deb_final" "$deb_final_rev" <<'PY'
import sys

def split(v):
    epoch = 0
    if ':' in v:
        e, v = v.split(':', 1)
        epoch = int(e)
    if '-' in v:
        upstream, revision = v.rsplit('-', 1)
    else:
        upstream, revision = v, ''
    return epoch, upstream, revision

def order(c):
    if c == '~':
        return -1
    if not c:
        return 0
    if c.isalpha():
        return ord(c)
    return ord(c) + 256

def verrevcmp(a, b):
    i = j = 0
    while i < len(a) or j < len(b):
        while (i < len(a) and not a[i].isdigit()) or (j < len(b) and not b[j].isdigit()):
            ac = a[i] if i < len(a) and not a[i].isdigit() else ''
            bc = b[j] if j < len(b) and not b[j].isdigit() else ''
            if order(ac) != order(bc):
                return order(ac) - order(bc)
            i += 1 if ac else 0
            j += 1 if bc else 0
        while i < len(a) and a[i] == '0': i += 1
        while j < len(b) and b[j] == '0': j += 1
        first_diff = 0
        while i < len(a) and a[i].isdigit() and j < len(b) and b[j].isdigit():
            if first_diff == 0:
                first_diff = ord(a[i]) - ord(b[j])
            i += 1
            j += 1
        if i < len(a) and a[i].isdigit():
            return 1
        if j < len(b) and b[j].isdigit():
            return -1
        if first_diff:
            return first_diff
    return 0

def cmp_deb(a, b):
    ea, ua, ra = split(a)
    eb, ub, rb = split(b)
    if ea != eb:
        return -1 if ea < eb else 1
    c = verrevcmp(ua, ub)
    if c:
        return -1 if c < 0 else 1
    c = verrevcmp(ra, rb)
    return 0 if c == 0 else (-1 if c < 0 else 1)

versions = sys.argv[1:]
for older, newer in zip(versions, versions[1:]):
    if not cmp_deb(older, newer) < 0:
        raise SystemExit(f"expected {older} < {newer}")
PY
    printf 'skip - dpkg not installed; validated Debian version rules and printed fallback check\n'
    printf 'info - dpkg verification commands:\n'
    printf '  dpkg --compare-versions %q lt %q\n' "$deb_old" "$deb_new"
    printf '  dpkg --compare-versions %q lt %q\n' "$deb_new" "$deb_rev"
    printf '  dpkg --compare-versions %q lt %q\n' "$deb_rev" "$deb_final"
    printf '  dpkg --compare-versions %q lt %q\n' "$deb_final" "$deb_final_rev"
fi

echo '== wine defaults =='
wine_inf="$work/wine.inf.in"
cat > "$wine_inf" <<'EOF'
[Version]
Signature="$WINE$"

[CurrentVersion]
"CurrentVersion"="10.0"

[Other]
HKCU,Software\Wine\Drivers,"Graphics",2,"x11"
EOF
defaults_script="$root/scripts/apply-wine-defaults.sh"
if bash "$defaults_script" --check "$wine_inf" >/dev/null 2>&1; then
    fail 'wine defaults --check should fail before injection'
fi
bash "$defaults_script" "$wine_inf" >/dev/null
bash "$defaults_script" --check "$wine_inf" >/dev/null
bash "$defaults_script" "$wine_inf" >/dev/null
[[ "$(grep -c '^HKCU,Software\\Wine\\Drivers,"Graphics",2,.*wayland,x11' "$wine_inf")" -eq 1 ]] || \
    fail 'Graphics default should be inserted exactly once'
[[ "$(grep -c '^HKCU,Software\\Wine\\Fonts\\Replacements,"Arial",2,"Liberation Sans"$' "$wine_inf")" -eq 1 ]] || \
    fail 'font replacement missing or duplicated'
[[ "$(grep -c '^HKCU,Software\\Wine\\Fonts\\Replacements,"Times New Roman",2,"Liberation Serif"$' "$wine_inf")" -eq 1 ]] || \
    fail 'font replacement count wrong'
grep -Fq '"CurrentVersion"="10.0"' "$wine_inf" || fail 'existing wine.inf content was lost'
grep -Fq 'HKCU,Software\Wine\Drivers,"Graphics",2,"x11"' "$wine_inf" || \
    fail 'existing (non-default) registry line was lost'
bad_inf="$work/bad-wine.inf.in"
printf '[Version]\n' > "$bad_inf"
if bash "$defaults_script" "$bad_inf" >/dev/null 2>&1; then
    fail 'wine defaults should reject missing [CurrentVersion]'
fi
pass 'wine defaults idempotence and checks'

echo '== patch tool =='
fixture="$work/patch-root"
mkdir -p "$fixture/patches/demo" "$fixture/demo"
cat > "$fixture/demo/file.txt" <<'EOF'
alpha
beta
EOF
git -C "$fixture/demo" init -q
git -C "$fixture/demo" config user.email test@example.invalid
git -C "$fixture/demo" config user.name test
git -C "$fixture/demo" add file.txt
git -C "$fixture/demo" commit -qm base
cat > "$fixture/patches/demo/0001-change.patch" <<'EOF'
diff --git a/file.txt b/file.txt
--- a/file.txt
+++ b/file.txt
@@ -1,2 +1,3 @@
 alpha
-beta
+beta
+gamma
EOF
patch_tool="$root/scripts/apply-patches.sh"
bash "$patch_tool" --root "$fixture" check demo >/dev/null
bash "$patch_tool" --root "$fixture" apply demo >/dev/null
[[ "$(cat "$fixture/demo/file.txt")" == $'alpha\nbeta\ngamma' ]] || fail 'patch apply output wrong'
bash "$patch_tool" --root "$fixture" apply demo >/dev/null
[[ "$(grep -c '^gamma$' "$fixture/demo/file.txt")" -eq 1 ]] || fail 'patch re-apply duplicated change'
bash "$patch_tool" --root "$fixture" check demo >/dev/null
printf 'dirty\n' >> "$fixture/demo/file.txt"
if bash "$patch_tool" --root "$fixture" apply demo >/dev/null 2>&1; then
    fail 'patch tool should refuse a dirty working tree'
fi
git -C "$fixture/demo" checkout -q -- file.txt
cat > "$fixture/patches/demo/0002-conflict.patch" <<'EOF'
diff --git a/file.txt b/file.txt
--- a/file.txt
+++ b/file.txt
@@ -1,2 +1,2 @@
-missing
+replacement
+extra
EOF
if bash "$patch_tool" --root "$fixture" check demo >/dev/null 2>&1; then
    fail 'patch tool should reject a conflicting series'
fi
pass 'patch tool check/apply/idempotence/conflicts'

echo '== packaging layout =='
bash "$root/scripts/check-packaging.sh" >/dev/null
pass 'packaging layout and Fedora template anchors'

echo 'ALL TESTS PASSED'
