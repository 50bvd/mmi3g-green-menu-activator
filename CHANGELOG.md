# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.2.3] - 2027-01-01

### Fixed
- **Test mode is no longer skipped because of the file name**: `dryrun`, `Dryrun.txt` or `DRYRUN.txt.txt` were ignored, so the change was made for real. Any case and extension now works, for `DISABLE` too.
- **No change without the start screen**: if `showScreen` or `scriptStart.png` was missing from the card (incomplete copy), the script went on without asking. It now stops.
- **The `.orig` backup is checked**: when the card was full, a cut-off `DataPST.db.orig` stayed there and was later taken for a good backup.
- A backup made while the MMI writes to its database is tried once more, instead of failing at once.
- Two runs with the same date, which happens when the MMI's clock is not set, no longer overwrite each other's backup.
- The end of the log is written to the card before the end screen shows.

## [1.2.2] - 2027-01-01

What the script does on the MMI is the same as in 1.2.1: only the version number in the log changes.

### Fixed
- A ZIP built from a clone no longer includes a `DRYRUN` (or `DRYRUN.txt`) file left in `sdcard/`: the script would have run in test mode. Git ignores these files too.
- A beta published with **Run workflow** from `develop` is now marked as a pre-release: this is decided from the tag, not from the branch.

### Changed
- `tests/payload_test.sh` pins the SHA-256 of all six QNX tools in `utils/` instead of two, and fails if a tool is not pinned.
- New `tests/package_test.sh`: checks that files left by a run or a test never reach the release ZIP.
- README: added the China-region firmware `HNav_CN_K0377` to the compatibility table, with what was and was not confirmed on a car ([#7](https://github.com/50bvd/mmi3g-green-menu-activator/issues/7), [#8](https://github.com/50bvd/mmi3g-green-menu-activator/issues/8)), and the test mode screen (`scriptDryRun.png`) to the project structure.
- Issue and pull request templates: steps to reproduce in bug reports, and a reminder not to publish secrets or personal data.
- GitHub Actions updated (`upload-artifact` 7.0.2, `action-gh-release` 3.1.1). Dependabot now groups these updates in one pull request.

## [1.2.1] - 2026-12-31

Thanks to [wwycct499p-netizen](https://github.com/wwycct499p-netizen) for the report, the diagnosis and the proposed fix.

### Fixed
- **Backup failed on a China-region MMI 3G High** (`HNav_CN_K0377`), so the script stopped without changing anything ([#7](https://github.com/50bvd/mmi3g-green-menu-activator/issues/7), [#8](https://github.com/50bvd/mmi3g-green-menu-activator/issues/8)). The backup directories are now created one level at a time instead of with `mkdir -p`, and the SD card is explicitly remounted read/write before the backup.
- The log no longer says where the backups are when none could be written.

### Changed
- When a backup fails, the log names the step (directory, database, journal, `.orig`) and includes the system error message.

## [1.2.0] - 2026-09-30

Aligned on DrGER2's reference script ([MMI3G-GEM-Enable](https://github.com/DrGER2/MMI3G-GEM-Enable)), the most recent published method for MMI 3G Basic, High and Plus.

### Added
- **Test mode**: an empty `DRYRUN` (or `DRYRUN.txt`) file at the root of the SD card checks everything — databases, current value, backups — and changes nothing on the MMI. New screen `scriptDryRun.png`.
- The SD card path can be given to `run.sh` as its first argument, as passed by the improved launchers.

### Changed
- The existing Green Menu record is **updated** (`UPDATE`) instead of deleted and inserted again: no row is added or removed and every other column is kept.
- If the record does not exist, the database is left untouched and the error is logged, instead of adding a row.
- `/HBpersistence/DataPST.db` is no longer changed: the reference script does not change it, and it has its own checksum file (`DataPST.crc`). Only `/mnt/efs-persist` and `/mnt/hmisql` are changed.
- README: SD card must be SDHC (≤ 32 GB, FAT32), no card in the other slot, key combinations checked against published guides.

## [1.1.0] - 2026-09-29

### Added
- **Backups you can trust**: each database is copied to `backup/<name>/` on the SD card and the copy is checked with `PRAGMA integrity_check` before anything is changed. The first backup ever made (`DataPST.db.orig`) is never overwritten, even if the script is run again.
- **Error screen** (`screens/scriptError.png`): shown when something went wrong, instead of the "Script applied" screen.
- **Switch the menu off**: put an empty file named `DISABLE` (or `DISABLE.txt`) at the root of the SD card and run the script again.
- The result (`RESULT: OK` or `RESULT: FAILED`) and the script version are written to the log.
- Tests that run the script on a simulated MMI (`tests/run_test.sh`), payload checks with pinned SHA-256 for the launcher and the QNX tools (`tests/payload_test.sh`), ShellCheck, CI and a release workflow (tag push or **Run workflow** in the Actions tab) that publishes the ZIP with `SHA256SUMS.txt` and a signed build provenance attestation.
- Repository files shared with the other 50bvd projects: security policy, contribution guide, code of conduct, issue and pull request templates, branch rulesets, `.editorconfig`, `.gitattributes`.

### Changed
- The delete and the insert are now **one SQL transaction**: a database is either fully changed or left as it was.
- A database that already has the right value is left untouched (no write, no new backup).
- A database that is missing on this MMI variant is skipped. Before, `sqlite3` created an empty `DataPST.db` at that path.
- If the MMI holds a lock on a database, each SQL call is tried three times before giving up.
- The SD card directory is the directory of `run.sh`, so a second card in the other slot cannot confuse the script.
- Files written to the MMI are flushed (`sync`) before the end screen.
- The SD card content moved to `sdcard/`; the decoded launcher moved to `docs/copie_scr.sh.dec` and is no longer copied to the card.
- Documented restart combination: **MENU + rotary knob + top-right soft key**.

### Fixed
- The backups were never written: the `DB/*/old`, `process` and `new` folders did not exist in the release (git does not store empty folders), so every `cp` failed and the databases were changed without a backup.
- Line endings are forced to LF for scripts and `copie_scr.sh` is marked binary, so a checkout on Windows cannot break them.

## [1.0.0] - 2026-04-20

### Added
- First release: SD card script that sets `pst_key=4100` to `1` in namespace `4` of the three `DataPST.db` locations, with a log file on the SD card.

[Unreleased]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.2.3...HEAD
[1.2.3]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.2.2...v1.2.3
[1.2.2]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/50bvd/mmi3g-green-menu-activator/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/50bvd/mmi3g-green-menu-activator/releases/tag/v1.0.0
