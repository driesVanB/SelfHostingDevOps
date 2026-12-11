## Diensten

Het project bestaat uit 12 Docker-containers:

| Dienst | Beschrijving |
|---|---|
| Traefik | Reverse proxy |
| Cloudflared | Publieke verbinding via Cloudflare |
| Authelia | Authenticatie |
| Info | Statische informatiepagina |
| A Dark Room | Browsergame |
| GameVault | Gamebibliotheek |
| Oasis | Bestandsserver |
| Uptime Kuma | Monitoring |
| Jellyfin | Mediaserver |
| MySQL | Database voor Todo |
| Todo API | .NET-backend |
| Todo Frontend | Angular-applicatie |

## Publieke toegang

De diensten zijn bereikbaar via Cloudflare Tunnel:

- https://auth.ikhoudvandevops.com
- https://info.ikhoudvandevops.com
- https://darkroom.ikhoudvandevops.com
- https://games.ikhoudvandevops.com
- https://files.ikhoudvandevops.com
- https://status.ikhoudvandevops.com
- https://video.ikhoudvandevops.com
- https://todo.ikhoudvandevops.com

Alle publieke diensten zijn beveiligd met Authelia.

## Lokale toegang

Voor lokale toegang worden de volgende adressen gebruikt:

| Dienst | Adres |
|---|---|
| Info | http://info.localhost |
| A Dark Room | http://darkroom.localhost |
| GameVault | http://games.localhost |
| Oasis | http://files.localhost |
| Uptime Kuma | http://status.localhost |
| Jellyfin | http://video.localhost |
| Todo | http://todo.localhost |

## Benodigdheden

- Linux
- Docker Engine
- Git
- Een Cloudflare-account
- Een domeinnaam bij Cloudflare

## Installatie

1. Installeer Docker, Docker Compose en Git.
2. Clone de GitHub-repository:

```bash
git clone https://github.com/driesVanB/SelfHostingDevOps.git
cd SelfHostingDevOps
```

3. Maak het `.env`-bestand aan:

```bash
cp .env.example .env
```

4. Vul de omgevingsvariabelen en wachtwoorden in.
5. Configureer de Cloudflare Tunnel-token.
6. Maak de Authelia-geheimen en gebruikersconfiguratie aan of herstel deze vanuit een bestaande back-up.

## Project starten

Controleer de configuratie:

```bash
docker compose config --quiet
```

Start alle containers:

```bash
docker compose up -d
```

Bekijk de status:

```bash
docker compose ps
```

Bekijk logs:

```bash
docker compose logs -f
```

## Back-ups en herstel

Het project bevat twee scripts:

- `scripts/backup.sh`: maakt een back-up van de belangrijke gegevens.
- `scripts/restore.sh`: herstelt een bestaande back-up.

Uitvoerbaar maken:

```bash
chmod +x scripts/*.sh
```

Een back-up maken:

```bash
./scripts/backup.sh
```

Een back-up herstellen:

```bash
./scripts/restore.sh backups/NAAM_VAN_DE_BACKUP
```

Back-ups worden lokaal opgeslagen in de map `backups/`.

**Let op:** herstel vervangt bestaande gegevens. Maak eerst een extra back-up voordat je een herstel uitvoert.