#!/bin/bash
# Hold the NVIDIA bootloader package, so "apt upgrade" on the device keeps it back.
#
# Its postinst only knows NVIDIA's devkit carrier boards: on an Airvolute board it
# fails ("does not match any known boards") and leaves dpkg half configured, and
# NVIDIA's devkit capsule must not be flashed to an Airvolute carrier anyway.
# The bootloader is updated by flashing with dcs-deploy instead.
# Undo on the device with: sudo apt-mark unhold nvidia-l4t-bootloader
set -e

# lib path
SCRIPT_PATH=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
LIB_PATH=$SCRIPT_PATH/../../../../lib

# Include the arg_parser.sh script
source $LIB_PATH/arg_parser.sh

init_variables "$1" "$2" "$3" "$4" "$5" "$6" "$7"

echo "nvidia-l4t-bootloader hold" | dpkg --root="$L4T_rootfs_path" --set-selections
echo "Held packages in rootfs: $(dpkg --root="$L4T_rootfs_path" --get-selections | awk '$2 == "hold" {print $1}' | xargs)"

exit 0
