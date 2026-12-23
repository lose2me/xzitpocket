#!/bin/bash
set -eu
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
exec /usr/bin/python3 -Bu "$here/dev.py" "$(basename "$0" .sh)" "$@"
