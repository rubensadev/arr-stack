# arr-stack

Simplify your *arr stack deployment on Proxmox VE.

arr-stack creates a single Proxmox LXC container and installs a self-chosen selection of *arr applications into it, reusing the official Community Scripts code at runtime.

---

## Requirements

| Component      | Details                                                          |
| -------------- | ---------------------------------------------------------------- |
| **Proxmox VE** | A working Proxmox VE host (Debian-based)                         |
| **Access**     | Root shell on the Proxmox host (host mode) or root inside the container (container mode) |
| **Network**    | Internet connection required — installation and updates fetch scripts from GitHub |

---

## Installation (host mode)

Run on the Proxmox host. This creates a new LXC container and installs your selected apps into it:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/rubensadev/arr-stack/master/arr-stack.sh)"
```

What happens next:

1. An app checklist appears — Sonarr, Radarr, and Prowlarr are pre-selected; toggle any others with the space bar.
2. Optionally set custom ports (see [Custom ports](#custom-ports)).
3. Resources are sized automatically based on the number of apps chosen (see [Resources](#resources)).
4. A bare Debian LXC is created via the official Community Scripts `ct/debian.sh` (network/storage prompts).
5. The selected apps are installed and a summary with URLs and ports is printed.

You can override the suggested resources beforehand:

```bash
var_cpu=6 var_ram=6144 var_disk=25 bash -c "$(curl -fsSL https://raw.githubusercontent.com/rubensadev/arr-stack/master/arr-stack.sh)"
```

---

## Updating / adding apps (container mode)

The same script, run **inside** an existing arr-stack container, updates already installed apps and/or adds new ones. Each install writes a small `update` command into the container:

```bash
pct enter <CTID>
update
```

`update` re-fetches arr-stack.sh from GitHub and runs it in container mode. Installed apps are listed checked (they will be updated); not-yet-installed apps are marked `[NEW]` and can be added. Adding an app in container mode also offers the optional custom-port prompt.

Note: if no arr-stack apps are detected, container mode aborts — it is meant for containers created by this script.

---

## Supported applications and default ports

| App          | Default port   | Description                               |
| ------------ | -------------- | ----------------------------------------- |
| Sonarr       | 8989           | TV series management                      |
| Radarr       | 7878           | Movie management                          |
| Prowlarr     | 9696           | Indexer manager                           |
| Bazarr       | 6767           | Subtitles for Sonarr/Radarr               |
| Lidarr       | 8686           | Music management                          |
| Whisparr     | 6969           | Adult content manager                     |
| Mylar3       | 8090           | Comics management                         |
| Kapowarr     | 5656           | Comics management (alternative)           |
| Seerr        | 5055           | Media requests (successor of Jellyseerr + Overseerr) |
| Wizarr       | 5690           | Invitations for Plex/Jellyfin/Emby        |
| FlareSolverr | 8191           | Cloudflare bypass proxy for indexers      |
| Cleanuparr   | 11011          | Cleans up stuck/malicious downloads       |
| cross-seed   | 2468           | Cross-seeding tool                        |
| Notifiarr    | 5454           | Central notification hub                  |
| Configarr    | — (no web UI)  | TRaSH-Guides config sync                  |
| Recyclarr    | — (no web UI)  | TRaSH-Guides config sync                  |
| Scraparr     | 7100           | Prometheus exporter for the *arr apps     |
| Dispatcharr  | 9191           | IPTV/EPG manager                          |
| MediaManager | 8000           | Alternative media manager                 |
| UmlautAdaptarr | 5005         | Adapter/helper service                    |
| qbittorrent  | 9003           | Download torrent files easily             |
| Autobrr      | 7474           | Automate the process of downloading torren|
| Qui          | 7476           | Managing multiple qBittorrent instances   |

Apps without an official install script upstream (e.g. Huntarr) are intentionally not supported.

---

## Resources

CPU, RAM, and disk are suggested based on the number of selected apps:

| Apps selected | vCPU | RAM     | Disk  |
| ------------- | ---- | ------- | ----- |
| 1–2           | 2    | 2048 MB | 4 GB  |
| 3–4           | 2    | 3072 MB | 6 GB |
| 5–8           | 3    | 4096 MB | 8 GB |
| 9+            | 4    | 5120 MB | 16 GB |

**Seerr minimum:** Seerr builds itself from source and refuses to build in containers below 4 vCPU / 4096 MB RAM. Selecting Seerr raises the suggested resources to at least these values.

---

## Custom ports

For the five .NET Servarr apps — **Sonarr, Radarr, Lidarr, Prowlarr, and Whisparr** — you can optionally change the default port. The script stops the service, edits the port in `/var/lib/<app>/config.xml`, and restarts it. This is offered as an optional "ADVANCED" prompt during a new installation and when adding apps in container mode. All other apps keep their default port.

---

## How Community Scripts is used

arr-stack does **not** copy, fork, or vendor any Community Scripts code. It fetches and runs the official code at runtime from `raw.githubusercontent.com/community-scripts/ProxmoxVE/main`:

- `misc/core.func`, `misc/install.func` — shared helpers
- `ct/debian.sh` — LXC container creation
- `install/<app>-install.sh` — per-app installation
- `ct/<app>.sh` — per-app updates

If upstream code is broken, the fix belongs in the upstream project, not here.

---

## Acknowledgements

Built on the excellent [Community Scripts project for Proxmox VE](https://github.com/community-scripts/ProxmoxVE).
[Original script owner](https://github.com/arrbuilder/arr-stack)

---

## License

MIT — free to use, modify, and redistribute for personal and commercial purposes. See [LICENSE](LICENSE).


