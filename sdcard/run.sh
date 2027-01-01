#!/bin/ksh
# =============================================================================
# Audi MMI 3G - Green Engineering Menu Activator
# https://github.com/50bvd/mmi3g-green-menu-activator
# =============================================================================
# Original method: Vlasoff / Keldo (2016); reference method: DrGER2
# (github.com/DrGER2/MMI3G-GEM-Enable)
# Maintained by:   Loup LIGNON KRASNIQI (50bvd) - BSD 2-Clause License
#
# Started by copie_scr.sh (decoded by the MMI's proc_scriptlauncher) when the
# SD card is inserted. Sets the existing Green Engineering Menu record
# (tb_intvalues: pst_namespace=4, pst_key=4100) in the persistence databases
# of /mnt/efs-persist and /mnt/hmisql, the same flag VCDS/ODIS sets through
# control unit 5F. /HBpersistence is never touched (it has its own CRC file).
#
# Safety rules followed by this script:
#   - nothing is changed before the start screen is confirmed;
#   - a database that does not exist is never created;
#   - every database is backed up to the SD card, and the backup is checked
#     with PRAGMA integrity_check, before it is changed;
#   - the first backup ever made (*.orig) is never overwritten;
#   - only the existing record is updated: no row is added or deleted;
#   - each change is one SQL statement (all or nothing) and is read back;
#   - a database that already has the right value is left untouched.
#
# Files at the root of the SD card change what the script does:
#   DRYRUN (or DRYRUN.txt)   test only: checks and backs up, changes nothing
#   DISABLE (or DISABLE.txt) switches the menu off again (value 0)
# Upper or lower case, and with any extension.
#
# Runs under the QNX 6 Korn shell (pdksh): keep to POSIX sh features.
# =============================================================================

VERSION=1.2.2

PST_NAMESPACE=4
PST_KEY=4100
PST_VALUE=1

# --- Paths -------------------------------------------------------------------
# copie_scr.sh passes the SD card mount point (e.g. /mnt/sdcard10t12) as $1.
# Without it, the directory of this script is the SD card.
if [ -n "$1" ] && [ -d "$1" ]; then
    SDPath=$1
else
    case "$0" in
        */*) SDPath=${0%/*} ;;
        *)   SDPath=. ;;
    esac
fi
SDPath=$(cd "$SDPath" && pwd)

# GEM_* variables are only used by the tests (tests/run_test.sh). They are
# never set on the car, where the defaults below apply.
SYSROOT=${GEM_SYSROOT:-}
SQLITE=${GEM_SQLITE:-$SDPath/utils/sqlite3}
SHOWSCREEN=${GEM_SHOWSCREEN:-$SDPath/utils/showScreen}

LOG=$SDPath/green_menu_activator.log
BACKUP=$SDPath/backup

# name:path of the persistence databases (flash copy and HMI copy), as in
# DrGER2's reference script
DATABASES="efs-persist:$SYSROOT/mnt/efs-persist/DataPST.db
hmisql:$SYSROOT/mnt/hmisql/DataPST.db"

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null)
[ -n "$STAMP" ] || STAMP=run$$

# --- Helpers -----------------------------------------------------------------
log() {
    echo "$*" >> "$LOG"
}

# sql <database> <SQL>: errors go to the log. The MMI may hold a lock on the
# database for a moment, so a failed call is tried up to three times.
# A failed call changes nothing: several statements run as one transaction.
sql() {
    typeset try
    try=1
    while ! "$SQLITE" "$1" "$2" 2>> "$LOG"; do
        log "   attempt $try failed"
        [ $try -lt 3 ] || return 1
        try=$((try + 1))
        sleep 2
    done
    return 0
}

show() {
    [ -f "$SDPath/screens/$1" ] && "$SHOWSCREEN" "$SDPath/screens/$1"
}

finish() {
    log "RESULT: $1"
    log "======================================"
    # the card may be pulled out as soon as the end screen shows
    sync 2>/dev/null
    if [ "$1" = "OK" ]; then
        show scriptDone.png
        exit 0
    fi
    if [ "$1" = "DRYRUN" ]; then
        show scriptDryRun.png
        exit 0
    fi
    show scriptError.png
    exit 1
}

# wanted <name>: is there a file with this name on the card? <name> is a pattern,
# so that "dryrun" or "DRYRUN.txt.txt" is not taken for "no DRYRUN file"
wanted() {
    typeset file
    for file in "$SDPath"/$1; do
        [ -f "$file" ] && return 0
    done
    return 1
}

# rows <database>: number of Green Menu rows
rows() {
    sql "$1" "SELECT count(*) FROM tb_intvalues WHERE pst_namespace=$PST_NAMESPACE AND pst_key=$PST_KEY;"
}

# value <database>: current Green Menu value(s), empty if there is none
value() {
    sql "$1" "SELECT group_concat(pst_value) FROM tb_intvalues WHERE pst_namespace=$PST_NAMESPACE AND pst_key=$PST_KEY;"
}

# wrong <database>: number of Green Menu rows that do not hold PST_VALUE
wrong() {
    sql "$1" "SELECT count(*) FROM tb_intvalues WHERE pst_namespace=$PST_NAMESPACE AND pst_key=$PST_KEY AND pst_value<>$PST_VALUE;"
}

# make_dir <directory>: one level at a time, "mkdir -p" failed on some MMIs
make_dir() {
    [ -d "$1" ] && return 0
    mkdir "$1" 2>> "$LOG" && return 0
    log "   cannot create $1"
    return 1
}

# intact <database>: is this copy a readable database?
intact() {
    [ "$(sql "$1" "PRAGMA integrity_check;")" = "ok" ]
}

# backup <name> <database>: copy to the SD card and check the copy
backup() {
    typeset dir copy orig number
    dir=$BACKUP/$1
    orig=$dir/DataPST.db.orig
    make_dir "$BACKUP" || return 1
    make_dir "$dir" || return 1
    # the MMI's clock may not be set: the same date can come back
    copy=$dir/DataPST.db.$STAMP
    number=1
    while [ -f "$copy" ]; do
        number=$((number + 1))
        copy=$dir/DataPST.db.$STAMP-$number
    done
    if ! cp "$2" "$copy" 2>> "$LOG"; then
        log "   cannot copy the database to $copy"
        return 1
    fi
    # a hot journal belongs to the database: keep it next to the copy
    if [ -f "$2-journal" ]; then
        if ! cp "$2-journal" "$copy-journal" 2>> "$LOG"; then
            log "   cannot copy the journal to $copy-journal"
            return 1
        fi
    fi
    if ! intact "$copy"; then
        log "   backup $copy failed the integrity check"
        return 1
    fi
    # the very first backup is the factory state: never overwrite it. An empty
    # file is one that could not be written.
    if [ ! -s "$orig" ]; then
        if ! cp "$copy" "$orig" 2>> "$LOG" || ! intact "$orig"; then
            log "   cannot write $orig"
            : > "$orig"
            return 1
        fi
    fi
    log "   backup  : $copy"
    return 0
}

# apply <database>: update the existing record (one statement, all or nothing)
apply() {
    sql "$1" "UPDATE tb_intvalues SET pst_value=$PST_VALUE WHERE pst_namespace=$PST_NAMESPACE AND pst_key=$PST_KEY;"
}

# patch_db <name> <database>: returns 0 when the database holds the right value
patch_db() {
    typeset name db tables count current bad
    name=$1
    db=$2

    tables=$(sql "$db" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='tb_intvalues';")
    if [ "$tables" != "1" ]; then
        log "   ERROR: cannot read table tb_intvalues, database left untouched"
        return 1
    fi

    count=$(rows "$db")
    current=$(value "$db")
    log "   before  : rows=$count value=${current:-none}"

    # The record exists on every production MMI (value 0). If it is missing,
    # something is unusual: do not invent one.
    if [ "$count" = "0" ]; then
        log "   ERROR: no Green Menu record in this database, left untouched"
        return 1
    fi
    case "$count" in
        ''|*[!0-9]*)
            log "   ERROR: cannot read the Green Menu record, left untouched"
            return 1 ;;
    esac

    if [ "$(wrong "$db")" = "0" ]; then
        log "   already set, nothing to do"
        return 0
    fi

    # the MMI may write to the database during the copy: try again once
    if ! backup "$name" "$db" && { sleep 2; ! backup "$name" "$db"; }; then
        log "   ERROR: backup failed, database left untouched"
        return 1
    fi

    if [ "$DRYRUN" = "1" ]; then
        log "   DRYRUN  : would set value=$PST_VALUE, nothing changed"
        return 0
    fi

    if ! apply "$db"; then
        log "   ERROR: the change was refused, database left as it was"
        return 1
    fi

    bad=$(wrong "$db")
    current=$(value "$db")
    log "   after   : value=${current:-none}"
    log "   check   : $(sql "$db" "PRAGMA quick_check;")"
    if [ "$bad" = "0" ]; then
        return 0
    fi
    log "   ERROR: the value read back is wrong"
    return 1
}

# --- Main --------------------------------------------------------------------
if wanted '[Dd][Ii][Ss][Aa][Bb][Ll][Ee]*'; then
    PST_VALUE=0
    ACTION="disable"
else
    ACTION="enable"
fi
DRYRUN=0
if wanted '[Dd][Rr][Yy][Rr][Uu][Nn]*'; then
    DRYRUN=1
    ACTION="$ACTION (DRYRUN: test only, nothing is changed)"
fi

log "======================================"
log " MMI 3G Green Menu Activator $VERSION"
log " https://github.com/50bvd/mmi3g-green-menu-activator"
log "======================================"
log "Date    : $(date)"
log "SD card : $SDPath"
log "Firmware: $(cat "$SYSROOT/dev/shmem/sw_trainname.txt" 2>/dev/null)"
log "Action  : $ACTION (pst_namespace=$PST_NAMESPACE pst_key=$PST_KEY value=$PST_VALUE)"

# Without the start screen, the change would be made without asking
for file in "$SQLITE" "$SHOWSCREEN" "$SDPath/screens/scriptStart.png"; do
    if [ ! -f "$file" ]; then
        log "ERROR: $file is missing, copy the whole release to the SD card"
        finish FAILED
    fi
done

# Asks the user to press a key: nothing has been changed before this point
show scriptStart.png

# The launcher remounts the card without asking for write access. Not fatal:
# if the card really is read-only, the backup fails and nothing is changed.
mount -uw "$SDPath" 2>> "$LOG" || log "Warning : could not remount the SD card read/write"

# /mnt/efs-persist may be mounted read-only while the MMI runs
[ "$DRYRUN" = "1" ] || mount -uw "$SYSROOT/mnt/efs-persist" 2>> "$LOG"

found=0
failed=0
for entry in $DATABASES; do
    name=${entry%%:*}
    db=${entry#*:}
    log ""
    log ">> $name ($db)"
    if [ ! -f "$db" ]; then
        log "   not present on this MMI, skipped"
        continue
    fi
    found=$((found + 1))
    patch_db "$name" "$db" || failed=$((failed + 1))
done
log ""

if [ $found -eq 0 ]; then
    log "ERROR: no DataPST.db found, is this an MMI 3G?"
    finish FAILED
fi
if [ $failed -ne 0 ]; then
    log "$failed of $found database(s) could not be changed, see above."
    [ -d "$BACKUP" ] && log "Backups are in $BACKUP on the SD card."
    finish FAILED
fi

if [ "$DRYRUN" = "1" ]; then
    log "DRYRUN: everything checked, nothing was changed on the MMI."
    log "Delete the DRYRUN file from the SD card to apply the change."
    finish DRYRUN
fi
log "Restart the MMI (hold SETUP or MENU + rotary knob + top-right soft key)."
[ "$ACTION" = "enable" ] && log "Then hold CAR + SETUP for about 5 seconds to open the Green Menu."
finish OK
