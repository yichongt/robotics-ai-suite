#!/usr/bin/env bash
# Run LOCALLY: copy ~/deploy_86_82/demo/*.sh to <user@host>:~/demo/
set -euo pipefail
T="${1:?usage: $0 user@host}"
ssh -o BatchMode=yes "$T" 'mkdir -p ~/demo/logs'
scp -q -o BatchMode=yes "$(dirname "$0")"/*.sh "$(dirname "$0")"/*.py "$T:~/demo/"
ssh -o BatchMode=yes "$T" 'chmod +x ~/demo/*.sh; ls ~/demo'
