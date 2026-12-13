**Publieke projectwebsite:** https://info.ikhoudvandevops.com  
**GitHub:** https://github.com/driesVanB/SelfHostingDevOps

## 1. Lokaal uitvoeren

### Stap 1 — Project uitpakken

Pak `SelfHosting_submission.zip` uit in een map en open een terminal in die map. De map moet onder andere `compose.yaml`, `.env.example` en `apps/` bevatten.

### Stap 2 — Lokale omgevingsvariabelen instellen

Maak een lokale `.env` aan:

```bash
cp .env.example .env
nano .env
```

Gebruik voor een lokale installatie deze waarden. Vervang de twee voorbeeldwachtwoorden door eigen wachtwoorden:

```dotenv
DOMAIN=localhost
PUBLIC_DOMAIN=example.invalid

MYSQL_DATABASE=todolist
MYSQL_USER=todolist
MYSQL_PASSWORD=VERVANG DIT
MYSQL_ROOT_PASSWORD=VERVANG DIT

MYSQL_HOST=127.0.0.1
MYSQL_PORT=3307

CLOUDFLARE_TUNNEL_TOKEN=not-used-locally
```

`example.invalid` is een gereserveerde voorbeeldnaam en geen echte domeinnaam. De lokale routes gebruiken `localhost`. De Cloudflare-token wordt bij deze lokale procedure niet gebruikt.

Als poort `3307` al bezet is, kies dan een vrije hostpoort, bijvoorbeeld `3308`, bij `MYSQL_PORT`. De Todo API blijft intern met MySQL communiceren via Docker-poort `3306`.

### Stap 3 — Lokale Authelia-configuratie aanmaken

De Authelia-container verwacht drie geheime waarden en een gebruikersbestand. Maak eerst de geheime waarden aan:

```bash
mkdir -p config/authelia/secrets

openssl rand -hex 48 > config/authelia/secrets/session_secret
openssl rand -hex 48 > config/authelia/secrets/storage_encryption_key
openssl rand -hex 48 > config/authelia/secrets/jwt_secret

chmod 600 config/authelia/secrets/*
```

Genereer daarna een Argon2-wachtwoordhash:

```bash
docker run --rm -it authelia/authelia:4.39.28 authelia crypto hash generate argon2
```

Volg de prompt en kopieer de gegenereerde hash. Maak vervolgens het gebruikersbestand:

```bash
nano config/authelia/users_database.yml
```

Gebruik deze structuur en vervang `PLAK_HIER_DE_HASH` door de hash die je net hebt gegenereerd:

```yaml
users:
  admin:
    disabled: false
    displayname: "Local Administrator"
    password: "PLAK_HIER_DE_HASH"
    email: "admin@example.invalid"
    groups:
      - admins
```

Beperk de leesrechten:

```bash
chmod 600 config/authelia/users_database.yml
```

In de lokale configuratie gebruiken de lokale applicatieroutes geen Authelia-login. De Authelia-configuratie is wel aanwezig en de container wordt gestart; de centrale loginbeveiliging wordt gebruikt bij de publieke configuratie.

### Stap 4 — Media map aanmaken

Jellyfin gebruikt de lokale map `media/jellyfin` als read-only mediabibliotheek. Maak de map aan:

```bash
mkdir -p media/jellyfin
```

Plaats optioneel eigen mediabestanden in deze map. Jellyfin kan ze lezen, maar schrijft zelf niet naar deze map.

### Stap 5 — Configuratie controleren en lokaal starten

Controleer eerst de Compose-configuratie:

```bash
docker compose config --quiet
```

Start vervolgens de lokale diensten:

```bash
docker compose up -d --build \
  traefik authelia info adarkroom gamevault oasis \
  uptime-kuma jellyfin mysql todo-api todo-frontend
```

Dit start alle lokale diensten behalve `cloudflared`. Daardoor probeert de installatie geen verbinding te maken met een Cloudflare-account.

Controleer de status:

```bash
docker compose ps
```

De MySQL-container initialiseert bij een lege database automatisch de Todo-tabellen via `apps/todoList/database/init/`.

### Stap 6 — Lokale websites openen

Open de diensten via deze HTTP-adressen:

| Dienst | Lokale URL |
|---|---|
| Info | http://info.localhost |
| A Dark Room | http://darkroom.localhost |
| GameVault | http://games.localhost |
| Oasis | http://files.localhost |
| Uptime Kuma | http://status.localhost |
| Jellyfin | http://video.localhost |
| Todo | http://todo.localhost |

**Let op:** de dienstlinks op de Info-pagina verwijzen naar de publieke adressen. Gebruik bij een lokale beoordeling de lokale URL's uit de tabel hierboven.

De lokale routers zijn bedoeld voor inspectie en testen en vragen geen Authelia-aanmelding. In de publieke configuratie worden de publieke applicatieroutes wel door Authelia beveiligd.

### Eerste keer openen

Bij een nieuwe installatie bewaren de applicaties hun gegevens in nieuwe Docker-volumes. Doorloop daarom hun eerste configuratie waar nodig:

- Uptime Kuma: maak een beheerdersaccount aan en stel monitors in.
- Jellyfin: maak een beheerdersaccount aan en voeg eventueel een mediabibliotheek met map `/media` toe.
- Oasis: kies `/home/storage` als opslagdirectory.
- GameVault: doorloop de eerste configuratie en voeg eventueel gamebestanden toe.
- Todo: de MySQL-database en tabel worden bij de eerste initialisatie automatisch aangemaakt.


## 2. Publieke installatie (Cloudflare Tunnel)

De publieke installatie is de configuratie die op de projectserver draait. Hiervoor is een eigen domeinnaam bij Cloudflare en een Cloudflare Tunnel-token nodig.

### Omgevingsvariabelen

Pas `.env` aan met je eigen domeinnaam en Cloudflare Tunnel-token:

```dotenv
DOMAIN=localhost
PUBLIC_DOMAIN=JE-EIGEN-DOMEIN
CLOUDFLARE_TUNNEL_TOKEN=JE-CLOUDFLARE-TUNNEL-TOKEN
```

Vul `PUBLIC_DOMAIN` in zonder `https://` en zonder subdomeinprefix. Laat de overige MySQL-variabelen ingevuld zoals in de lokale installatie.

### Cloudflare Tunnel instellen

Maak in het Cloudflare-dashboard een remotely-managed Tunnel aan of gebruik een bestaande tunnel. Stel voor elk van deze hostnames de origin/service in op `http://traefik:80`:

- `auth.JE-EIGEN-DOMEIN`
- `info.JE-EIGEN-DOMEIN`
- `darkroom.JE-EIGEN-DOMEIN`
- `games.JE-EIGEN-DOMEIN`
- `files.JE-EIGEN-DOMEIN`
- `status.JE-EIGEN-DOMEIN`
- `video.JE-EIGEN-DOMEIN`
- `todo.JE-EIGEN-DOMEIN`

Start daarna de volledige publieke omgeving, inclusief Cloudflare Tunnel:

```bash
docker compose config --quiet
docker compose up -d --build
```

Controleer de tunnel en containers:

```bash
docker compose logs --tail 50 cloudflared
docker compose ps
```

### Publieke adressen

De publieke projectwebsite is:

https://info.ikhoudvandevops.com

De diensten zijn op de publieke omgeving bereikbaar via:

| Dienst | Publieke URL |
|---|---|
| Authelia | https://auth.ikhoudvandevops.com |
| Info | https://info.ikhoudvandevops.com |
| A Dark Room | https://darkroom.ikhoudvandevops.com |
| GameVault | https://games.ikhoudvandevops.com |
| Oasis | https://files.ikhoudvandevops.com |
| Uptime Kuma | https://status.ikhoudvandevops.com |
| Jellyfin | https://video.ikhoudvandevops.com |
| Todo | https://todo.ikhoudvandevops.com |

De publieke applicatieroutes worden via Traefik en Authelia beveiligd. De Info-pagina en het Authelia-aanmeldportaal zijn uitzonderingen en zijn publiek toegankelijk zonder voorafgaande login.

## 3. Diensten en containers

De publieke configuratie bestaat uit 12 Docker-containers:

| Dienst | Beschrijving |
|---|---|
| Traefik | Reverse proxy die verkeer naar de juiste applicatie routeert. |
| Cloudflared | Verbindt de server met Cloudflare Tunnel voor publieke toegang. |
| Authelia | Centrale authenticatie voor de publieke applicaties. |
| Info | Statische projectinformatiepagina. |
| A Dark Room | Browsergame. |
| GameVault | Beheer van een eigen gamebibliotheek. |
| Oasis | Bestandsserver. |
| Uptime Kuma | Monitoring van de diensten. |
| Jellyfin | Mediaserver voor eigen mediabestanden. |
| MySQL | Database voor de Todo-applicatie. |
| Todo API | Zelfontwikkelde .NET-backend. |
| Todo Frontend | Zelfontwikkelde Angular-frontend. |

## 4. Back-ups en herstel

Het project bevat twee scripts:

- `scripts/backup.sh`: maakt een back-up van de belangrijke configuratie en persistente gegevens.
- `scripts/restore.sh`: herstelt een bestaande back-up.

Maak de scripts uitvoerbaar:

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

Back-ups worden lokaal opgeslagen in `backups/`.