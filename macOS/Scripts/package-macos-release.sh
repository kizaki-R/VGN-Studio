#!/bin/bash
# Keep the previous source package entry point usable.
set -euo pipefail
exec bash "$(dirname "$0")/package-macos-installer.sh"
