# Install bin scripts 
TARGET_BIN="$HOME/.local/bin"
mkdir -p "$TARGET_BIN"

echo "Installing bin scripts to $TARGET_BIN..."
for binary in bin/*; do
    [ -f "$binary" ] || continue
    chmod +x "$binary"
    cp "$binary" ~/.local/bin/
    echo "  → $(basename "$binary")"
done

if ! grep -q "$TARGET_BIN" "$HOME/.bashrc" 2>/dev/null; then
    echo "Adding $TARGET_BIN to PATH in ~/.bashrc..."
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
fi

# source stuff
echo "source ~/giusebar-bash-config/source.bash" >> ~/.bashrc
