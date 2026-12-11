set -Eeuo pipefail
umask 077


PROJECT_NAME="selfhosting"
BACKUP_JELLYFIN_MEDIA="${BACKUP_JELLYFIN_MEDIA:-false}"

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_ROOT="${BACKUP_ROOT:-$PROJECT_DIR/backups}"
TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
BACKUP_DIR="$BACKUP_ROOT/$TIMESTAMP"

VOLUME_DIR="$BACKUP_DIR/volumes"
MYSQL_DIR="$BACKUP_DIR/mysql"


STOP_CANDIDATES=(
    authelia
    gamevault
    oasis
    uptime-kuma
    jellyfin
    todo-api
)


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

STOP_SERVICES=()
RESTART_NEEDED=0



log() {
    echo
    echo "[$(date '+%H:%M:%S')] $*"
}

die() {
    echo "ERROR: $*" >&2
    exit 1
}

cleanup() {
    local exit_status=$?

    if [[ "$RESTART_NEEDED" == "1" ]]; then
        log "Restarting stopped services..."

        if ! docker compose start "${STOP_SERVICES[@]}"; then
            echo "WARNING: Some services could not be restarted." >&2
            exit_status=1
        fi
    fi

    if [[ "$exit_status" -ne 0 ]]; then
        echo "Backup failed. Check the output above." >&2
    fi

    exit "$exit_status"
}

trap cleanup EXIT



log "Starting SelfHosting backup..."

command -v docker >/dev/null || die "Docker is not installed."
command -v tar >/dev/null || die "tar is not installed."
command -v gzip >/dev/null || die "gzip is not installed."
command -v sha256sum >/dev/null || die "sha256sum is not installed."

docker compose version >/dev/null
docker info >/dev/null || die "Docker daemon is unavailable."

[[ -f "$PROJECT_DIR/.env" ]] || die ".env file is missing."
[[ -f "$PROJECT_DIR/compose.yaml" ]] || die "compose.yaml is missing."
[[ -d "$PROJECT_DIR/config/authelia" ]] || die "Authelia configuration directory is missing."

docker compose config --quiet


for volume in "${VOLUMES[@]}"; do
    docker volume inspect "${PROJECT_NAME}_${volume}" >/dev/null 2>&1 \
        || die "Docker volume is missing: ${PROJECT_NAME}_${volume}"
done


MYSQL_CONTAINER_ID="$(docker compose ps -q mysql)"

[[ -n "$MYSQL_CONTAINER_ID" ]] || die "MySQL container is not running."


log "Checking MySQL health..."

MYSQL_HEALTH=""

for attempt in $(seq 1 30); do
    MYSQL_HEALTH="$(docker inspect \
        --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' \
        "$MYSQL_CONTAINER_ID" 2>/dev/null || true)"

    [[ "$MYSQL_HEALTH" == "healthy" ]] && break

    sleep 2
done

[[ "$MYSQL_HEALTH" == "healthy" ]] || die "MySQL did not become healthy."


MYSQL_DATABASE="$(docker compose exec -T mysql printenv MYSQL_DATABASE | tr -d '\r')"

[[ -n "$MYSQL_DATABASE" ]] || die "Could not determine MySQL database name."



mkdir -p "$BACKUP_ROOT"
chmod 700 "$BACKUP_ROOT"

mkdir "$BACKUP_DIR"
mkdir -p "$VOLUME_DIR" "$MYSQL_DIR"

log "Backup directory: $BACKUP_DIR"



RUNNING_SERVICES="$(docker compose ps --services --status running)"

for service in "${STOP_CANDIDATES[@]}"; do
    if grep -Fxq "$service" <<< "$RUNNING_SERVICES"; then
        STOP_SERVICES+=("$service")
    fi
done

if (( ${#STOP_SERVICES[@]} > 0 )); then
    RESTART_NEEDED=1

    log "Stopping services: ${STOP_SERVICES[*]}"

    docker compose stop "${STOP_SERVICES[@]}"
fi



log "Creating MySQL database backup..."

docker compose exec -T mysql sh -ec '
    export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"

    exec mysqldump \
        --single-transaction \
        --quick \
        --routines \
        --triggers \
        --events \
        --no-tablespaces \
        --set-gtid-purged=OFF \
        --user=root \
        --databases "$MYSQL_DATABASE"
' | gzip -9 > "$MYSQL_DIR/todolist.sql.gz"

[[ -s "$MYSQL_DIR/todolist.sql.gz" ]] \
    || die "MySQL backup is empty."



log "Backing up Docker volumes..."

for volume in "${VOLUMES[@]}"; do
    VOLUME_NAME="${PROJECT_NAME}_${volume}"
    ARCHIVE="$VOLUME_DIR/${volume}.tar.gz"

    log "Backing up $VOLUME_NAME..."

    docker run --rm --network none \
        --mount "type=volume,source=${VOLUME_NAME},target=/source,readonly" \
        alpine:3.22 \
        tar -czf - -C /source . > "$ARCHIVE"

    [[ -s "$ARCHIVE" ]] || die "Volume backup is empty: $volume"
done



case "$BACKUP_JELLYFIN_MEDIA" in
    true|TRUE|1|yes|YES)
        if [[ -d "$PROJECT_DIR/media/jellyfin" ]]; then
            log "Backing up Jellyfin media..."

            mkdir -p "$BACKUP_DIR/media"

            tar -czf "$BACKUP_DIR/media/jellyfin.tar.gz" \
                -C "$PROJECT_DIR/media" jellyfin
        fi
        ;;
    false|FALSE|0|no|NO)
        log "Skipping Jellyfin media (optional)."
        ;;
    *)
        die "BACKUP_JELLYFIN_MEDIA must be true or false."
        ;;
esac



log "Backing up project files and configuration..."

tar -czf "$BACKUP_DIR/project-files.tar.gz" \
    --exclude='./backups' \
    --exclude='./.git' \
    --exclude='./media/jellyfin' \
    --exclude='*/node_modules' \
    --exclude='*/dist' \
    --exclude='*/.angular' \
    --exclude='*/bin' \
    --exclude='*/obj' \
    --exclude='*/.vs' \
    -C "$PROJECT_DIR" .


if git rev-parse --verify HEAD >/dev/null 2>&1; then
    git bundle create "$BACKUP_DIR/repository.bundle" --all
    git status --short > "$BACKUP_DIR/git-working-tree-status.txt"
fi



if (( ${#STOP_SERVICES[@]} > 0 )); then
    log "Restarting services..."

    docker compose start "${STOP_SERVICES[@]}"

    RESTART_NEEDED=0
fi


{
    echo "SelfHosting backup"
    echo "Created: $(date --iso-8601=seconds)"
    echo "Project: $PROJECT_NAME"
    echo "Jellyfin media included: $BACKUP_JELLYFIN_MEDIA"
    echo
    echo "Volumes:"
    printf '%s\n' "${VOLUMES[@]}"
    echo
    echo "MySQL database: $MYSQL_DATABASE"
} > "$BACKUP_DIR/INFO.txt"

log "Generating SHA256 checksums..."

(
    cd "$BACKUP_DIR"

    find . -type f ! -name SHA256SUMS -print0 \
        | sort -z \
        | xargs -0 sha256sum > SHA256SUMS
)

chmod -R go-rwx "$BACKUP_DIR"

log "Backup completed successfully!"

echo
echo "Location: $BACKUP_DIR"
echo "Size: $(du -sh "$BACKUP_DIR" | cut -f1)"
