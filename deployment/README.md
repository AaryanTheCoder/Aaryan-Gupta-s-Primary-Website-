# Automatic deployment to the UNO Q

Push to `main` → GitHub runs the tests → GitHub advances `deploy/arduino` →
the Arduino checks that branch every two minutes, installs packages, and restarts
`aaryan-website.service`.

The timer connects outward to GitHub. It needs no router changes, Cloudflare
changes, GitHub runner on the board, or tunnel token in GitHub.
Only trusted changes merged into `main` should be deployed.

## First: publish these files

Commit and push these changes from your development computer to `main`.
Wait for **Test and publish Arduino deployment** in GitHub's Actions tab to pass.
It creates `deploy/arduino`, a branch containing the latest tested commit.
If publishing is denied, check repository rules for that branch and whether the
repository or organization permits the workflow's `contents: write` permission.

## One-time setup on the Arduino

These instructions assume the existing website service is named
`aaryan-website.service`, the checkout is `/home/arduino/website`, and its branch
is `main`. Keep `/home/arduino/website.env` outside the repository.

```bash
cd ~/website
git pull --ff-only origin deploy/arduino
command -v node
```

If Git reports local edits or divergent branches, stop and resolve those changes;
do not reset or delete the website directory. Live data is stored there.

The service template uses the Node location you reported:
`/home/arduino/.nvm/versions/node/v26.15.0/bin/node`. If your current path differs,
edit the `Environment="PATH=..."` line in the service after copying it below.
Use the directory containing `node`, without the final `/node`.

Allow just the website restart command without a password. Open:

```bash
sudo visudo -f /etc/sudoers.d/aaryan-website-deploy
```

Add this single line, save, and exit:

```sudoers
arduino ALL=(root) NOPASSWD: /usr/bin/systemctl restart aaryan-website.service
```

This lets the updater restart the website unattended. It does not grant other
password-free sudo commands.

Install and inspect the service and timer:

```bash
sudo cp deployment/arduino-update.service /etc/systemd/system/
sudo cp deployment/arduino-update.timer /etc/systemd/system/
sudo nano /etc/systemd/system/arduino-update.service
sudo systemctl daemon-reload
sudo systemctl start arduino-update.service
sudo journalctl -u arduino-update.service -n 50 --no-pager
```

After the first update succeeds, enable the timer:

```bash
sudo systemctl enable --now arduino-update.timer
systemctl list-timers arduino-update.timer
```

Systemd services do not automatically load NVM, which is why PATH is explicit.
The updater does not read your website secrets; the existing website service
continues to load its own environment file.

## Everyday use

Commit and push code to `main` from your development computer. After tests pass,
allow about two minutes plus package installation for the board to update.
The website briefly restarts when a new version is installed.
Changes to installed systemd templates need to be copied again and followed by
`sudo systemctl daemon-reload`; a Git update alone does not install those files.

Check updates:

```bash
sudo journalctl -u arduino-update.service -n 50 --no-pager
```

Check website errors:

```bash
sudo journalctl -u aaryan-website.service -n 50 --no-pager
```

Pause automatic updates:

```bash
sudo systemctl disable --now arduino-update.timer
```

The existing website keeps running when the timer is paused.

## Saved data and failures

The updater uses a fast-forward Git merge. It never deletes the website folder,
runs `git clean`, or resets local changes. Existing ignored uploads and data
folders remain, as does the settings file outside the repository. Back up live
data separately; Git does not back up ignored files. A newly tracked file that
conflicts with an ignored live-data path can still replace it, so keep data paths
ignored and review such changes before merging them into main.

Failed GitHub tests leave the tested branch unchanged. Local edits or diverging
commits stop the updater. A package-install or health-check failure is logged
and retried on the next timer run. There is no automatic rollback: because this
updates the existing checkout, an install or startup failure may require manual
repair and can interrupt the website. GitHub tests currently use Node 24; the
board uses your installed Node 26, so runtime differences remain possible.

This setup replaces the old Azure workflow's behavior. The workflow filename is
kept to make the replacement easy to see in Git history.
