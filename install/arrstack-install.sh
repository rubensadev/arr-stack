#!/usr/bin/env bash
source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

APP="ArrStack"
UPSTREAM_RAW="https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main"
STATE_DIR="/etc/arrstack"
MANIFEST_FILE="${STATE_DIR}/installed_apps.list"
BIN_DIR="/usr/local/bin"
ALIAS_FILE="/etc/profile.d/arrstack.sh"

declare -A APP_PORTS=(
  [qbittorrent]="9003"
  [radarr]="7878"
  [sonarr]="8989"
  [flaresolverr]="8191"
  [prowlarr]="9696"
  [autobrr]="7474"
  [qui]="7476"
  [seerr]="5055"
  [dispatcharr]="9191"
  [jellyfin]="8096"
)

msg_info "Installing base dependencies"
$STD apt-get install -y curl whiptail ca-certificates gnupg
msg_ok "Installed base dependencies"

mkdir -p "$STATE_DIR"
touch "$MANIFEST_FILE"

create_app_helpers() {
  local app="$1"
  local updater_path="${BIN_DIR}/update-${app}"

  cat <<EOF >"$updater_path"
#!/usr/bin/env bash
set -e
echo "=== Updating ${app} ==="
curl -fsSL "${UPSTREAM_RAW}/install/${app}-install.sh" -o "/tmp/${app}-install.sh"
bash "/tmp/${app}-install.sh"
EOF
  chmod +x "$updater_path"

  touch "$ALIAS_FILE"
  sed -i "/^alias update-${app}=/d" "$ALIAS_FILE"
  echo "alias update-${app}='${updater_path}'" >>"$ALIAS_FILE"
  if ! grep -q "^alias arrstack-menu=" "$ALIAS_FILE"; then
    echo "alias arrstack-menu='bash ${BIN_DIR}/arrstack-menu.sh'" >>"$ALIAS_FILE"
  fi
}

install_menu_command() {
  cat <<'EOF' >"${BIN_DIR}/arrstack-menu.sh"
#!/usr/bin/env bash
set -euo pipefail
MANIFEST_FILE="/etc/arrstack/installed_apps.list"
UPSTREAM_RAW="https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main"
BIN_DIR="/usr/local/bin"
ALIAS_FILE="/etc/profile.d/arrstack.sh"

mkdir -p /etc/arrstack
touch "$MANIFEST_FILE"

CHOICES=$(whiptail --backtitle "Proxmox VE Helper Scripts" \
  --title "ArrStack App Manager" \
  --checklist "Select apps to install or reconfigure (Space to toggle, Enter to confirm):" \
  22 74 12 \
  "qbittorrent" "arrstack:9003" "$(grep -qx qbittorrent "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "radarr" "arrstack:7878" "$(grep -qx radarr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "sonarr" "arrstack:8989" "$(grep -qx sonarr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "flaresolverr" "arrstack:8191" "$(grep -qx flaresolverr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "prowlarr" "arrstack:9696" "$(grep -qx prowlarr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "autobrr" "arrstack:7474" "$(grep -qx autobrr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "qui" "arrstack:7476" "$(grep -qx qui "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "seerr" "arrstack:5055" "$(grep -qx seerr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "dispatcharr" "arrstack:9191" "$(grep -qx dispatcharr "$MANIFEST_FILE" && echo ON || echo OFF)" \
  "jellyfin" "arrstack:8096" "$(grep -qx jellyfin "$MANIFEST_FILE" && echo ON || echo OFF)" \
  3>&1 1>&2 2>&3) || exit 0

for item in $CHOICES; do
  app="${item//\"/}"
  [[ -z "$app" ]] && continue
  curl -fsSL "${UPSTREAM_RAW}/install/${app}-install.sh" -o "/etc/arrstack/install_${app}.sh"
  chmod +x "/etc/arrstack/install_${app}.sh"
  bash "/etc/arrstack/install_${app}.sh"
  grep -qx "$app" "$MANIFEST_FILE" || echo "$app" >>"$MANIFEST_FILE"

  updater_path="${BIN_DIR}/update-${app}"
  cat <<UPD >"$updater_path"
#!/usr/bin/env bash
set -e
echo "=== Updating ${app} ==="
curl -fsSL "${UPSTREAM_RAW}/install/${app}-install.sh" -o "/tmp/${app}-install.sh"
bash "/tmp/${app}-install.sh"
UPD
  chmod +x "$updater_path"

  touch "$ALIAS_FILE"
  sed -i "/^alias update-${app}=/d" "$ALIAS_FILE"
  echo "alias update-${app}='${updater_path}'" >>"$ALIAS_FILE"
  if ! grep -q "^alias arrstack-menu=" "$ALIAS_FILE"; then
    echo "alias arrstack-menu='bash ${BIN_DIR}/arrstack-menu.sh'" >>"$ALIAS_FILE"
  fi
  apt-get clean
  rm -rf /var/lib/apt/lists/*
done
EOF
  chmod +x "${BIN_DIR}/arrstack-menu.sh"
}

install_menu_command

if [[ -t 0 ]]; then
  SELECTED=$(whiptail --backtitle "Proxmox VE Helper Scripts" \
    --title "ArrStack App Selection" \
    --checklist "Select apps to install in this container (Space to toggle, Enter to confirm):" \
    22 74 12 \
    "qbittorrent" "arrstack:9003" ON \
    "radarr" "arrstack:7878" ON \
    "sonarr" "arrstack:8989" ON \
    "flaresolverr" "arrstack:8191" ON \
    "prowlarr" "arrstack:9696" ON \
    "autobrr" "arrstack:7474" OFF \
    "qui" "arrstack:7476" OFF \
    "seerr" "arrstack:5055" OFF \
    "dispatcharr" "arrstack:9191" OFF \
    "jellyfin" "arrstack:8096" OFF \
    3>&1 1>&2 2>&3) || SELECTED=""
else
  SELECTED=""
fi

for raw in $SELECTED; do
  app="${raw//\"/}"
  [[ -z "$app" ]] && continue
  msg_info "Installing ${app}"
  curl -fsSL "${UPSTREAM_RAW}/install/${app}-install.sh" -o "${STATE_DIR}/install_${app}.sh"
  chmod +x "${STATE_DIR}/install_${app}.sh"
  bash "${STATE_DIR}/install_${app}.sh"

  grep -qx "$app" "$MANIFEST_FILE" || echo "$app" >>"$MANIFEST_FILE"
  create_app_helpers "$app"
  apt-get clean
  rm -rf /var/lib/apt/lists/*
  msg_ok "Installed ${app}"
done

CONTAINER_IP=$(hostname -I | awk '{print $1}')

echo ""
msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} installed services on ${CONTAINER_IP:-127.0.0.1}:${CL}"
if [[ -s "$MANIFEST_FILE" ]]; then
  while IFS= read -r app; do
    [[ -z "$app" ]] && continue
    port="${APP_PORTS[$app]:-unknown}"
    echo -e "  ${INFO}${YW}${app}:${CL} ${GATEWAY}${BGN}http://${CONTAINER_IP:-127.0.0.1}:${port}${CL}"
  done <"$MANIFEST_FILE"
else
  echo -e "  ${INFO}${YW}No apps selected. Run ${BGN}arrstack-menu${CL} ${YW}anytime.${CL}"
fi
echo ""

motd_ssh
customize