# HX Containerized

Container packaging for FireEye's **HXTool**, the web tool for the Trellix Endpoint Security (HX) controller API.

- The HXTool source is fetched **unmodified** from [fireeye/HXTool](https://github.com/fireeye/HXTool) at a pinned commit (`d548598`, 2023-04-28) during the image build.
- This repository only adds packaging: a modern base image, a non-root user, a persistent encrypted keyring for scheduler credentials, a unique TLS certificate per install, a healthcheck and multi-arch builds.
- **Not affiliated with, endorsed by or supported by FireEye or Trellix.** "HXTool" is used here only to describe the origin of the software.

Image: `ghcr.io/tallcyberguy/hx-containerized` (`linux/amd64`, `linux/arm64`)

## Why not the upstream Dockerfile?

| Upstream | Here |
|---|---|
| `python:3.6-slim` (Python EOL since 2021) | `python:3.12-slim-bookworm`, rebuilt weekly |
| Runs as root | Runs as `hxtool` (uid 10001) |
| Keyring outside the data volume: saved background credentials are lost when the container is recreated | Keyring in the `data` volume, survives restarts, recreates and upgrades |
| Uses the TLS key published in the repo | Generates a unique certificate on first start |
| No healthcheck, shell as PID 1 | `HEALTHCHECK`, `tini` as PID 1 |

## Quick start (Ubuntu)

```bash
sudo apt update && sudo apt install -y docker.io
```

```bash
sudo docker pull ghcr.io/tallcyberguy/hx-containerized:latest
```

Set `HXTOOL_CERT_SAN` to the name/IP your users type in the browser. It is used only once, when the certificate is created.

```bash
sudo docker run -d --name hxtool --restart unless-stopped \
  -p 8080:8080/tcp --cap-add=IPC_LOCK \
  -e HXTOOL_CERT_SAN="DNS:hxtool.lab.local,IP:192.168.1.50" \
  -e HXTOOL_CERT_CN="hxtool.lab.local" \
  -v hxtool_data:/opt/hxtool/data \
  -v hxtool_bulk:/opt/hxtool/bulkdownload \
  -v hxtool_log:/opt/hxtool/log \
  ghcr.io/tallcyberguy/hx-containerized:latest
```

Open `https://<server-ip>:8080`, then log in with the HX controller address, port (usually 3000) and an account with the `api_admin` or `api_analyst` role. After the first login, set the **Background Processing credentials** under Admin > HXTool Settings.

`--cap-add=IPC_LOCK` lets gnome-keyring lock its memory.

## Volumes

| Volume | Contents |
|---|---|
| `/opt/hxtool/data` | `hxtool.db`, `conf.json`, TLS cert/key, encrypted keyring |
| `/opt/hxtool/bulkdownload` | Acquisition files (can grow large) |
| `/opt/hxtool/log` | `hxtool.log`, `access.log` |

## Restrict access (Docker bypasses ufw)

Docker publishes ports through its own iptables rules, so `ufw allow from ...` does not limit who can reach 8080. Filter in the `DOCKER-USER` chain instead (replace the subnet):

```bash
sudo tee -a /etc/ufw/after.rules > /dev/null <<'EOF'

# BEGIN hxtool DOCKER-USER
*filter
:DOCKER-USER - [0:0]
-A DOCKER-USER -p tcp -m conntrack --ctorigdstport 8080 --ctdir ORIGINAL -s 192.168.1.0/24 -j RETURN
-A DOCKER-USER -p tcp -m conntrack --ctorigdstport 8080 --ctdir ORIGINAL -j DROP
COMMIT
# END hxtool DOCKER-USER
EOF
sudo ufw reload
```

HXTool runs on Flask's built-in server. Keep it on an internal network.

## Operations

| Task | Command |
|---|---|
| Status / health | `sudo docker ps --filter name=hxtool` |
| Logs | `sudo docker logs -f hxtool` |
| Edit config | `sudo docker cp hxtool:/opt/hxtool/data/conf.json .`, edit, copy back, `sudo docker restart hxtool` |
| Clear stale sessions | `sudo docker stop hxtool && sudo docker run --rm -v hxtool_data:/opt/hxtool/data ghcr.io/tallcyberguy/hx-containerized:latest --clear-sessions && sudo docker start hxtool` |
| Upgrade (data kept) | `sudo docker pull ghcr.io/tallcyberguy/hx-containerized:latest && sudo docker rm -f hxtool`, then the `docker run` command again |
| New certificate | `sudo docker exec hxtool rm /opt/hxtool/data/.cert_generated && sudo docker restart hxtool` |

## Removal

```bash
sudo docker rm -f hxtool
sudo docker volume rm hxtool_data hxtool_bulk hxtool_log   # deletes DB, acquisitions, saved credentials
sudo docker rmi ghcr.io/tallcyberguy/hx-containerized:latest
sudo sed -i '/# BEGIN hxtool DOCKER-USER/,/# END hxtool DOCKER-USER/d' /etc/ufw/after.rules && sudo ufw reload && sudo iptables -F DOCKER-USER
```

## Build it yourself

```bash
git clone https://github.com/tallcyberguy/HX-Containerized.git && cd HX-Containerized
docker build -t hx-containerized:local .
```

To build a different upstream commit: `--build-arg HXTOOL_COMMIT=<sha>`.

## Licenses

- Packaging files in this repo: MIT, see [LICENSE](LICENSE).
- HXTool: Copyright (c) 2017 - 2020 FireEye, Inc., HXTool Software License 2.0, see [LICENSE-HXTOOL](LICENSE-HXTOOL). Both files are also included in the image under `/usr/share/doc/hx-containerized/`.
