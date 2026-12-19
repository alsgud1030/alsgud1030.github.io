#!/bin/bash
set -e
mkdir -p ~/Downloads
curl -fsSL https://raw.githubusercontent.com/alsgud1030/alsgud1030.github.io/main/_tmp_n8n_7f9c2a/setup_macmini_n8n.sh -o ~/Downloads/setup_macmini_n8n.sh
curl -fsSL https://raw.githubusercontent.com/alsgud1030/alsgud1030.github.io/main/_tmp_n8n_7f9c2a/shorts_automation_n8n.json -o ~/Downloads/shorts_automation_n8n.json
bash ~/Downloads/setup_macmini_n8n.sh
exec ~/n8n-shorts/start_n8n_with_tunnel.sh
