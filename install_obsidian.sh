#!/bin/bash
set -euo pipefail

VAULTS_DIR="$HOME/Obsidian"
VAULT_NAME="obsidian-vault"
VAULT_REPO="https://github.com/giusebar/obsidian-vault.git"
BACKUP_SCRIPT="$HOME/bin/backup_obsidian.sh"

echo "📦 Installing Obsidian..."
sudo snap install obsidian --classic || true

mkdir -p "$VAULTS_DIR"
if [ ! -d "$VAULTS_DIR/$VAULT_NAME/.git" ]; then
    echo "🪶 Cloning vault..."
    git clone "$VAULT_REPO" "$VAULTS_DIR/$VAULT_NAME"
else
    echo "🔄 Updating vault..."
    git -C "$VAULTS_DIR/$VAULT_NAME" pull --rebase --autostash
fi

echo "✅ Obsidian setup complete."
