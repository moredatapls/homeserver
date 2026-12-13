# Backups

Nextcloud is the off-node copy for the configured application backups.

## Pi-hole

Teleporter archives are created nightly at 03:00 Europe/Berlin on `pi-hole-backups` and retained for 14 days. After a successful backup, the same job syncs to `/pi-hole/backups`, excluding incomplete staging directories.

It requires `nextcloud-credentials` in the `pi-hole` namespace with `url`, `username`, and `password` keys. Restore an archive with `pihole-FTL --teleporter <archive>` inside the Pi-hole container.

## Home Assistant

Home Assistant's native backups and daily Matter.js volume archives are stored on `home-assistant-backups` and synced daily to `/home-assistant/backups`. Matter archives are retained locally for 14 days and are file-level copies of the live Matter.js volume.

## Paperless-ngx

- **Backups:** Full [document-exporter](https://docs.paperless-ngx.com/administration/#backup) ZIPs at 01:00 Europe/Berlin, including documents, thumbnails, settings, and database contents. Completed archives are kept for 14 days; cleanup runs only after a successful export.
- **Browsable export:** A separate CronJob refreshes it at 02:00 Europe/Berlin using the configured filenames. Treat it as read-only; document changes and deletions propagate.
- **Nextcloud:** `paperless-ngx-sync` is synced every five minutes to `/paperless`, with ZIPs in `backups/` and browsable files in `export/`. Incomplete backup staging is excluded.

Allow space for 14 full backups plus temporary export files. Exports may contain plaintext mail credentials; restrict access and periodically test recovery.

To restore, download a ZIP and use the exact Paperless version from its `metadata.json`. Prepare an isolated instance with empty database and media, ingestion and sync disabled, then run:

```sh
kubectl -n paperless-ngx cp ./paperless-backup.zip <restore-pod>:/tmp/paperless-backup.zip -c paperless-ngx
kubectl -n paperless-ngx exec <restore-pod> -c paperless-ngx -- document_importer /tmp/paperless-backup.zip
```

Verify the restore before switching over. Regenerate API tokens; they are not exported. Recover Kubernetes manifests and secrets separately from Git and the password safe.

## General notes

Sync propagates deletions; Nextcloud versioning and trash retention are managed separately. Rebuild the cluster from Git and Flux, then restore application data. Restore Matter archives to the matching server volume and format. No etcd, full-cluster, or other PVC backups are configured.