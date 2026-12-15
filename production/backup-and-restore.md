# Backups and recovery

## Daily writer

Install Python 3.11+, the upstream `age` client, Docker Compose, and, for OCI only, the OCI CLI on the authorized backup executor. Use the PostgreSQL 17 tools already in the Compose service. The host backup executor is a trusted deployment identity because Docker access can administer the host. The database role `hookrelay_backup` has application read privileges and cannot mutate tables or schema.

Keep the age recipient file on the host. Keep its private identity, restore-only OCI profile, original and previous signing encryption credentials, receipt digest key versions and recovery IDs in the separate recovery store. Upload permission is restricted to creating objects under the approved private bucket prefix. The restore profile reads the selected backups from that prefix. Lifecycle expiration is administered separately. Documented starting retention is seven daily snapshots plus the active approved release snapshot. Recheck ciphertext storage and all charge limits.

Set the non-secret backup inputs from [the deployment example](.env.example). Use a private, writable 0700 staging directory and set a Linux service identity with approved access to it, Compose, the recipient, and the writer-only configuration. A successful run means both archive and manifest were uploaded with verified checksums. The command writes `last-success.json` locally, after upload verification, and prints the object ID. The maximum staged archive size is 1 GiB. The commands stream only ciphertext to storage. Review backups that fail the size budget and change the host and bucket selection as needed.

```sh
production/bin/backup --env-file /etc/hookrelay/release.env --reason daily
production/bin/backup --env-file /etc/hookrelay/release.env --reason pre-release
```

After the owner approves the live schedule, install the packaged service and timer under `/etc/systemd/system/`, customize identity, working directory, and staging permissions for the host, run the service once, and verify its latest manifest before enabling the timer. Confirm with `systemctl list-timers hookrelay-backup.timer` and inspect failures with `journalctl -u hookrelay-backup.service`. Watch a missing or older-than-24-hours verified snapshot. Check that a blocked write, corrupt upload, and missing signing recovery key are surfaced during rehearsals.

## Restore to a new recovery project

1. Record the restore point, expected schema and previous release manifest. Prepare a fresh secured Linux host or an isolated project with new `postgres` and `redis` paths in its own data directory. Give the data directory a `.hookrelay-restore-only` marker only after checking that it is independent. Keep public ingress and worker egress disabled throughout verification.
2. Set `HOOKRELAY_BACKUP_OCI_READER_CONFIG` and `HOOKRELAY_BACKUP_OCI_READER_PROFILE` in an independent recovery environment file. Reference the escrowed `HOOKRELAY_BACKUP_IDENTITY_FILE` with mode 0600. Keep the recovery credentials off the writer. Use the archived Compose release/config with a PostgreSQL 17 image and correct migrator/grant initialization.
3. Restore into the empty target through the read-only verification workflow. The command verifies size and SHA-256, verifies the encrypted stream before starting PostgreSQL, and restores in one error-fatal transaction. A dedicated project name, empty database, and PostgreSQL as the only active service are mandatory.

   ```sh
   production/bin/restore --env-file /path/to/recovery.env \
     --backup-id reviewed-backup-id --project hookrelay-restore-rehearsal --verify-only
   ```

4. Verify event, application and workspace ownership, selected IDs and counts, attempt chronology, due work, publish receipts, usable key versions, and the backed-up schema. Record the elapsed recovery time and the difference between the latest known accepted commit and the snapshot. The initial objectives are loss under 24 hours with healthy daily backups and verified recovery in two hours. Keep output free of real payloads or credentials.
5. Reconcile post-snapshot operators, memberships, session state, application keys, receiver acknowledgements, and unresolved sends. Invalidate restored operator sessions and rotate or revoke credentials whose post-snapshot status cannot be established. A stable delivery ID allows receivers to deduplicate a later legitimate retry. Resume deliberate dispatch only through separate owner approval after checks and firewall verification. The restore command leaves all application services and receivers stopped.

For a same-host rehearsal only, set `HOOKRELAY_BACKUP_STORE=local` with `HOOKRELAY_REHEARSAL=1` and point both rehearsals to a separate private `HOOKRELAY_BACKUP_LOCAL_DIR` with test-only encryption keys. This checks implementation mechanics. An independent failure-domain restore with the authorized provider is a separate release gate.
