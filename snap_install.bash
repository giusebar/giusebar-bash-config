install() {
    local confinement=$1
    local snap_name=$2

    echo "Detected $confinement confinement."
    echo "Do you want to install the snap '$snap_name' with $confinement confinement? (y/n)"
    read confirm
    if [ "$confirm" == "y" ]; then
        case $confinement in
            strict)
                echo "Installing snap with sudo snap install '$snap_name' --dangerous"
                sudo snap install "$snap_name" --dangerous
                ;;
            devmode)
                echo "Installing snap with sudo snap install '$snap_name' --devmode"
                sudo snap install "$snap_name" --devmode
                ;;
            *)
                echo "Unknown confinement mode: $confinement"
                ;;
        esac
    else
        echo "Installation cancelled."
    fi
}

snap_install() {
    if [ -f "snap/snapcraft.yaml" ]; then
        confinement=$(grep -Po '(?<=^confinement: ).*' snap/snapcraft.yaml | head -n 1)
        install "$confinement" "$1"
    else
        echo "Snapcraft.yaml file not found, could not retrieve confinement.
        Install it manually and check the documentation at https://snapcraft.io/docs/snap-confinement"
    fi
}
