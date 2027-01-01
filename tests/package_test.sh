#!/usr/bin/env bash
# Checks scripts/package.sh: files left in sdcard/ by a run or a test (logs,
# backups, DISABLE, DRYRUN) must never reach the release ZIP.

set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); echo "  ok   $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL $1"; }

LEFTOVERS="DISABLE DISABLE.txt DRYRUN DRYRUN.txt green_menu_activator.log backup/efs-persist/DataPST.db.orig"

# work on a copy, without the leftovers this clone may have
mkdir "$WORK/repo"
cp -R "$ROOT/sdcard" "$ROOT/scripts" "$ROOT/LICENSE" "$WORK/repo/"
for f in $LEFTOVERS; do rm -f "$WORK/repo/sdcard/$f"; done

clean=$("$WORK/repo/scripts/package.sh" "$WORK/clean") || { echo "package.sh failed"; exit 1; }

# the ZIP is reproducible: it must not change by a single byte
for f in $LEFTOVERS; do
    mkdir -p "$(dirname "$WORK/repo/sdcard/$f")"
    echo x > "$WORK/repo/sdcard/$f"
    zip=$("$WORK/repo/scripts/package.sh" "$WORK/out") || zip=/dev/null
    if cmp -s "$clean" "$zip"; then ok "$f is not in the ZIP"; else fail "$f changes the ZIP"; fi
    rm -f "$WORK/repo/sdcard/$f"

    if git -C "$ROOT" check-ignore -q "sdcard/$f"; then ok "$f is ignored by Git"; else fail "$f is not ignored by Git"; fi
done

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
