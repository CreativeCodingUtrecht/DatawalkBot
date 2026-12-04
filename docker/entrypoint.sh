#!/bin/sh
# Prepares the data volume, then runs the given command as the unprivileged `node` user.
set -eu

if [ "$(id -u)" -eq 0 ]; then
	# The data directory is a mounted volume, so its ownership depends on how it was
	# created or filled (by Docker, by copying an existing data folder into it, ...).
	# Make sure `node` owns it before dropping root privileges.
	mkdir -p "$DATA_DIR/db" "$DATA_DIR/media"
	chown -R node:node "$DATA_DIR"
	exec setpriv --reuid=node --regid=node --init-groups "$@"
fi

exec "$@"
