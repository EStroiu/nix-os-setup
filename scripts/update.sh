
#!/usr/bin/env bash

set -euo pipefail

REPO="${NIXOS_CONFIG_REPO:-$HOME/nixos-config}"
HOST="$(hostname)"

# Verify repository and host.
if [[ ! -d "$REPO/.git" ]]; then
    echo "ERROR: NixOS repository not found: $REPO"
    exit 1
fi

if [[ ! -f "$REPO/hosts/$HOST/configuration.nix" ]]; then
    echo "ERROR: No configuration exists for host: $HOST"
    exit 1
fi

cd "$REPO"

# Protect existing flake.lock changes.
if ! git diff --quiet -- flake.lock ||
   ! git diff --cached --quiet -- flake.lock; then
    echo "ERROR: flake.lock already has uncommitted changes."
    echo "Commit or review those changes before updating."
    exit 1
fi

echo "=================================="
echo " NixOS Package Update"
echo "=================================="
echo "Repository : $REPO"
echo "Host       : $HOST"
echo

echo "Step 1: Updating flake inputs..."
nix flake update

echo
echo "Step 2: Checking flake..."
nix flake check

echo
echo "Step 3: Building updated system..."
sudo nixos-rebuild build --flake "$REPO#$HOST"

echo
echo "=================================="
echo " Update ready!"
echo "=================================="

echo "Reviewing updated dependencies:"
git diff --stat -- flake.lock

echo
read -r -p "Apply the updated system now? [y/N] " answer

if [[ "$answer" =~ ^[Yy]$ ]]; then
    echo
    echo "Switching to updated configuration..."
    sudo nixos-rebuild switch --flake "$REPO#$HOST"

    echo
    echo "System successfully updated!"
else
    echo
    echo "Update built but not activated."
    echo "Run 'rebuild' when ready to apply it."
fi

echo
echo "Remember to commit flake.lock when satisfied."
