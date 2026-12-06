# Updating specific containers

**Problem:** The bulk OS updater does not touch apps that are not installed through apt, and each container updates differently.

**Solution:** Keep one entry per container here with its update method, so you know what to run. Back up before updating.

| Container | Install method | Update | Back up first |
|---|---|---|---|
| Jellyfin (LXC) | apt, from Jellyfin's repository | `apt update && apt -y upgrade` | `vzdump <CTID>` |
| LiteLLM gateway (host `litellm`) | Docker Compose, with Postgres | `docker compose pull && docker compose up -d` | database dump |
| Tor gateway (LXC) | apt | `apt update && apt -y upgrade` | `vzdump <CTID>` |

Add a row for every new container, with the install method and the exact command.

## Jellyfin: apt

The community-script LXC installs Jellyfin from Jellyfin's apt repository, so a normal upgrade updates it. From the Proxmox host:
```bash
pct exec <CTID> -- bash -c "apt update && apt -y upgrade"
```
Check first with `vzdump <CTID>`. A major Jellyfin upgrade can migrate the database; read the release notes. The bulk LXC updater covers Jellyfin too, because the app comes from apt. Check what is installed:
```bash
pct exec <CTID> -- apt list --installed 2>/dev/null | grep -i jellyfin
pct exec <CTID> -- cat /etc/apt/sources.list.d/jellyfin.*
```

## LiteLLM gateway: Docker Compose

The gateway runs as a Docker Compose project (litellm and Postgres) in `~/litellm-gateway`. Update by pulling new images and recreating the containers:
```bash
cd ~/litellm-gateway
docker compose pull
docker compose up -d
docker image prune -f        # remove the old images
docker compose ps            # all services running?
docker compose logs --tail 50 litellm
```

- Check the image tag in `docker-compose.yml`. A fixed version tag makes an update a deliberate step; a moving tag such as `latest` or `main-stable` changes with every pull.
- LiteLLM migrates its database on start, so dump Postgres before a version change:
  ```bash
  docker compose exec <db-service> pg_dump -U <user> <database> > ~/litellm-backup.sql
  ```
  The service, user and database names are in `docker-compose.yml`.
- The bulk LXC updater only updates the OS here, never the images.
- Not verified against your compose file; confirm the project folder and service names.

## Tor gateway: apt

The gateway container installs `tor` through apt, so the bulk updater and `apt upgrade` cover it. Restart Tor after an upgrade and run the checks from the [Tor gateway recipe](../networking/tor-gateway.md).

## Notes

- Use `vzdump <CTID>` or a snapshot before larger upgrades.
- Docker apps are the usual gap: the OS updater cannot see them.
- Read release notes for major versions of apps that migrate data.
