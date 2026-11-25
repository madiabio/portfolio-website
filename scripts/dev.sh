#!/usr/bin/env bash
# Run the whole stack locally: Postgres (Docker), the Nest API on :3001 and
# the Next.js web app on :3000. Ctrl+C stops the API and web app; Postgres
# keeps running (stop it with `docker stop portfolio-postgres`).
#
# Steps:
#   1. Start the `portfolio-postgres` container, creating it on first run.
#   2. Apply pending Prisma migrations.
#   3. Build the workspace packages if they haven't been built yet.
#   4. Run the API and web dev servers together, with prefixed output.
#
# Needs the env files from the README's "Set environment variables" step.
set -euo pipefail

cd "$(dirname "$0")/.."

CONTAINER=portfolio-postgres

for f in apps/web/.env.local apps/api/.env packages/db/.env; do
	[[ -s $f ]] || { echo "Missing or empty $f — see README 'Set environment variables'." >&2; exit 1; }
done

if docker container inspect "$CONTAINER" >/dev/null 2>&1; then
	docker start "$CONTAINER" >/dev/null
else
	echo "Creating $CONTAINER..."
	docker run -d --name "$CONTAINER" \
		-e POSTGRES_USER=portfolio -e POSTGRES_PASSWORD=portfolio -e POSTGRES_DB=portfolio \
		-p 5432:5432 -v portfolio-pgdata:/var/lib/postgresql/data postgres:17 >/dev/null
fi

echo "Waiting for Postgres..."
until docker exec "$CONTAINER" pg_isready -U portfolio -q; do sleep 1; done

pnpm --filter @portfolio/db exec prisma migrate deploy

[[ -d packages/db/dist ]] || pnpm -r build

trap 'kill 0' EXIT
pnpm --filter api run start:dev 2>&1 | sed -u 's/^/[api] /' &
pnpm --filter web dev 2>&1 | sed -u 's/^/[web] /' &
wait
