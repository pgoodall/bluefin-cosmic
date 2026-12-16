# vim: set ft=make :
#######################
### custom-system.just
#######################
## Example system configuration commands
## These are simplified examples adapted from Bluefin

# Run a system benchmark (requires stress-ng from Homebrew)
[group('System')]
benchmark:
    #!/usr/bin/env bash
    source /usr/bin/ujust
    if ! type -P "stress-ng" &>/dev/null ; then
        echo "stress-ng is not installed."
        if command -v brew &>/dev/null; then
            if gum confirm "Install stress-ng via Homebrew?" ; then
                brew install stress-ng
                brew link stress-ng
            else
                exit 0
            fi
        else
            echo "Please install stress-ng to run benchmarks."
            exit 1
        fi
    fi
    echo 'Running a 1 minute benchmark...'
    pushd $(mktemp -d) > /dev/null
    stress-ng --matrix 0 -t 1m --times
    popd > /dev/null

# Configure docker and libvirt groups for development
[group('System')]
configure-dev-groups:
    #!/usr/bin/pkexec bash
    CURRENT_USER="{{ `id -un` }}"
    echo "Adding $CURRENT_USER to docker and libvirt groups..."

    # Ensure groups exist in /etc/group
    for group in docker libvirt; do
        if ! grep -q "^$group:" /etc/group; then
            echo "Adding $group to /etc/group"
            if grep -q "^$group:" /usr/lib/group; then
                grep "^$group:" /usr/lib/group | tee -a /etc/group > /dev/null
            else;
                sudo groupadd -r $group
            fi
        fi
        usermod -aG $group $CURRENT_USER
    done

    echo "Groups configured. Log out and back in for changes to take effect."

# Enable or disable Tailscale service
[group('System')]
toggle-tailscale:
    #!/usr/bin/bash
    OPTION=$(gum choose "Enable" "Disable" "Cancel")
    case "$OPTION" in
        "Enable")
            echo "Enabling tailscale..."
            # Enable and start tailscaled
            sudo systemctl enable --now tailscaled
            # Start Tailscale!
            sudo tailscale up
            # Add systray icon for Tailscale
            tailscale configure systray --enable-startup=systemd
            # Enable the systray icon to start on login
            # https://tailscale.com/docs/features/client/linux-systray
            tailscale configure systray --enable-startup=systemd
            # Make the current user the operator for Tailscale on this device
            sudo tailscale set --operator=$(id -un)
            ;;
        "Disable")
            echo "Disabling tailscale..."
            sudo tailscale down
            sudo systemctl stop tailscaled
            sudo systemctl disable tailscaled
            ;;
        "Cancel")
            echo "No changes made."
            ;;
    esac

# Clean up container images and volumes
[group('Maintenance')]
clean-containers:
    #!/usr/bin/bash
    echo "Cleaning up Podman containers, images, and volumes..."
    podman system prune -af
    podman volume prune -f
    echo "Cleanup complete!"

# Update system and reboot if needed
[group('Maintenance')]
update-and-reboot:
    #!/usr/bin/bash
    source /usr/bin/ujust
    echo "Updating system..."
    sudo bootc upgrade
    if gum confirm "Reboot now to apply updates?"; then
        systemctl reboot
    else
        echo "Reboot later to apply updates."
    fi
