#!/bin/bash
set -e
cd ~/workspace/academy-manage
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=30 -o IdentitiesOnly=yes -i /home/hatch/.ssh/academy_manage_deploy -o ProxyCommand='python3 /home/hatch/workspace/tutorflow-build/proxy_connect.py %h %p'"
git add -A
git diff --cached --quiet || git commit -m "Update academy management system $(date +%F)"
git push -u origin main
