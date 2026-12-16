#!/usr/bin/env bash

# Exit on error, unset variable, or pipe failure
set -euo pipefail

###############################################################################
# Installing required packages for development
###############################################################################
# I'm not sure this is the right approach for a Bluefin-based environment.
# I'm installing here for now for reproducablity, and will consider a better
# implementation later.
#
# IMPORTANT CONVENTIONS (from @ublue-os/bluefin):
# - Always clean up temporary repository files after installation
# - Use dnf5 exclusively (never dnf or yum)
# - Always use -y flag for non-interactive operations
# - Remove repo files to keep the image clean (repos don't work at runtime)
###############################################################################

### Install the C Development Group from the Fedora Repository
echo "Installing the C Development group..."

dnf5 group install -y c-development

### The following list of packages was seeded from build requirements for cosmic-printers
echo "Installing individual development packages..."
dnf5 install -y \
  clang \
  clang-devel \
  glib2-devel \
  libxkbcommon-devel \
  avahi-devel \
  nss-mdns \
  libpng-devel \
  openssl-devel \
  zlib-ng-devel \
  @virtualization

echo "Installation of development packages complete!"
