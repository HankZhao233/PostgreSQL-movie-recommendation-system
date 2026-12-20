#!/usr/bin/env bash
# macOS / Unix, including the Bash 3.2 shipped with macOS.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
export FILM_ROOT="$PWD" FILM_A4="$(cd ../assignment4 && pwd)"
private="$PWD/out/private-postgres"
cluster="$private/unix-cluster"
log="$private/unix-server.log"
die() { echo "$*" >&2; exit 1; }

if command -v brew >/dev/null && prefix=$(brew --prefix postgresql@18 2>/dev/null) && [[ -x "$prefix/bin/pg_ctl" ]]; then
    export PATH="$prefix/bin:$PATH"
fi
for tool in initdb pg_ctl psql; do
    command -v "$tool" >/dev/null || die "Missing $tool. Put the PostgreSQL 18 bin directory on PATH."
done
[[ ! -L "$private" && ! -L "$cluster" ]] || die "Unexpected symlink in database path."
mkdir -p "$private" logs
if [[ ! -f "$cluster/PG_VERSION" ]]; then
    # Only the current OS user can reach the socket. Never accept TCP clients.
    initdb -D "$cluster" -U film_lab --auth-local=trust --auth-host=reject -E UTF8 --locale=C >/dev/null
fi
[[ ! -f "$cluster/postmaster.pid" ]] || die "Database may already be open. Close the existing session first."

unset PGSERVICE PGHOSTADDR
export PGCLIENTENCODING=UTF8 PGOPTIONS="-c jit=off -c timezone=UTC" PSQL_HISTORY=/dev/null
socket=$(mktemp -d /tmp/filmdb.XXXXXXXX)
started=0
cleanup() {
    if [[ $started == 1 ]]; then
        pg_ctl -D "$cluster" -m fast -w stop || return 1
    fi
    rmdir "$socket"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
pg_ctl -D "$cluster" -l "$log" -w -o "-c listen_addresses= -k $socket -c jit=off -c shared_buffers=256MB" start ||
    die "Cannot start PostgreSQL. See $log"
started=1
args=(-X -w -h "$socket" -p 5432 -U film_lab -d postgres -P pager=off -v ON_ERROR_STOP=1)
transcript="logs/sql-$(date +%Y%m%d-%H%M%S)-$$.txt"
echo "psql log: $transcript"

# The import is one transaction. Its history table only persists after COMMIT.
needs_import=$(psql "${args[@]}" -Atc "SELECT to_regclass('lab.import_history') IS NULL")
if [[ $needs_import == t ]]; then
    [[ $(psql "${args[@]}" -Atc "SELECT count(*) FROM pg_available_extensions WHERE name='vector'") == 1 ]] ||
        die "Install pgvector for this PostgreSQL installation first."
    check_file() {
        local digest
        digest=$(shasum -a 256 < "$1") || die "Cannot read $1"
        [[ ${digest%% *} == "$2" ]] || die "Checksum mismatch: $1. Run git lfs pull from the repository root."
    }
    check_file "$FILM_A4/movie_vectors_mpnet768.csv" 199fc2bdf8e9a62a210829b20bfc1b2fead231341203dc971dc9997657d19f7a
    check_file study/ml-latest-small.zip 696d65a3dfceac7c45750ad32df2c259311949efec81f0f144fdfb91ebc9e436
    unzip -qo study/ml-latest-small.zip -d "$private"
    psql "${args[@]}" -L "$transcript" -q -f pg/00_import.psql
fi
if (( $# == 0 )); then
    echo 'Try SELECT * FROM p2.recommend(-1); then type \q to close.'
    psql "${args[@]}" -L "$transcript"
else
    for file in "$@"; do
        psql "${args[@]}" -L "$transcript" -f "$file"
    done
fi
