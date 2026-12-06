# Updating specific containers

**Problem:** The bulk OS updater does not touch apps that are not installed through apt, and each container updates differently.

**Solution:** Keep one entry per container here with its update method, so you know what to run. Back up before updating.

| Container | Install method | Update | Back up first |
|---|---|---|---|
| Jellyfin (LXC) | apt, from Jellyfin's repository | `apt update && apt -y upgrade` | `vzdump <CTID>` |
| LiteLLM gateway (host `litellm`) | Docker Compose quickstart, with Postgres | `docker compose -f docker-compose.quickstart.yml pull && docker compose -f docker-compose.quickstart.yml up -d` | `pg_dump` of the database |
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

The gateway runs from the Docker Compose quickstart (litellm and Postgres) in `~/litellm-gateway`. The image tag is `main-stable`, a moving tag, so an update means pulling the newer image and recreating the container. Run in the folder that contains `docker-compose.quickstart.yml` and `.env`:
```bash
docker compose -f docker-compose.quickstart.yml pull
docker compose -f docker-compose.quickstart.yml up -d
```
`up -d` recreates only the containers whose image changed. Models, keys and spend logs stay in the `postgres_data` volume, and LiteLLM runs any database migrations itself on start.

**Before the upgrade**
- Keep `.env` exactly as it is. A new `LITELLM_SALT_KEY` makes the credentials stored in the database unreadable.
- Back up the database. Migrations are hard to undo:
  ```bash
  docker compose -f docker-compose.quickstart.yml exec db pg_dump -U litellm litellm > litellm-backup.sql
  ```
- Never use `docker compose down -v`. The `-v` deletes the volume and the data with it.

**After the upgrade**
```bash
docker compose -f docker-compose.quickstart.yml logs -f litellm
docker image prune    # optional: deletes the old image
```

**Controlling when updates happen:** replace `main-stable` with a specific release tag from the LiteLLM GitHub releases, as the comment at the top of the compose file recommends. An update is then a change of the tag plus the same `pull` and `up -d`.

The bulk LXC updater only updates the OS here, never the images.

Install and autostart of the gateway: [LiteLLM gateway: install and autostart](../../05-local-llm/litellm-gateway.md). After an image update, `sudo systemctl restart litellm-gateway` restarts it through the service.

## Tor gateway: apt

The gateway container installs `tor` through apt, so the bulk updater and `apt upgrade` cover it. Restart Tor after an upgrade and run the checks from the [Tor gateway recipe](../networking/tor-gateway.md).

## Notes

- Use `vzdump <CTID>` or a snapshot before larger upgrades.
- Docker apps are the usual gap: the OS updater cannot see them.
- Read release notes for major versions of apps that migrate data.
