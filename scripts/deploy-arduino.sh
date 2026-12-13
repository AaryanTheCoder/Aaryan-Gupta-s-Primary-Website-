#!/usr/bin/env bash
# Run as arduino, with Node's bin directory in PATH (see the systemd service).
set -euo pipefail

cd /home/arduino/website
export GIT_TERMINAL_PROMPT=0

if [[ "$(git branch --show-current)" != main ]]; then
  echo 'Deployment stopped: the website checkout must be on main.' >&2
  exit 1
fi

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo 'Deployment stopped: tracked files have local edits. Save them before updating.' >&2
  exit 1
fi

# Fetch the tested branch, never an untested main commit.
git fetch --no-tags origin refs/heads/deploy/arduino:refs/remotes/origin/deploy/arduino
target=$(git rev-parse refs/remotes/origin/deploy/arduino)
state_dir=/home/arduino/.local/state/aaryan-website
mkdir -p "$state_dir"

# Record success separately: failed installs or restarts must be retried.
if [[ -f "$state_dir/deployed-commit" ]] &&
   [[ "$(cat "$state_dir/deployed-commit")" == "$target" ]] &&
   [[ "$(git rev-parse HEAD)" == "$target" ]]; then
  echo 'Website is already up to date.'
  exit 0
fi

# Refuse divergence instead of overwriting local commits or saved data.
git merge --ff-only "$target"
npm ci --omit=dev
sudo -n /usr/bin/systemctl restart aaryan-website.service

for attempt in {1..15}; do
  if curl --fail --silent --show-error --max-time 3 http://127.0.0.1:3000/health; then
    printf '%s\n' "$target" > "$state_dir/deployed-commit"
    echo "Deployed $target"
    exit 0
  fi
  sleep 2
done

echo 'Deployment health check failed. Check journalctl -u aaryan-website.' >&2
exit 1
