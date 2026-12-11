set -Eeuo pipefail
umask 077



PROJECT_NAME="selfhosting"
VOLUME_HELPER_IMAGE="alpine:3.22"

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -ne 1 ]]; then
    echo "Usage: ./scripts/restore.sh <backup-directory>"
    echo "Example: ./scripts/restore.sh backups/2026-12-11_20-00-00"
    exit 1
fi

BACKUP_ARG="$1"

if [[ "$BACKUP_ARG" = /* ]]; then
    BACKUP_DIR="$BACKUP_ARG"
else
    BACKUP_DIR="$PROJECT_DIR/$BACKUP_ARG"
fi

cd "$PROJECT_DIR"

VOLUMES=(
    gamevault-config
    gamevault-db
    gamevault-files
    gamevault-media
    gamevault-savefiles
    oasis-data
    oasis-storage
    uptime-kuma-data
    jellyfin-config
    authelia-data
)

MYSQL_BACKUP="$BACKUP_DIR/mysql/todolist.sql.gz"
PROJECT_BACKUP="$BACKUP_DIR/project-files.tar.gz"



log() {
    echo
    echo "[$(date '+%H:%M:%S')] $*"
}

die() {
    echo "ERROR: $*" >&2
    exit 1
}



[[ -d "$BACKUP_DIR" ]] || die "Backup directory does not exist."
[[ -f "$BACKUP_DIR/INFO.txt" ]] || die "INFO.txt is missing."
[[ -f "$BACKUP_DIR/SHA256SUMS" ]] || die "SHA256SUMS is missing."
[[ -f "$MYSQL_BACKUP" ]] || die "MySQL backup is missing."
[[ -f "$PROJECT_BACKUP" ]] || die "Project configuration backup is missing."


command -v docker >/dev/null || die "Docker is not installed."
command -v tar >/dev/null || die "tar is not installed."
command -v gzip >/dev/null || die "gzip is not installed."
command -v sha256sum >/dev/null || die "sha256sum is not installed."

docker info >/dev/null || die "Docker daemon is unavailable."


for volume in "${VOLUMES[@]}"; do
    [[ -s "$BACKUP_DIR/volumes/${volume}.tar.gz" ]] \
        || die "Volume backup is missing or empty: $volume"
done



log "Verifying backup checksums..."

(
    cd "$BACKUP_DIR"
    sha256sum --check SHA256SUMS
) || die "Backup integrity check failed."


log "Checking backup archives..."

tar -tzf "$PROJECT_BACKUP" >/dev/null \
    || die "Project backup archive is invalid."

gzip -t "$MYSQL_BACKUP" \
    || die "MySQL backup archive is invalid."

for volume in "${VOLUMES[@]}"; do
    tar -tzf "$BACKUP_DIR/volumes/${volume}.tar.gz" >/dev/null \
        || die "Volume archive is invalid: $volume"
done

echo
echo "WARNING: RESTORING THIS BACKUP WILL REPLACE:"
echo "- Existing application volume data"
echo "- The Todo MySQL database"
echo
echo "Backup: $BACKUP_DIR"
echo

read -r -p "Type RESTORE to continue: " CONFIRMATION

[[ "$CONFIRMATION" == "RESTORE" ]] || die "Restore cancelled."

log "Restoring project files and configuration..."

tar -xzf "$PROJECT_BACKUP" -C "$PROJECT_DIR"

[[ -f "$PROJECT_DIR/.env" ]] || die "Restored .env file is missing."
[[ -f "$PROJECT_DIR/compose.yaml" ]] || die "Restored compose.yaml is missing."

docker compose config --quiet \
    || die "Restored Docker Compose configuration is invalid."



log "Stopping the SelfHosting project..."

docker compose down



log "Restoring Docker volumes..."

for volume in "${VOLUMES[@]}"; do
    VOLUME_NAME="${PROJECT_NAME}_${volume}"
    ARCHIVE="$BACKUP_DIR/volumes/${volume}.tar.gz"

    log "Restoring $VOLUME_NAME..."


    docker volume create "$VOLUME_NAME" >/dev/null


    docker run --rm -i --network none \
        --mount "type=volume,source=${VOLUME_NAME},target=/target" \
        "$VOLUME_HELPER_IMAGE" \
        sh -ec '
            rm -rf /target/* /target/.[!.]* /target/..?*
            tar -xzf - -C /target
        ' < "$ARCHIVE"
done


MEDIA_BACKUP="$BACKUP_DIR/media/jellyfin.tar.gz"

if [[ -f "$MEDIA_BACKUP" ]]; then
    log "Restoring Jellyfin media..."

    rm -rf "$PROJECT_DIR/media/jellyfin"
    mkdir -p "$PROJECT_DIR/media"

    tar -xzf "$MEDIA_BACKUP" -C "$PROJECT_DIR/media"
else
    log "No Jellyfin media backup found. Skipping media restore."
fi



log "Starting MySQL..."

docker compose up -d mysql

MYSQL_CONTAINER_ID="$(docker compose ps -q mysql)"

[[ -n "$MYSQL_CONTAINER_ID" ]] || die "MySQL container could not be found."


MYSQL_HEALTH=""

for attempt in $(seq 1 60); do
    MYSQL_HEALTH="$(docker inspect \
        --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' \
        "$MYSQL_CONTAINER_ID" 2>/dev/null || true)"

    [[ "$MYSQL_HEALTH" == "healthy" ]] && break

    sleep 2
done

[[ "$MYSQL_HEALTH" == "healthy" ]] || die "MySQL did not become healthy."



log "Restoring Todo MySQL database..."

MYSQL_DATABASE="$(docker compose exec -T mysql printenv MYSQL_DATABASE | tr -d '\r')"

[[ -n "$MYSQL_DATABASE" ]] || die "Could not determine MySQL database name."


[[ "$MYSQL_DATABASE" =~ ^[A-Za-z0-9_]+$ ]] \
    || die "Unexpected MySQL database name."


docker compose exec -T mysql sh -ec '
    export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"
    mysql --user=root --execute="DROP DATABASE IF EXISTS \`$MYSQL_DATABASE\`;"
'


gzip -dc "$MYSQL_BACKUP" | docker compose exec -T mysql sh -ec '
    export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"
    exec mysql --user=root
'


log "Starting all SelfHosting services..."

docker compose up -d --build

log "Restore completed successfully!"

echo
echo "Check the containers with:"
echo "docker compose ps"