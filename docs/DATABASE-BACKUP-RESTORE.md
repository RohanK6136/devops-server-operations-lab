# PostgreSQL backup and restore procedure

## Data protection model

- PostgreSQL stores live data in the named Docker volume postgres_data.
- A container image, restart policy or Docker volume is not a backup.
- ops/backup-postgres.sh writes a PostgreSQL custom-format dump to the host backups/ folder, validates its archive listing, calculates SHA-256 and applies the configured retention period.
- New backup files and checksum sidecars are created with owner-only permissions (umask 077 / mode 0600). Checksum files are written to a temporary path and then renamed into place.
- Backup names include a process-specific suffix to avoid filename collisions between runs in the same second. BACKUP_RETENTION_DAYS must be a positive whole number.
- ops/restore-test.sh validates the checksum, restores the dump into a new temporary database, requires at least one public base table, and drops only that temporary verification database. It does not overwrite the live database.
- A restore verification is reported as failed if the archive restores zero public base tables, returns an invalid table count, or the temporary verification database cannot be removed.
- Keep at least one encrypted copy off-host. A backup on the same disk does not protect against disk or server loss.

## First-time setup

~~~bash
cp .env.example .env
# Edit .env: use strong, unique passwords; do not commit it.
chmod 600 .env
docker compose up -d postgres
docker compose ps postgres
~~~

## Take and verify a backup

~~~bash
./ops/backup-postgres.sh
ls -lh backups/
~~~

Both the dump and its .sha256 sidecar must exist. The restore-test script refuses to proceed without the checksum sidecar. A backup is not considered restore-verified until a restore test succeeds and at least one public base table is found in the restored database.

## Perform an isolated restore test

~~~bash
./ops/restore-test.sh
# Or specify a particular dump:
./ops/restore-test.sh backups/ops_lab_YYYYMMDDTHHMMSSZ.dump
~~~

The script creates a uniquely named temporary database, restores into it, checks the number of public base tables, and removes that temporary database. The live database is not modified. A zero-table restore is rejected so an empty archive cannot be reported as a successful recovery test.

## Automated backup and restore guard tests

The repository CI runs:

~~~bash
bash tests/test-backup-postgres.sh
bash tests/test-restore-postgres.sh
~~~

These tests use a mocked Docker CLI and temporary fixture files. Backup tests cover restrictive file permissions, checksum verification in a path containing spaces, unique filenames, invalid retention settings and cleanup of partial files after archive validation fails. Restore tests cover a successful restore with public tables, default backup discovery, rejection of zero-table and invalid-count restores, and failure to clean up the temporary database. They do not connect to or modify a real PostgreSQL instance.

The GitHub Actions workflow also runs a disposable full-Compose integration job. It creates a real PostgreSQL custom-format dump from the CI database, restores it into an isolated temporary database, validates restored public tables, and then removes the CI stack and its volumes. This runtime check complements the mocked guard tests; it does not use developer or production database volumes. The CI job inserts a dedicated fixture table into its disposable database before creating the dump, so the isolated restore test can verify that real table data survives the backup and restore cycle. The fixture is not added to developer or production databases.

## Schedule backups and restore verification

The repository includes systemd service/timer units:
- Daily backup at 02:15 UTC.
- Weekly isolated restore test Sunday at 04:00 UTC.

From the deployed project directory, run as root:

~~~bash
sudo ./ops/install-backup-timers.sh /opt/server-operations-lab
systemctl list-timers --all 'server-operations-lab-*'
~~~

The installer substitutes the supplied absolute path into the unit files. Change the path if the project is deployed elsewhere. Check the first run in journalctl and verify that the backup and checksum files exist. A restore test creates and drops a temporary database; it does not replace the live database.

## Off-host backup and production requirements

The scripts currently create and verify a local dump. They do not configure cloud/object storage. Before storing company data:

1. Choose an encrypted off-host storage destination in a separate failure domain.
2. Restrict storage credentials and backup read permissions.
3. Decide RPO and RTO with the application owner.
4. Agree a retention and deletion policy.
5. Monitor backup age, size, exit status and restore-test status.
6. Test recovery from the off-host copy, not only from the VM's local disk.

Do not send database dumps or credentials to public links or chat.
