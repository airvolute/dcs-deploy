#!/bin/bash
# stop when any error occures
set -e 

# lib path
SCRIPT_PATH=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
LIB_PATH=$SCRIPT_PATH/../../../../lib

# Include the arg_parser.sh script
source $LIB_PATH/arg_parser.sh

init_variables "$1" "$2" "$3" "$4" "$5" "$6" "$7"

# Install Airvolute header definitions for jetson-io
headers_destination=$L4T_rootfs_path/opt/nvidia/jetson-io/Headers

mkdir -p "$headers_destination"
for header in "$SCRIPT_PATH"/headers/*.py; do
    echo "Installing jetson-io header: $(basename "$header")"
    install -m 644 "$header" "$headers_destination/"
done

exit 0
