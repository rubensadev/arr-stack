#!/usr/bin/env bash
# ==============================================================================
# arr-stack.sh
#
# Installs a self-chosen selection of apps from the *Arr Suite category of
# community-scripts.org into ONE LXC container, in the same style as
# community-scripts itself (whiptail checklists, official install/update code).
#
# Available apps: Sonarr, Radarr, Prowlarr, Bazarr, Lidarr, Whisparr,
# Mylar3, Kapowarr, Seerr (successor of Jellyseerr+Overseerr), Wizarr,
# FlareSolverr, Cleanuparr, cross-seed, Notifiarr, Configarr, Recyclarr,
# Scraparr, Dispatcharr, MediaManager, UmlautAdaptarr.
#
# This script does NOT invent any installation or update logic of its own.
# It exclusively reuses the official community-scripts code:
#   - Container creation: ct/debian.sh
#   - Installing per app: install/<app>-install.sh
#   - Updating per app: the update_script() function from ct/<app>.sh
#
# Source: https://github.com/community-scripts/ProxmoxVE
# Category: https://community-scripts.org/category/arr-suite
#
# USAGE - exactly the same command, the script detects the context itself
# (just like community-scripts does by default, via 'pveversion'):
#
#   On the Proxmox HOST -> creates a NEW container:
#     bash -c "$(curl -fsSL https://raw.githubusercontent.com/arrbuilder/arr-stack/main/arr-stack.sh)"
#
#   INSIDE the LXC container itself (e.g. after 'pct enter <CTID>') -> updates
#   existing apps and/or adds new apps to THIS container:
#     bash -c "$(curl -fsSL https://raw.githubusercontent.com/arrbuilder/arr-stack/main/arr-stack.sh)"
#
# Manually override resources for a new installation (optional):
#   var_cpu=6 var_ram=6144 var_disk=25 bash -c "$(curl -fsSL https://raw.githubusercontent.com/arrbuilder/arr-stack/main/arr-stack.sh)"
# ==============================================================================

set -Eeo pipefail
# Note: deliberately NO "-u" (nounset). The official community-scripts code
# (build.func/core.func/ct scripts, loaded via source <(curl ...)) references
# variables like $SSH_CLIENT in several places without checking them first.
# That's normal under plain bash, but causes a fatal "unbound variable" crash
# under "-u". Since that code is reused unmodified, we leave "-u" out here.

# ------------------------------------------------------------------------------
# Shared app data (used in both host and container mode)
# ------------------------------------------------------------------------------
declare -A APP_LABELS=(
  ["sonarr"]="Sonarr - TV series management"
  ["radarr"]="Radarr - Movie management"
  ["prowlarr"]="Prowlarr - Indexer manager"
  ["bazarr"]="Bazarr - Subtitles for Sonarr/Radarr"
  ["lidarr"]="Lidarr - Music management"
  ["whisparr"]="Whisparr - Adult content manager"
  ["mylar3"]="Mylar3 - Comics management"
  ["kapowarr"]="Kapowarr - Comics management (alternative)"
  ["seerr"]="Seerr - Media requests (successor of Jellyseerr+Overseerr)"
  ["wizarr"]="Wizarr - Invitations for Plex/Jellyfin/Emby"
  ["flaresolverr"]="FlareSolverr - Cloudflare bypass proxy for indexers"
  ["cleanuparr"]="Cleanuparr - Cleans up stuck/malicious downloads"
  ["cross-seed"]="cross-seed - Cross-seeding tool"
  ["notifiarr"]="Notifiarr - Central notification hub"
  ["configarr"]="Configarr - TRaSH-Guides config sync (no web UI)"
  ["recyclarr"]="Recyclarr - TRaSH-Guides config sync (no web UI)"
  ["scraparr"]="Scraparr - Prometheus exporter for the *arr apps"
  ["dispatcharr"]="Dispatcharr - IPTV/EPG manager"
  ["mediamanager"]="MediaManager - Alternative media manager"
  ["umlautadaptarr"]="UmlautAdaptarr - Adapter/helper service"
)
ALL_KNOWN_APPS=(sonarr radarr prowlarr bazarr lidarr whisparr mylar3 kapowarr seerr wizarr \
  flaresolverr cleanuparr cross-seed notifiarr configarr recyclarr scraparr \
  dispatcharr mediamanager umlautadaptarr)
# Order in which apps appear in checklists
APP_ORDER=("${ALL_KNOWN_APPS[@]}")
# Apps that are checked by default on a NEW installation
DEFAULT_ON=(sonarr radarr prowlarr)

# Default ports as they actually appear in the official ct/*.sh scripts.
# "" (empty) means: CLI/cron tool without its own web UI.
declare -A APP_PORTS_DEFAULT=(
  ["sonarr"]="8989"
  ["radarr"]="7878"
  ["prowlarr"]="9696"
  ["bazarr"]="6767"
  ["lidarr"]="8686"
  ["whisparr"]="6969"
  ["mylar3"]="8090"
  ["kapowarr"]="5656"
  ["seerr"]="5055"
  ["wizarr"]="5690"
  ["flaresolverr"]="8191"
  ["cleanuparr"]="11011"
  ["cross-seed"]="2468"
  ["notifiarr"]="5454"
  ["configarr"]=""
  ["recyclarr"]=""
  ["scraparr"]="7100"
  ["dispatcharr"]="9191"
  ["mediamanager"]="8000"
  ["umlautadaptarr"]="5005"
)

# Five .NET Servarr apps for which we can reliably change the port
# (all of them via /var/lib/<app>/config.xml).
CUSTOMIZABLE_PORT_APPS=(sonarr radarr lidarr prowlarr whisparr)

# Configarr/Recyclarr don't run as "<name>.service" (a timer task and a
# cron job respectively) - hence an exception for detection.
declare -A APP_DETECT_OVERRIDE=(
  ["configarr"]="/etc/systemd/system/configarr-task.service"
  ["recyclarr"]="/etc/cron.d/recyclarr"
)

# Some apps build themselves from source (e.g. Seerr with pnpm) and
# therefore need a hard minimum - community-scripts itself refuses to
# proceed with a (update) build if the container is below these values
# (check_container_resources(), see ct/seerr.sh). This table raises our own
# resource staffel to at least this level if such an app is selected.
declare -A APP_MIN_CPU=(
  ["seerr"]="4"
)
declare -A APP_MIN_RAM=(
  ["seerr"]="4096"
)

# Note: Huntarr is listed on community-scripts.org, but at the time of
# writing has no install script in the main repo and is therefore left out
# here. Jellyseerr/Overseerr have been merged into "Seerr".

# msg_info/msg_ok/msg_error/color/etc. come from core.func.
source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/core.func)
color 2>/dev/null || true
formatting 2>/dev/null || true
icons 2>/dev/null || true

# ------------------------------------------------------------------------------
# Context detection: exactly like community-scripts does it themselves in
# misc/build.func -> start(). 'pveversion' only exists on the Proxmox host,
# never inside an LXC container.
# ------------------------------------------------------------------------------
if command -v pveversion &>/dev/null; then
  MODE="host"
else
  MODE="container"
fi

# ------------------------------------------------------------------------------
# Wrapper functions that depend on MODE, so the rest of this script doesn't
# need to know whether it's running on the host (then targets a container via
# pct exec/lxc-attach) or is already running inside the target container
# itself (then just runs local commands directly).
# ------------------------------------------------------------------------------
container_exec() {
  if [[ "$MODE" == "host" ]]; then
    pct exec "$CTID" -- "$@"
  else
    "$@"
  fi
}

container_run_script() {
  local script="$1"
  if [[ "$MODE" == "host" ]]; then
    lxc-attach -n "$CTID" -- bash -c "$script"
  else
    bash -c "$script"
  fi
}

container_run_script_silent() {
  local script="$1"
  if [[ "$MODE" == "host" ]]; then
    lxc-attach -n "$CTID" -- env PHS_SILENT=1 bash -c "$script"
  else
    env PHS_SILENT=1 bash -c "$script"
  fi
}

# ------------------------------------------------------------------------------
# Shared function: run an official install script (in $CTID on the host, or
# locally if we're already inside the container).
#
# This is exactly the mechanism build.func itself uses to run install/<app>.sh
# (see build_container() in misc/build.func):
#   - Export FUNCTIONS_FILE_PATH with the content of misc/install.func
#     (this gives the install script access to msg_info/msg_ok/$STD/etc.)
#   - Fetch and run the install script
# ------------------------------------------------------------------------------
run_official_install_script() {
  local nsapp="$1"   # e.g. "sonarr", "radarr", "prowlarr"

  echo -e "\n\033[1;44m################  Installing: ${APP_LABELS[$nsapp]:-$nsapp}  ################\033[0m\n"

  msg_info "Installing ${nsapp}"

  export FUNCTIONS_FILE_PATH
  FUNCTIONS_FILE_PATH="$(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/install.func)"
  if [[ -z "$FUNCTIONS_FILE_PATH" || ${#FUNCTIONS_FILE_PATH} -lt 100 ]]; then
    msg_error "Could not fetch misc/install.func"
    exit 1
  fi

  export DIAGNOSTICS="no"
  export RANDOM_UUID
  RANDOM_UUID="$(cat /proc/sys/kernel/random/uuid)"
  export SESSION_ID="${RANDOM_UUID:0:8}"
  export CACHER=""
  export CACHER_IP=""
  export CONTAINER_INSTALLING=true

  local install_script
  install_script="$(curl -fsSL "https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/install/${nsapp}-install.sh")"
  if [[ -z "$install_script" ]]; then
    msg_error "Could not fetch install/${nsapp}-install.sh"
    exit 1
  fi

  container_run_script "$install_script"
  local exit_code=$?
  unset CONTAINER_INSTALLING

  if [[ $exit_code -ne 0 ]]; then
    msg_error "Installation of ${nsapp} failed (exit code ${exit_code})"
    exit "$exit_code"
  fi

  msg_ok "${nsapp} installed"
  echo -e "\033[1;42m################  Done: ${APP_LABELS[$nsapp]:-$nsapp}  ################\033[0m\n"
}

# ------------------------------------------------------------------------------
# Shared function: (re)install the "update" command inside the container,
# exactly like community-scripts does it themselves in install.func ->
# customize() (which writes "bash -c "$(curl .../ct/<app>.sh)"" to
# /usr/bin/update). Same here, but pointing at our own combined script.
#
# IMPORTANT: each install/<app>-install.sh itself also calls customize() at
# the end, which overwrites /usr/bin/update with a reference to just that one
# app. This function must therefore always be called AFTER all
# run_official_install_script calls (both for a new installation and when
# adding apps later), otherwise the last-installed app wins and typing
# "update" no longer works for the whole stack.
# ------------------------------------------------------------------------------
ARR_STACK_URL="https://gitea.example.invalid/private-user/Combined-Arr-stack/raw/branch/main/arr.stack.sh"

install_update_alias() {
  msg_info "Setting up update command"
  printf '#!/usr/bin/env bash\nbash -c "$(curl -fsSL %s)"\n' "$ARR_STACK_URL" | container_exec tee /usr/bin/update >/dev/null
  container_exec chmod +x /usr/bin/update
  msg_ok "Later, just type 'update' in the container console to update/add apps"
}

# ------------------------------------------------------------------------------
# Shared function: apply a chosen custom port.
#
# Sonarr/Radarr/Lidarr/Prowlarr/Whisparr create /var/lib/<app>/config.xml
# themselves on their very first start, containing <Port>...</Port>. We
# adjust that here (stop the service, change the port in config.xml, start
# the service).
# ------------------------------------------------------------------------------
apply_custom_port() {
  local nsapp="$1" newport="$2"
  local cfg="/var/lib/${nsapp}/config.xml"

  msg_info "Changing port of ${nsapp} to ${newport}"

  local waited=0
  while ! container_exec test -f "$cfg" 2>/dev/null; do
    sleep 2
    waited=$((waited + 2))
    if (( waited >= 30 )); then
      msg_error "Could not find ${cfg} within 30s - ${nsapp} keeps its default port"
      return
    fi
  done

  container_exec bash -c "systemctl stop ${nsapp} && sed -i 's#<Port>[0-9]*</Port>#<Port>${newport}</Port>#' '${cfg}' && systemctl start ${nsapp}"
  msg_ok "${nsapp} is now running on port ${newport}"
}

# ------------------------------------------------------------------------------
# Shared function: is an app already installed?
# ------------------------------------------------------------------------------
is_app_installed() {
  local nsapp="$1"
  if [[ -n "${APP_DETECT_OVERRIDE[$nsapp]:-}" ]]; then
    container_exec test -f "${APP_DETECT_OVERRIDE[$nsapp]}" >/dev/null 2>&1
  else
    container_exec systemctl list-unit-files --no-legend "${nsapp}.service" 2>/dev/null | grep -q "${nsapp}.service"
  fi
}

# ==============================================================================
# CONTAINER MODE: we're already running INSIDE the LXC container.
# Automatically update existing apps and/or add new apps - no CTID or extra
# argument needed, exactly like community-scripts does by default.
# ==============================================================================
if [[ "$MODE" == "container" ]]; then
  echo "=== Arr-Stack: detected that this script is running INSIDE a container ==="
  echo "Existing apps will be updated, new apps can optionally be added."
  echo "Searching for apps..."

  INSTALLED_APPS=()
  for app in "${ALL_KNOWN_APPS[@]}"; do
    is_app_installed "$app" && INSTALLED_APPS+=("$app")
  done

  if [[ ${#INSTALLED_APPS[@]} -eq 0 ]]; then
    echo "No known Arr Suite apps found in this container." >&2
    echo "(Is this actually a container created with this script?)" >&2
    exit 1
  fi

  # Checklist with ALL known apps: already-installed ones are checked (will
  # be updated), not-yet-installed ones are unchecked but selectable (will
  # then be added as a new app to this container).
  UPDATE_CHECKLIST_OPTIONS=()
  for app in "${APP_ORDER[@]}"; do
    desc="${APP_LABELS[$app]:-$app}"
    desc="${desc#*- }"
    state="OFF"
    for installed in "${INSTALLED_APPS[@]}"; do
      [[ "$installed" == "$app" ]] && state="ON"
    done
    [[ "$state" == "OFF" ]] && desc="[NEW] $desc"
    UPDATE_CHECKLIST_OPTIONS+=("$app" "$desc" "$state")
  done

  UPDATE_SELECTED_RAW=$(whiptail --title "UPDATE / ADD APPS" \
    --checklist "\nAlready checked = will be updated.\n[NEW] = not yet installed, check to add it.\n\nSPACE = toggle selection\nTAB = switch between list and buttons\nENTER = confirm" \
    24 78 12 "${UPDATE_CHECKLIST_OPTIONS[@]}" \
    3>&1 1>&2 2>&3) || { echo "Cancelled."; exit 1; }

  UPDATE_SELECTED_APPS=()
  eval "for _a in $UPDATE_SELECTED_RAW; do UPDATE_SELECTED_APPS+=(\"\$_a\"); done"

  if [[ ${#UPDATE_SELECTED_APPS[@]} -eq 0 ]]; then
    echo "Nothing selected. No action taken." >&2
    exit 0
  fi

  # Split the selection into "update" (already installed) and "add new"
  TO_UPDATE=()
  TO_INSTALL=()
  for app in "${UPDATE_SELECTED_APPS[@]}"; do
    already=0
    for installed in "${INSTALLED_APPS[@]}"; do
      [[ "$installed" == "$app" ]] && already=1
    done
    if [[ $already -eq 1 ]]; then
      TO_UPDATE+=("$app")
    else
      TO_INSTALL+=("$app")
    fi
  done

  # Warn if a newly-to-be-installed app has a resource minimum (e.g. Seerr:
  # 4 vCPU/4096MB for its build process) and this container is currently
  # below that. We can't resize the container from inside it ourselves
  # (that's a host-only task via 'pct set'), so we only inform.
  for app in "${TO_INSTALL[@]}"; do
    min_cpu="${APP_MIN_CPU[$app]:-0}"
    min_ram="${APP_MIN_RAM[$app]:-0}"
    if (( min_cpu > 0 || min_ram > 0 )); then
      current_cpu=$(nproc)
      current_ram=$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo)
      if (( current_cpu < min_cpu || current_ram < min_ram )); then
        echo "WARNING: ${app} needs at least ${min_cpu} vCPU / ${min_ram} MB," >&2
        echo "this container currently has ${current_cpu} vCPU / ${current_ram} MB." >&2
        echo "Increase this first from the Proxmox host, e.g.:" >&2
        echo "  pct set <CTID> -cores ${min_cpu} -memory ${min_ram}" >&2
        echo "otherwise the installation/update of ${app} may fail." >&2
      fi
    fi
  done

  # For newly-to-be-added apps: optionally choose a custom port
  declare -A APP_CUSTOM_PORTS=()
  if [[ ${#TO_INSTALL[@]} -gt 0 ]]; then
    NEW_CUSTOMIZABLE=()
    for app in "${TO_INSTALL[@]}"; do
      for c in "${CUSTOMIZABLE_PORT_APPS[@]}"; do
        [[ "$c" == "$app" ]] && NEW_CUSTOMIZABLE+=("$app")
      done
    done
    if [[ ${#NEW_CUSTOMIZABLE[@]} -gt 0 ]]; then
      if whiptail --title "ADVANCED" --defaultno --yesno \
        "Do you want to set a custom port for the newly added app(s)?\n\nThis is possible for: ${NEW_CUSTOMIZABLE[*]}\n(other new apps will get their default port)" \
        14 70; then
        for app in "${NEW_CUSTOMIZABLE[@]}"; do
          chosen_port=$(whiptail --title "Port for ${app}" --inputbox \
            "Default port is ${APP_PORTS_DEFAULT[$app]}.\nEnter the desired port, or leave it as-is for the default." \
            10 60 "${APP_PORTS_DEFAULT[$app]}" \
            3>&1 1>&2 2>&3) || chosen_port="${APP_PORTS_DEFAULT[$app]}"
          if [[ "$chosen_port" =~ ^[0-9]+$ ]] && (( chosen_port >= 1 && chosen_port <= 65535 )); then
            APP_CUSTOM_PORTS["$app"]="$chosen_port"
          else
            echo "Invalid port for ${app}, keeping default (${APP_PORTS_DEFAULT[$app]})." >&2
          fi
        done
      fi
    fi
  fi

  # Install new apps
  for app in "${TO_INSTALL[@]}"; do
    run_official_install_script "$app"
  done

  # Apply custom ports to the newly installed apps
  for app in "${!APP_CUSTOM_PORTS[@]}"; do
    default_port="${APP_PORTS_DEFAULT[$app]}"
    custom_port="${APP_CUSTOM_PORTS[$app]}"
    [[ "$custom_port" != "$default_port" ]] && apply_custom_port "$app" "$custom_port"
  done

  # Restore the "update" command if new apps were installed (each
  # install/<app>-install.sh also overwrites /usr/bin/update itself, see
  # install_update_alias above).
  if [[ ${#TO_INSTALL[@]} -gt 0 ]]; then
    install_update_alias
  fi

  # Update existing apps via the official update_script() (PHS_SILENT)
  for app in "${TO_UPDATE[@]}"; do
    echo "--- Updating: ${app} ---"
    ct_script="$(curl -fsSL "https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/${app}.sh")"
    if [[ -z "$ct_script" ]]; then
      echo "ERROR: could not fetch ct/${app}.sh, skipped." >&2
      continue
    fi
    if container_run_script_silent "$ct_script"; then
      echo "OK: ${app} updated."
    else
      echo "ERROR: update of ${app} failed (see output above)." >&2
    fi
  done

  if [[ ${#TO_INSTALL[@]} -gt 0 ]]; then
    IP=$(hostname -I 2>/dev/null | awk '{print $1}')
    echo -e "\nNewly added:"
    for app in "${TO_INSTALL[@]}"; do
      port="${APP_CUSTOM_PORTS[$app]:-${APP_PORTS_DEFAULT[$app]}}"
      if [[ -n "$port" ]]; then
        echo -e "${APP_LABELS[$app]}: http://${IP}:${port}"
      else
        echo -e "${APP_LABELS[$app]}: no web UI, CLI/cron only"
      fi
    done
  fi

  echo -e "\nDone updating/adding."
  exit 0
fi

# ==============================================================================
# HOST MODE: create a new container and install the chosen apps.
# ==============================================================================

# ------------------------------------------------------------------------------
# STEP 0: general information screen
# ------------------------------------------------------------------------------
whiptail --backtitle "Arr-Stack (community-scripts based)" \
  --title "INFORMATION" \
  --ok-button "Next" \
  --msgbox "\nInstalls a self-chosen selection of apps from the *Arr Suite category of community-scripts.org into ONE LXC container, in the same style as community-scripts itself.\n\nAvailable apps: Sonarr, Radarr, Prowlarr, Bazarr, Lidarr, Whisparr, Mylar3, Kapowarr, Seerr, Wizarr, FlareSolverr, Cleanuparr, cross-seed, Notifiarr, Configarr, Recyclarr, Scraparr, Dispatcharr, MediaManager, UmlautAdaptarr.\n\nCPU/RAM/disk are automatically sized based on the number of apps chosen (can be overridden yourself).\n\nDoes NOT invent any installation logic: only reuses community-scripts' official container creation and install scripts." \
  24 76

# ------------------------------------------------------------------------------
# STEP 1: choose which apps to install via a checklist. This happens BEFORE
#         the container is created, so resources can be sized to the number
#         of apps chosen.
# ------------------------------------------------------------------------------
CHECKLIST_OPTIONS=()
for app in "${APP_ORDER[@]}"; do
  state="OFF"
  for d in "${DEFAULT_ON[@]}"; do [[ "$d" == "$app" ]] && state="ON"; done
  desc="${APP_LABELS[$app]#*- }"
  CHECKLIST_OPTIONS+=("$app" "$desc" "$state")
done

SELECTED_RAW=$(whiptail --backtitle "Arr-Stack (community-scripts based)" \
  --title "SELECT APPS" \
  --checklist "\nChoose which applications you want to install.\n\nSPACE = toggle selection\nTAB = switch between list and buttons\nENTER = confirm" \
  24 78 13 \
  "${CHECKLIST_OPTIONS[@]}" \
  3>&1 1>&2 2>&3) || {
  echo "Cancelled. No app has been installed." >&2
  exit 1
}

SELECTED_APPS=()
eval "for _a in $SELECTED_RAW; do SELECTED_APPS+=(\"\$_a\"); done"

if [[ ${#SELECTED_APPS[@]} -eq 0 ]]; then
  echo "No apps selected. Nothing will be installed." >&2
  exit 0
fi

# ------------------------------------------------------------------------------
# STEP 1b (Advanced, optional): choose custom ports for the five
# .NET Servarr apps (see apply_custom_port above).
# ------------------------------------------------------------------------------
declare -A APP_CUSTOM_PORTS=()

CUSTOMIZABLE_SELECTED=()
for app in "${SELECTED_APPS[@]}"; do
  for c in "${CUSTOMIZABLE_PORT_APPS[@]}"; do
    [[ "$app" == "$c" ]] && CUSTOMIZABLE_SELECTED+=("$app")
  done
done

if [[ ${#CUSTOMIZABLE_SELECTED[@]} -gt 0 ]]; then
  if whiptail --title "ADVANCED" --defaultno --yesno \
    "Do you want to set custom ports for the selected apps?\n\nThis is only possible for: ${CUSTOMIZABLE_SELECTED[*]}\n(other apps keep their default port)" \
    14 70; then
    for app in "${CUSTOMIZABLE_SELECTED[@]}"; do
      chosen_port=$(whiptail --title "Port for ${app}" --inputbox \
        "Default port is ${APP_PORTS_DEFAULT[$app]:-${app}}.\nEnter the desired port, or leave it as-is for the default." \
        10 60 "${APP_PORTS_DEFAULT[$app]}" \
        3>&1 1>&2 2>&3) || chosen_port="${APP_PORTS_DEFAULT[$app]}"
      if [[ "$chosen_port" =~ ^[0-9]+$ ]] && (( chosen_port >= 1 && chosen_port <= 65535 )); then
        APP_CUSTOM_PORTS["$app"]="$chosen_port"
      else
        echo "Invalid port for ${app}, keeping default (${APP_PORTS_DEFAULT[$app]})." >&2
      fi
    done
  fi
fi

# ------------------------------------------------------------------------------
# STEP 2: suggest resources based on the number of apps chosen.
#
# Fixed staffel (adjust to taste):
#   1-2 apps  -> 1 vCPU / 2048 MB / 8 GB
#   3-4 apps  -> 2 vCPU / 3072 MB / 12 GB
#   5-8 apps  -> 3 vCPU / 4096 MB / 16 GB
#   9+  apps  -> 4 vCPU / 5120 MB / 16 GB
#
# This is a suggestion - you can always override it by passing
# var_cpu/var_ram/var_disk yourself, e.g.:
#   var_cpu=8 var_ram=8192 bash -c "$(curl -fsSL .../arr-stack.sh)"
# ------------------------------------------------------------------------------
n=${#SELECTED_APPS[@]}

if   (( n <= 2 )); then suggested_cpu=1; suggested_ram=2048; suggested_disk=8
elif (( n <= 4 )); then suggested_cpu=2; suggested_ram=3072; suggested_disk=12
elif (( n <= 8 )); then suggested_cpu=3; suggested_ram=4096; suggested_disk=16
else                    suggested_cpu=4; suggested_ram=5120; suggested_disk=16
fi

# Minimum requirements of individual apps (e.g. Seerr) may raise the staffel
# suggestion further, so a later (update) build isn't refused.
for app in "${SELECTED_APPS[@]}"; do
  min_cpu="${APP_MIN_CPU[$app]:-0}"
  min_ram="${APP_MIN_RAM[$app]:-0}"
  (( min_cpu > suggested_cpu )) && suggested_cpu=$min_cpu
  (( min_ram > suggested_ram )) && suggested_ram=$min_ram
done

export var_hostname="${var_hostname:-arr-suite}"
export var_cpu="${var_cpu:-$suggested_cpu}"
export var_ram="${var_ram:-$suggested_ram}"
export var_disk="${var_disk:-$suggested_disk}"
export var_tags="${var_tags:-arr;media}"

echo "Selected (${n} apps): ${SELECTED_APPS[*]}"
echo "Suggested resources: ${var_cpu} vCPU / ${var_ram} MB RAM / ${var_disk} GB disk"
echo "(override this beforehand with var_cpu=/var_ram=/var_disk= if you want different values)"

# ------------------------------------------------------------------------------
# STEP 3: create a bare Debian LXC via the official, unmodified ct/debian.sh.
#          This goes through the normal community-scripts installer (network /
#          storage selection, resources are already set above). Afterwards
#          $CTID is set.
# ------------------------------------------------------------------------------
source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/debian.sh)

if [[ -z "${CTID:-}" ]]; then
  echo "ERROR: could not determine CTID after container creation. Stopping." >&2
  exit 1
fi

msg_ok "Selected: ${SELECTED_APPS[*]}"

# ------------------------------------------------------------------------------
# STEP 4: run each official install script in the freshly created container
#         (run_official_install_script uses $CTID via container_run_script,
#         see above).
#
# Note: each install/<app>-install.sh itself also calls customize() at the
# end (official community-scripts code), and THAT in turn overwrites
# /usr/bin/update with a reference to just that one app. Our own "update"
# alias (see install_update_alias above) must therefore only be set AFTER
# the whole install loop, otherwise the last-installed app simply wins.
# ------------------------------------------------------------------------------
for app in "${SELECTED_APPS[@]}"; do
  run_official_install_script "$app"
done

# ------------------------------------------------------------------------------
# STEP 4b: actually apply the chosen custom ports.
# ------------------------------------------------------------------------------
for app in "${!APP_CUSTOM_PORTS[@]}"; do
  default_port="${APP_PORTS_DEFAULT[$app]}"
  custom_port="${APP_CUSTOM_PORTS[$app]}"
  if [[ "$custom_port" != "$default_port" ]]; then
    apply_custom_port "$app" "$custom_port"
  fi
done

# ------------------------------------------------------------------------------
# STEP 4c: (re)set the "update" command - must happen after all installs,
#          see install_update_alias above.
# ------------------------------------------------------------------------------
install_update_alias

# ------------------------------------------------------------------------------
# Done - fetch IP and show a summary of only what was installed
# ------------------------------------------------------------------------------
IP=$(pct exec "$CTID" -- hostname -I 2>/dev/null | awk '{print $1}')

msg_ok "Installation complete in CT ${CTID}\n"
for app in "${SELECTED_APPS[@]}"; do
  port="${APP_CUSTOM_PORTS[$app]:-${APP_PORTS_DEFAULT[$app]}}"
  if [[ -n "$port" ]]; then
    echo -e "${APP_LABELS[$app]}: http://${IP}:${port}"
  else
    echo -e "${APP_LABELS[$app]}: no web UI, CLI/cron only (runs in CT ${CTID})"
  fi
done

echo ""
echo "Want to update later or add apps? Log into the container:"
echo "  pct enter ${CTID}"
echo "and type:"
echo "  update"