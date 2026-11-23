#!/bin/bash
# Set the default power mode of every nvpmodel config to MAXN or MAXN_SUPER.
set -e

SCRIPT_PATH=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
LIB_PATH=$SCRIPT_PATH/../../../../lib

source $LIB_PATH/arg_parser.sh

init_variables "$1" "$2" "$3" "$4" "$5" "$6" "$7"

for conf in "$L4T_rootfs_path"/etc/nvpmodel/nvpmodel_*.conf; do
    [[ -f $conf ]] || continue
    mode_id=$(sed -n 's/^< POWER_MODEL ID=\([0-9]*\) NAME=MAXN\(_SUPER\)\? >.*/\1/p' "$conf" | head -1)
    if [[ -n $mode_id ]]; then
        sed -i "s/^< PM_CONFIG DEFAULT=[0-9]* >/< PM_CONFIG DEFAULT=$mode_id >/" "$conf"
        echo "$(basename "$conf"): default mode $mode_id"
    fi
done
