#!/usr/bin/env bash

# Exit on error, unset variable, or pipe failure
set -euo pipefail

###############################################################################
# Installing 1Password from Official Repositories
###############################################################################
# This is an EXAMPLE file showing how to add third-party RPM repositories
# and install packages from them following Universal Blue/Bluefin conventions.
#
# To use this script:
# 1. Rename this file to remove the .example extension: 20-onepassword.sh
# 2. The build system will automatically run scripts in numerical order
#
# IMPORTANT CONVENTIONS (from @ublue-os/bluefin):
# - Always clean up temporary repository files after installation
# - Use dnf5 exclusively (never dnf or yum)
# - Always use -y flag for non-interactive operations
# - Remove repo files to keep the image clean (repos don't work at runtime)
###############################################################################
DEST_DIR="/opt/1Password"
ONEPASSWORD_DIR="/ctx/custom/files/1Password"

### Install 1Password from Official Repository
echo "::group:: Install 1Password"

# Make sure there is a corresponding sysusers.d user before the install
<<EOT /usr/bin/sh
set -xeuo pipefail
cat > /usr/lib/sysusers.d/onepassword.conf << EOF
# Type  Name            ID      GECOS
g       onepassword     901     -
g       onepassword     /opt/1Password/1password
g       onepassword     /opt/1Password/1Password-BrowserSupport
g       onepassword-mcp 902     -
g       onepassword-mcp /opt/1Password/1password-mcp
g       onepassword-cli 903     -
g       onepassword-cli /usr/local/bin/op
EOF
EOT

# Download the latest 1password into a temp directory
pushd "$(mktemp -d)"
curl -sSO https://downloads.1password.com/linux/tar/stable/x86_64/1password-latest.tar.gz
tar -xf 1password-latest.tar.gz

# Check for an existing install
if [ -d ${DEST_DIR} ]; then
    echo "Deleting existing 1Password directory ..."
    sudo rm -rf ${DEST_DIR}
fi
echo "Creating the destination directory and copying files ..."
sudo mkdir -p ${DEST_DIR} && sudo mv 1password-*/* ${DEST_DIR}

# Install 1Password policy file for system unlock
install -Dm0644 ${ONEPASSWORD_DIR}/com.1password.1Password.policy -t /usr/share/polkit-1/actions/

# chrome-sandbox requires the setuid bit to be specifically set.
# See https://github.com/electron/electron/issues/17972
sudo chmod 4755 ${DEST_DIR}/chrome-sandbox

GROUP_NAME="onepassword"

# Setup the Core App Integration helper binary with the correct permissions and group
if [ ! "$(getent group "${GROUP_NAME}")" ]; then
    groupadd -r -g 901 "${GROUP_NAME}"
fi
BROWSER_SUPPORT_PATH="${DEST_DIR}/1Password-BrowserSupport"
# This gives no extra permissions to the binary. It only hardens it against environmental tampering.
sudo chgrp "${GROUP_NAME}" ${BROWSER_SUPPORT_PATH}
sudo chmod g+s ${BROWSER_SUPPORT_PATH}

# Setup the MCP server binary with its own group and setgid so OPH can verify
# connecting peers via SO_PEERCRED.
MCP_GROUP_NAME="onepassword-mcp"
if [ ! "$(getent group "${MCP_GROUP_NAME}")" ]; then
    groupadd -r -g 902 "${MCP_GROUP_NAME}"
fi
MCP_BINARY_PATH="${DEST_DIR}/1password-mcp"
if [ -f "$MCP_BINARY_PATH" ]; then
    sudo chgrp "${MCP_GROUP_NAME}" $MCP_BINARY_PATH
    sudo chmod g+s $MCP_BINARY_PATH

    # Preserve the pre-rename `onepassword-mcp` binary name as an in-package alias
    # so MCP clients configured against the old path keep working after the rename
    # to 1password-mcp.
    ln -sf /opt/1Password/1password-mcp /opt/1Password/onepassword-mcp

    # Expose the MCP server as a single-command invocation so MCP clients
    # (Claude Desktop, Cursor, etc.) can configure it as just "1password-mcp"
    # instead of needing the absolute /opt/1Password path.
    #
    # Symlink into /usr/bin (not /usr/local/bin) to match the `1password`
    # symlink below. On rpm-ostree systems /usr/local is a symlink to
    # ../var/usrlocal that dangles during package layering, so `mkdir -p
    # /usr/local/bin` fails with "cannot create directory '/usr/local': File
    # exists" and aborts the post-install script. /usr/bin is part of the
    # composed image and always exists.
    ln -sf /opt/1Password/1password-mcp /usr/bin/1password-mcp
fi

# Add .desktop file and icons for .tar.gz installs
echo "Adding 1Password .desktop file ..."
if [ -f /usr/share/applications/1password.desktop ]; then
    # Remove the entry from installs that predate the fully-qualified desktop
    # name (required by the GNOME 50+ GlobalShortcuts portal) so upgrades
    # don't leave a duplicate menu entry behind. The install below refreshes
    # the menu cache after this removal.
    rm /usr/share/applications/1password.desktop
fi

# xdg-desktop-menu will only be available if xdg-utils is installed, which is likely but not guaranteed
if [ -n "$(which xdg-desktop-menu)" ]; then
    xdg-desktop-menu install --mode system --novendor ${DEST_DIR}/resources/com.onepassword.OnePassword.desktop
else
    install -m0644 ${DEST_DIR}/resources/com.onepassword.OnePassword.desktop /usr/share/applications
fi

echo "Copying over the 1Password icons..."
if [ -d /usr/share/icons ]; then
    cp -Rf ${DEST_DIR}/resources/icons/* /usr/share/icons/
    # Update theme mtime to indicate update
    touch /usr/share/icons/hicolor
fi

# Register path symlink even if it doesn't exist yet
ln -sf /opt/1Password/1password /usr/bin/1password

echo "::endgoup::"

echo "::group:: Install 1Password CLI"
## I'm installing 1Password CLI manually because the homebrew install doesn't 
## set the right group or setgid. I cannot set these afterward either.
ARCH="amd64"
OP_DEST_DIR="/opt/1Password-CLI"
OP_VERSION="v$(wget -qO- https://app-updates.agilebits.com/check/1/0/CLI2/en/2.0.0/N | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n1)"
if [ "$OP_VERSION" = "v" ]; then
    echo "Couldn't determine the latest 1Password CLI version"
    exit 1
fi
wget "https://cache.agilebits.com/dist/1P/op2/pkg/${OP_VERSION}/op_linux_${ARCH}_${OP_VERSION}.zip" -O op.zip
unzip -d op op.zip
# Might want to move the op binary later on, but keeping it here for now until I know things works.
# The question is whether this gets updated with each build.
mkdir $OP_DEST_DIR
mv op/op $OP_DEST_DIR
groupadd -r -g 903 onepassword-cli
chgrp onepassword-cli ${OP_DEST_DIR}/op
chmod g+s ${OP_DEST_DIR}/op
ln -sf ${OP_DEST_DIR}/op /usr/bin/op
# Testing whether the files are actually updated
echo "1Password CLI updated at $(date +%Y-%m-%d-%T)" | tee ${OP_DEST_DIR}/update.txt
echo "version: ${OP_VERSION}" | tee --append ${OP_DEST_DIR}/update.txt

echo "::endgroup::"

# Testing whether the files are actually updated
# Working on a Lambda to get the 1Password version 
echo "1Password updated at $(date +%Y-%m-%d-%T)" | tee ${DEST_DIR}/update.txt

echo "1Password install complete!"
