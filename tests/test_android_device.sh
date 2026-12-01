#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../scripts/android_device.sh
source "$ROOT/scripts/android_device.sh"

# Keep the diagnostics tests off this machine's real ADB server log: no running
# server is found, no exported log path wins, and the default log names (keyed
# by uid) point at files that do not exist. A case that needs a server log sets
# ANDROID_ADB_LOG_PATH or TMPDIR itself.
unset ANDROID_ADB_LOG_PATH
pgrep() { return 1; }
id() {
  if [[ "${1:-}" == "-u" ]]; then
    printf '%s\n' 'mobile-e2e-test'
  else
    command id "$@"
  fi
}

NOTES=""
note() {
  NOTES+="$*"$'\n'
}

MAESTRO_RESULT=0
MAESTRO_OUTPUT=""
maestro() {
  printf '%s' "$MAESTRO_OUTPUT"
  return "$MAESTRO_RESULT"
}

AVD_LIST=""
fake_emulator() {
  [[ "${1:-}" == "-list-avds" ]] || return 64
  printf '%s\n' "$AVD_LIST"
}

AVDMANAGER_RESULT=0
AVDMANAGER_REGISTERS=1
AVDMANAGER_NAME=""
AVDMANAGER_STDIN=""
AVDMANAGER_ARGS=""
AVDMANAGER_AVD_HOME=""
AVDMANAGER_CALLS=0
avdmanager() {
  AVDMANAGER_CALLS=$((AVDMANAGER_CALLS + 1))
  AVDMANAGER_STDIN=$(cat)
  AVDMANAGER_ARGS="$*"
  AVDMANAGER_AVD_HOME="${ANDROID_AVD_HOME:-}"
  local previous=""
  local argument
  for argument in "$@"; do
    if [[ "$previous" == "--name" ]]; then
      AVDMANAGER_NAME="$argument"
    fi
    previous="$argument"
  done
  if [[ "$AVDMANAGER_RESULT" -eq 0 && "$AVDMANAGER_REGISTERS" == 1 ]]; then
    AVD_LIST="$AVDMANAGER_NAME"
  fi
  return "$AVDMANAGER_RESULT"
}

UNAME_MACHINE="x86_64"
uname() {
  [[ "${1:-}" == "-m" ]] || return 64
  printf '%s\n' "$UNAME_MACHINE"
}

TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mobile-e2e-android-device.XXXXXX")"
START_LOG="$TEST_DIR/start-device.log"
ANDROID_AVD_HOME="$TEST_DIR/avd"
export ANDROID_AVD_HOME
cleanup_test_dir() {
  find "$TEST_DIR" -mindepth 1 -delete
  rmdir "$TEST_DIR"
}
trap cleanup_test_dir EXIT

mkdir -p "$ANDROID_AVD_HOME/Maestro_ANDROID_pixel_7_android-35.avd"
touch "$ANDROID_AVD_HOME/Maestro_ANDROID_pixel_7_android-35.ini"
AVDMANAGER_CALLS=0
if create_headless_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$TEST_DIR/avdmanager.log"; then
  echo "expected stale AVD registration to fail without being overwritten" >&2
  exit 1
fi
[[ "$AVDMANAGER_CALLS" -eq 0 ]]
grep -Fq "refusing to overwrite" "$TEST_DIR/avdmanager.log"
find "$ANDROID_AVD_HOME" -mindepth 1 -delete

AVD_LIST=""
AVDMANAGER_RESULT=0
AVDMANAGER_REGISTERS=1
create_headless_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$TEST_DIR/avdmanager.log"
[[ "$AVDMANAGER_NAME" == "Maestro_ANDROID_pixel_7_android-35" ]]
[[ "$AVDMANAGER_STDIN" == "no" ]]
[[ "$AVDMANAGER_ARGS" == *"--package system-images;android-35;google_apis;x86_64"* ]]
[[ "$AVDMANAGER_ARGS" == *"--abi x86_64"* ]]
[[ "$AVDMANAGER_AVD_HOME" == "$TEST_DIR/avd" ]]
[[ -d "$ANDROID_AVD_HOME" ]]
grep -Fq "ANDROID_AVD_HOME: $TEST_DIR/avd" "$TEST_DIR/avdmanager.log"

AVD_LIST=""
UNAME_MACHINE="arm64"
create_headless_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$TEST_DIR/avdmanager.log"
[[ "$AVDMANAGER_ARGS" == *"--package system-images;android-35;google_apis;arm64-v8a"* ]]
[[ "$AVDMANAGER_ARGS" == *"--abi arm64-v8a"* ]]

AVD_LIST=""
UNAME_MACHINE="x86_64"
AVDMANAGER_RESULT=1
if create_headless_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$TEST_DIR/avdmanager.log"; then
  echo "expected headless AVD creation failure to propagate" >&2
  exit 1
fi

AVD_LIST=""
AVDMANAGER_RESULT=0
AVDMANAGER_REGISTERS=0
if create_headless_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$TEST_DIR/avdmanager.log"; then
  echo "expected headless AVD creation to fail when avdmanager does not register it" >&2
  exit 1
fi
grep -Fq "exited successfully but did not register" "$TEST_DIR/avdmanager.log"
AVDMANAGER_REGISTERS=1

MAESTRO_RESULT=1
AVD_LIST=""
MAESTRO_OUTPUT="Created Android emulator: Maestro_ANDROID_pixel_7_android-35 (system-images;android-35;google_apis;x86_64)"
create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"
grep -Fq "using the direct headless launcher" <<<"$NOTES"
grep -Fq "exited with status 1 after creating the AVD" "$START_LOG"

NOTES=""
MAESTRO_RESULT=1
MAESTRO_OUTPUT=""
AVD_LIST="Maestro_ANDROID_pixel_7_android-35"
create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"

NOTES=""
MAESTRO_RESULT=1
AVD_LIST=""
if create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"; then
  echo "expected provisioning failure when no AVD exists" >&2
  exit 1
fi

NOTES=""
MAESTRO_RESULT=1
AVD_LIST="Maestro_ANDROID_pixel_6_android-33"
MAESTRO_OUTPUT="Created Android emulator: Maestro_ANDROID_pixel_6_android-33 (system-images;android-33;google_apis;x86_64)"
if create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"; then
  echo "expected provisioning failure when only a stale, wrong AVD exists" >&2
  exit 1
fi

NOTES=""
MAESTRO_RESULT=0
AVD_LIST=""
MAESTRO_OUTPUT=""
if create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"; then
  echo "expected provisioning failure when Maestro exits successfully without creating an AVD" >&2
  exit 1
fi

NOTES=""
MAESTRO_RESULT=0
AVD_LIST="Maestro_ANDROID_pixel_7_android-35"
MAESTRO_OUTPUT=""
create_maestro_android_avd fake_emulator "Maestro_ANDROID_pixel_7_android-35" "$START_LOG"

TRANSPORT_ARTIFACTS="$TEST_DIR/transport"
mkdir -p "$TRANSPORT_ARTIFACTS/debug"
printf '%s\n' \
  '16:39:00.482 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Define variables RUNNING' \
  '16:39:00.487 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Apply configuration RUNNING' \
  '16:39:01.223 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Run ../scripts/setup_run.js RUNNING' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" with clear state RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: Command failed (host:transport:emulator-5554): device offline' \
  'DeviceServerDiedException: Device server died during deviceInfo' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" with clear state FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
printf '%s\n' 'first Android attempt' >"$TRANSPORT_ARTIFACTS/run.log"
android_maestro_transport_failed_at_launch "$TRANSPORT_ARTIFACTS"
# Over TCP a dropped device is removed rather than reported offline, so Maestro
# says it is not found.
sed -i.bak \
  -e "s/: device offline/: device '127.0.0.1:5600' not found/" \
  -e '/DeviceServerDiedException/d' \
  "$TRANSPORT_ARTIFACTS/debug/maestro.log"
android_maestro_transport_failed_at_launch "$TRANSPORT_ARTIFACTS"

ADB_STATE="device"
ADB_BOOTED="1"
# A reboot takes the device offline for ADB_REBOOT_OFFLINE_POLLS get-state calls.
# State lives in files because callers read these answers in command
# substitutions, where variable changes would be lost.
ADB_LOG="$TEST_DIR/adb-calls.log"
ADB_REBOOT_FAILS=0
ADB_REBOOT_OFFLINE_POLLS=2
ADB_REBOOT_NEVER_GOES_DOWN=0
# adbd answers on TCP only after `tcpip` (until the next reboot) or when it
# listens there by default (ADB_TCP_DEFAULT_LISTENER), and only while
# ADB_TCP_ANSWERS is 1. ADB_TCP_BOOT_ID is the boot_id whatever answers on the
# TCP port reports. State lives in files for the same reason as above.
ADB_TCP_ANSWERS=1
ADB_TCP_DEFAULT_LISTENER=0
ADB_TCP_ALWAYS_STALE=0
ADB_TCP_BOOT_ID="boot-a"
adb_tcp_listening() {
  [[ "$ADB_TCP_DEFAULT_LISTENER" -eq 1 || -f "$TEST_DIR/adb-tcpip" ]]
}
# Guest eth0, which the emulator's port redirect delivers into, is up unless
# the adb-eth0 file says otherwise; while it is down
# no connect through the redirect is answered. ADB_ETH0_LATE=1 brings it up
# once the link dump has been read: a data call that comes up just after the
# switch looks.
# ADB_ETH0_IP=0 makes `ip -o link` fail. ADB_ISUB=0 makes `dumpsys isub` fail.
ADB_ETH0_LATE=0
ADB_ETH0_IP=1
ADB_ISUB=1
# `dumpsys isub` reports the default data subscription in the adb-default-data
# file (-1 until something sets it), ADB_ISUB_SLOT as slot 0's subscription
# (none when empty) and ADB_ISUB_SIM as its SIM state. The carrier config
# reload chooses subscription 1 as the default only with
# ADB_RELOAD_CHOOSES_DEFAULT=1; setDefaultDataSubId sets it unless
# ADB_SET_DEFAULT_REFUSED=1, which answers with a SecurityException instead.
# With ADB_ISUB_HANG_AFTER_RELOAD=1, `dumpsys isub` never answers between the
# reload and setDefaultDataSubId. ADB_BUILD_ID is the guest's ro.build.id
# (nothing when empty). With ADB_REBOOT_CLEARS_DEFAULT=1 a reboot comes back
# with no default data subscription, as a fresh boot can.
ADB_ISUB_SLOT=1
ADB_ISUB_SIM=LOADED
ADB_RELOAD_CHOOSES_DEFAULT=1
ADB_SET_DEFAULT_REFUSED=0
ADB_ISUB_HANG_AFTER_RELOAD=0
ADB_BUILD_ID=AE3A.240806.043
ADB_REBOOT_CLEARS_DEFAULT=0
adb_default_data() {
  cat "$TEST_DIR/adb-default-data" 2>/dev/null || printf '%s\n' -1
}
adb_eth0_state() {
  cat "$TEST_DIR/adb-${1:-eth0}" 2>/dev/null || printf '%s\n' up
}
adb_link_line() {
  if [[ "$(adb_eth0_state "$2")" == up ]]; then
    printf '%s: %s: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc mq state UP mode DEFAULT group default qlen 1000\\    link/ether 52:54:00:12:34:%s brd ff:ff:ff:ff:ff:ff\r\n' "$1" "$2" "$1"
  else
    printf '%s: %s: <BROADCAST,MULTICAST> mtu 1500 qdisc noop state DOWN mode DEFAULT group default qlen 1000\\    link/ether 52:54:00:12:34:%s brd ff:ff:ff:ff:ff:ff\r\n' "$1" "$2" "$1"
  fi
}
sleep() { :; }
adb() {
  local polls
  printf '%s\n' "$*" >>"$ADB_LOG"
  # ADB_HANG_ON and ADB_SLOW_ON: a pattern of the arguments that never answer
  # (until killed) or answer after 1.5 s.
  [[ -z "${ADB_HANG_ON:-}" || "$*" != $ADB_HANG_ON ]] || exec sleep 60
  [[ -z "${ADB_SLOW_ON:-}" || "$*" != $ADB_SLOW_ON ]] || command sleep 1.5
  # adb-tcp-online-after: how many more get-states a registered, offline
  # serial answers before adbd's answer arrives and it comes online by itself.
  if [[ "$*" == "-s 127.0.0.1:5600 get-state" && -f "$TEST_DIR/adb-tcp-registered" &&
        -f "$TEST_DIR/adb-tcp-online-after" ]]; then
    polls=$(<"$TEST_DIR/adb-tcp-online-after")
    if [[ "$polls" -gt 0 ]]; then
      printf '%s' $((polls - 1)) >"$TEST_DIR/adb-tcp-online-after"
    else
      rm -f "$TEST_DIR/adb-tcp-registered" "$TEST_DIR/adb-tcp-online-after"
      : >"$TEST_DIR/adb-tcp-connected"
    fi
  fi
  # A serial `adb connect` registered without adbd answering stays offline.
  if [[ "$*" == "-s 127.0.0.1:5600 get-state" && ! -f "$TEST_DIR/adb-tcp-connected" &&
        -f "$TEST_DIR/adb-tcp-registered" ]]; then
    printf '%s\n' 'error: device offline' >&2
    return 1
  elif [[ "$*" == "-s 127.0.0.1:5600 get-state" && ! -f "$TEST_DIR/adb-tcp-connected" ]]; then
    printf '%s\n' "error: device '127.0.0.1:5600' not found" >&2
    return 1
  fi
  # Every command over TCP fails once the connection is gone.
  [[ "$*" != "-s 127.0.0.1:5600 "* || -f "$TEST_DIR/adb-tcp-connected" ]] || return 1
  case "$*" in
    "start-server") return 0 ;;
    "disconnect "*) rm -f "$TEST_DIR/adb-tcp-connected" "$TEST_DIR/adb-tcp-registered" ;;
    *" tcpip 5555") : >"$TEST_DIR/adb-tcpip" ;;
    *" shell getprop service.adb.tcp.port")
      [[ ! -f "$TEST_DIR/adb-tcpip" ]] || printf '%s\n' 5555
      ;;
    *" emu redir add tcp:5600:5555")
      # The console refuses while it starts; the emulator keeps a redirect
      # until it exits.
      polls=$(cat "$TEST_DIR/adb-redir-refusals" 2>/dev/null || printf 0)
      if [[ "$polls" -gt 0 ]]; then
        printf '%s' $((polls - 1)) >"$TEST_DIR/adb-redir-refusals"
        printf '%s\n' 'error: could not connect to TCP port 5554: Connection refused' >&2
        return 1
      elif [[ -f "$TEST_DIR/adb-redir" ]]; then
        printf '%s\n' "KO: host port already active, use 'redir del' to remove first"
      else
        : >"$TEST_DIR/adb-redir"
        printf '%s\n' OK
      fi
      ;;
    *" emu redir list")
      [[ ! -f "$TEST_DIR/adb-redir" ]] || printf '%s\n' 'tcp:5600  => 5555 '
      printf '%s\n' OK
      ;;
    *" shell cat /proc/net/tcp /proc/net/tcp6")
      printf '%s\n' '  sl  local_address rem_address   st tx_queue rx_queue'
      printf '%s\n' '   0: 0100007F:13AD 00000000:0000 0A 00000000:00000000 00:00000000'
      ! adb_tcp_listening ||
        printf '%s\n' '   1: 00000000:15B3 00000000:0000 0A 00000000:00000000 00:00000000'
      ;;
    "connect 127.0.0.1:5600")
      # adb-tcp-stale-connects is how many connects adbd never answers (every
      # one with ADB_TCP_ALWAYS_STALE=1): adb
      # registers the serial anyway, and every later connect to it only says
      # "already connected" until it is disconnected.
      polls=$(cat "$TEST_DIR/adb-tcp-stale-connects" 2>/dev/null || printf 0)
      if [[ -f "$TEST_DIR/adb-tcp-connected" || -f "$TEST_DIR/adb-tcp-registered" ]]; then
        printf '%s\n' 'already connected to 127.0.0.1:5600'
      elif [[ ! -f "$TEST_DIR/adb-redir" ]]; then
        printf '%s\n' 'failed to connect to 127.0.0.1:5600: Connection refused'
        return 1
      elif [[ "$ADB_TCP_ALWAYS_STALE" -eq 1 || "$polls" -gt 0 || "$(adb_eth0_state)" != up ]]; then
        [[ "$polls" -eq 0 ]] || printf '%s' $((polls - 1)) >"$TEST_DIR/adb-tcp-stale-connects"
        : >"$TEST_DIR/adb-tcp-registered"
        printf '%s\n' 'failed to connect to 127.0.0.1:5600'
        return 1
      elif [[ "$ADB_TCP_ANSWERS" -eq 1 ]] && adb_tcp_listening; then
        : >"$TEST_DIR/adb-tcp-connected"
        printf '%s\n' 'connected to 127.0.0.1:5600'
      else
        printf '%s\n' 'failed to connect to 127.0.0.1:5600'
        return 1
      fi
      ;;
    "-s 127.0.0.1:5600 get-state")
      [[ -f "$TEST_DIR/adb-tcp-connected" ]] || return 1
      printf '%s\n' device
      ;;
    "-s 127.0.0.1:5600 shell getprop sys.boot_completed")
      [[ -f "$TEST_DIR/adb-tcp-connected" ]] || return 1
      polls=$(cat "$TEST_DIR/adb-tcp-booting" 2>/dev/null || printf 0)
      if [[ "$polls" -gt 0 ]]; then
        printf '%s' $((polls - 1)) >"$TEST_DIR/adb-tcp-booting"
        printf '%s\n' 0
      else
        printf '%s\n' 1
      fi
      ;;
    "-s 127.0.0.1:5600 shell cat /proc/sys/kernel/random/boot_id")
      [[ -f "$TEST_DIR/adb-tcp-connected" ]] || return 1
      printf '%s\r\n' "$ADB_TCP_BOOT_ID"
      ;;
    *" shell cat /proc/sys/kernel/random/boot_id") printf '%s\r\n' boot-a ;;
    *" reboot")
      [[ "$ADB_REBOOT_FAILS" -eq 0 ]] || return 1
      # A reboot ends adbd's TCP listener and the connection to it.
      rm -f "$TEST_DIR/adb-tcpip" "$TEST_DIR/adb-tcp-connected"
      [[ "$ADB_REBOOT_CLEARS_DEFAULT" -ne 1 ]] || rm -f "$TEST_DIR/adb-default-data"
      [[ "$ADB_REBOOT_NEVER_GOES_DOWN" -eq 1 ]] ||
        printf '%s' "$ADB_REBOOT_OFFLINE_POLLS" >"$TEST_DIR/adb-offline-polls"
      ;;
    *" get-state")
      if [[ -f "$TEST_DIR/adb-offline-polls" ]]; then
        polls=$(<"$TEST_DIR/adb-offline-polls")
        if [[ "$polls" -gt 0 ]]; then
          printf '%s' $((polls - 1)) >"$TEST_DIR/adb-offline-polls"
          printf '%s\n' offline
          return 0
        fi
      fi
      printf '%s\n' "$ADB_STATE"
      ;;
    *" shell getprop sys.boot_completed")
      if [[ -f "$TEST_DIR/adb-offline-polls" ]] &&
         [[ "$(<"$TEST_DIR/adb-offline-polls")" -gt 0 ]]; then
        printf '%s\n' 0
      else
        printf '%s\n' "$ADB_BOOTED"
      fi
      ;;
    *" shell pm path android") printf '%s\n' 'package:/system/framework/framework-res.apk' ;;
    *" shell cat /proc/uptime") printf '%s\n' '12.34 10.00' ;;
    *" shell input keyevent 82") return 0 ;;
    "devices -l") printf '%s\n' 'emulator-5554 device product:sdk' ;;
    *" logcat -d -b crash -t 80") printf '%s\n' 'crash buffer line' ;;
    *" shell ps -A -o PID,PPID,STIME,ETIME,NAME")
      # A wedged transport: the query never answers until it is killed.
      [[ "${ADB_PS_HANGS:-0}" -eq 0 ]] || exec sleep 30
      printf '%s\n' '  PID  PPID STIME ELAPSED NAME' \
        '  321     1 06:30   05:12 adbd' '  999   321 06:34   01:02 screenrecord' \
        ' 1200     1 06:30   05:12 surfaceflinger'
      ;;
    *" logcat -d -s adbd")
      for polls in $(seq 1 250); do printf 'adbd log line %s\n' "$polls"; done
      ;;
    *" shell ip -o link")
      if [[ -n "${ADB_LINK_DUMP:-}" ]]; then
        printf '%s\n' "$ADB_LINK_DUMP"
        return 0
      elif [[ "$ADB_ETH0_IP" -eq 0 ]]; then
        printf '%s\n' 'Cannot open netlink socket: Permission denied' >&2
        return 1
      fi
      printf '%s\r\n' '1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT'
      printf '%s\r\n' '5: tunl0@NONE: <NOARP> mtu 1480 qdisc noop state DOWN mode DEFAULT'
      adb_link_line 15 eth0
      adb_link_line 16 wlan0
      [[ "$ADB_ETH0_LATE" -ne 1 ]] || printf '%s\n' up >"$TEST_DIR/adb-eth0"
      ;;
    *" shell settings get global mobile_data"|*" shell settings get global mobile_data_always_on"|\
    *" shell settings get global multi_sim_data_call")
      printf '%s\r\n' 1
      ;;
    *" shell settings get global airplane_mode_on")
      printf '%s\r\n' 0
      ;;
    *" shell ip -4 -o addr") printf '%s\n' '1: lo    inet 127.0.0.1/8 scope host lo' ;;
    *" emu gsm status") printf '%s\n' 'gsm voice state: home' 'gsm data state:  home' OK ;;
    *" shell dumpsys telephony.registry")
      printf '%s\n' '  mCallState=0' '  mDataConnectionState=0' '  mServiceState=Voice: IN_SERVICE'
      ;;
    *" shell dumpsys isub")
      [[ ! -f "$TEST_DIR/adb-isub-hang" ]] || exec sleep 60
      if [[ "$ADB_ISUB" -eq 0 ]]; then
        printf '%s\n' "Can't find service: isub"
        return 1
      fi
      printf '%s\r\n' 'SubscriptionManagerService:' 'Active modem count=1' 'Logical SIM slot sub id mapping:'
      [[ -z "$ADB_ISUB_SLOT" ]] || printf '  Logical SIM slot 0: subId=%s\r\n' "$ADB_ISUB_SLOT"
      printf '%s\r\n' 'ICCID:' '  slot 0: 8901410321111851****' '' 'defaultSubId=1' \
        '  subId=1 iccId=8901410321111851**** cardString=8901410321111851**** cardId=0 carrierId=1' \
        '  [subId=2 ICCID=89014103211118510720]' \
        "defaultDataSubId=$(adb_default_data)" 'activeDataSubId=-1' 'areAllSubscriptionsLoaded=true' \
        "mSimState[0]=$ADB_ISUB_SIM" \
        'All subscriptions:' '  [SubscriptionInfoInternal: id=1 iccId=8901410321111851****]'
      for polls in $(seq 1 30); do printf '  history %s\r\n' "$polls"; done
      printf '%s\r\n' '  subId=9 (past the head)'
      ;;
    *" shell getprop ro.build.id") [[ -z "$ADB_BUILD_ID" ]] || printf '%s\r\n' "$ADB_BUILD_ID" ;;
    *" shell service call carrier_config 5 i32 0 s16 LOADED")
      [[ "$ADB_RELOAD_CHOOSES_DEFAULT" -ne 1 ]] || printf '%s\n' 1 >"$TEST_DIR/adb-default-data"
      [[ "$ADB_ISUB_HANG_AFTER_RELOAD" -ne 1 ]] || : >"$TEST_DIR/adb-isub-hang"
      printf '%s\r\n' "Result: Parcel(00000000    '....')"
      ;;
    *" shell service call isub 31 i32 "*)
      rm -f "$TEST_DIR/adb-isub-hang"
      if [[ "$ADB_SET_DEFAULT_REFUSED" -eq 1 ]]; then
        printf '%s\r\n' "Result: Parcel(ffffffff 0000001a 00650053 00750063 '........S.e.c.u')"
        return 0
      fi
      polls="$*"
      printf '%s\n' "${polls##* }" >"$TEST_DIR/adb-default-data"
      printf '%s\r\n' "Result: Parcel(00000000    '....')"
      ;;
    *" logcat -d -b main")
      printf '%s\n' 'I ActivityManager: Start proc com.android.phone' \
        'D PhoneSwitcher: main buffer line'
      ;;
    *" logcat -d -b radio")
      printf '%s\n' 'D RILJ : [UNSL]< UNSOL_SIGNAL_STRENGTH' 'D RILJ : [0451]> SETUP_DATA_CALL' \
        'D DataNetwork-1: setupDataCall: failed' 'D RetryManager: next retry in 60000ms' \
        "D TelephonyNetworkFactory[0]: onNeedNetworkFor [NetworkRequest [ REQUEST id=114, [ Transports: CELLULAR Capabilities: NOT_METERED&INTERNET&NOT_RESTRICTED&TRUSTED&NOT_VPN&NOT_VCN_MANAGED&NOT_SUSPENDED&NOT_CONGESTED Uid: 10151 RequestorUid: 10151 RequestorPkg: io.customer.android.sample.java_layout UnderlyingNetworks: Null] ], mPriority=20, state=UNSATISFIED, mAttachedDataNetwork=null, isMetered=true] shouldApply false" \
        'D TelephonyNetworkFactory[0]: onReleaseNetworkFor [NetworkRequest [ REQUEST id=110, [ Transports: CELLULAR ] ]] applied false' \
        'D PhoneSwitcher: evaluating due to SIM_LOADED retry' \
        'D DNC-0   : onAddNetworkRequest: added [NetworkRequest [ BACKGROUND_REQUEST id=2, [ Transports: CELLULAR ] ]]' \
        'D DNC-0   : Data evaluation: evaluation reason:NEW_REQUEST, Data disallowed reasons: RETRY_SCHEDULED, candidate profile=null' \
        'D DNC-0   : Data evaluation: evaluation reason:DATA_RETRY, Data allowed reason: NORMAL, candidate profile=internet' \
        'D SST     : [0] Poll ServiceState done'
      ;;
    *) return 64 ;;
  esac
}
ANDROID_RETRY_CALLS=0
ANDROID_RETRY_RESULT=0
android_retry_command() {
  ANDROID_RETRY_CALLS=$((ANDROID_RETRY_CALLS + 1))
  # Mirror run.sh's top-level cleanup gate: a nested retry must retain the
  # first-attempt bundle that the recovery wrapper just captured.
  if [[ "${E2E_RECOVERY_ATTEMPT:-0}" != 1 ]]; then
    find "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1" -mindepth 1 -delete
    rmdir "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1"
  fi
  [[ -d "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1" ]] || return 65
  return "$ANDROID_RETRY_RESULT"
}
printf '%s\n' 'first Android live diagnostics' \
  >"$TRANSPORT_ARTIFACTS/device-live.log"
# A recovered retry goes green, so the drop must be announced on the run page.
RECOVERY_OUTPUT="$TEST_DIR/recovery-output.log"
GITHUB_STEP_SUMMARY="$TEST_DIR/step-summary.md"
SUITE="message-inbox"
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
grep -Eq '^::warning::Android device went offline .* suite message-inbox;' \
  "$RECOVERY_OUTPUT"
[[ "$(grep -c 'message-inbox' "$GITHUB_STEP_SUMMARY")" -eq 1 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]
[[ -f "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/debug/maestro.log" ]]
grep -Fq 'first Android attempt' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/run.log"
grep -Fq 'first Android live diagnostics' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/device-live.log"
grep -Fq 'Recovered from an Android device transport failure' \
  "$TRANSPORT_ARTIFACTS/run.log"
[[ -z "${E2E_RECOVERY_ATTEMPT+x}" ]]
# The device is rebooted before the retry, and its state is recorded both at the
# failure and after the restart.
grep -Fxq -- '-s emulator-5554 reboot' "$ADB_LOG"
grep -Fq '== at failure' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"
grep -Fq '== after restart' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"
grep -Fq '12.34 10.00' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"

# A failed retry must keep the retry status and must not claim recovery.
ANDROID_RETRY_CALLS=0
ANDROID_RETRY_RESULT=9
printf '%s\n' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
: >"$TRANSPORT_ARTIFACTS/run.log"
# Local runs have no step summary or SUITE; the warning falls back to the flow
# directory name and nothing else is written.
unset GITHUB_STEP_SUMMARY SUITE
set +e
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
grep -Eq '^::warning::Android device went offline .* suite transport;' \
  "$RECOVERY_OUTPUT"
[[ "$(grep -c 'suite' "$TEST_DIR/step-summary.md")" -eq 1 ]]
GITHUB_STEP_SUMMARY="$TEST_DIR/step-summary.md"
[[ "$android_recovery_result" -eq 9 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]
grep -Fq 'retry also failed with exit 9' "$TRANSPORT_ARTIFACTS/run.log"
if grep -Fq 'Recovered from an Android device transport failure' \
  "$TRANSPORT_ARTIFACTS/run.log"; then
  echo "expected a failed retry not to claim recovery" >&2
  exit 1
fi
ANDROID_RETRY_RESULT=0

ANDROID_RETRY_CALLS=0
printf '%s\n' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  '16:39:01.680 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Tap on id: login_button RUNNING' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
set +e
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
# Failures outside the recovery path stay unannounced.
if grep -Fq '::warning::' "$RECOVERY_OUTPUT"; then
  echo "expected no recovery warning when the retry path is not taken" >&2
  exit 1
fi
[[ "$(grep -c 'suite' "$GITHUB_STEP_SUMMARY")" -eq 1 ]]

# A side-effect-capable command before launch makes full-flow replay unsafe.
printf '%s\n' \
  '16:39:00.482 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Run ../scripts/send_inbox_message.js RUNNING' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
set +e
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
# Failures outside the recovery path stay unannounced.
if grep -Fq '::warning::' "$RECOVERY_OUTPUT"; then
  echo "expected no recovery warning when the retry path is not taken" >&2
  exit 1
fi
[[ "$(grep -c 'suite' "$GITHUB_STEP_SUMMARY")" -eq 1 ]]

# A transport failure on any later launch must not replay a flow whose earlier
# launch may already have produced SDK and backend side effects.
printf '%s\n' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" COMPLETED' \
  '16:40:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:40:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:40:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
set +e
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
# Failures outside the recovery path stay unannounced.
if grep -Fq '::warning::' "$RECOVERY_OUTPUT"; then
  echo "expected no recovery warning when the retry path is not taken" >&2
  exit 1
fi
[[ "$(grep -c 'suite' "$GITHUB_STEP_SUMMARY")" -eq 1 ]]

# A device that never reconnects returns the original Maestro result and does
# not invoke the retry command.
printf '%s\n' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
ADB_STATE="offline"
ADB_BOOTED="0"
ANDROID_DEVICE_RECONNECT_TIMEOUT_SECONDS=1
SUITE="geofence"
set +e
run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
unset ANDROID_DEVICE_RECONNECT_TIMEOUT_SECONDS
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
# The drop is still announced when the device never comes back.
grep -Eq '^::warning::Android device went offline .* suite geofence;' \
  "$RECOVERY_OUTPUT"
[[ "$(grep -c 'suite geofence' "$GITHUB_STEP_SUMMARY")" -eq 1 ]]

# A device that reconnects but cannot be rebooted, or never goes down after the
# reboot command, keeps the original result: a retry on a device in an unknown
# state would only add a second failure.
printf '%s\n' \
  '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
  '16:39:01.644 [ERROR] maestro.orchestra.Orchestra.executeCommands: [Command execution] CommandFailed: device offline' \
  '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" FAILED' \
  >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
ADB_STATE="device"
ADB_BOOTED="1"
ANDROID_DEVICE_DOWN_TIMEOUT_SECONDS=1
for restart_failure in ADB_REBOOT_FAILS ADB_REBOOT_NEVER_GOES_DOWN; do
  rm -f "$TEST_DIR/adb-offline-polls"
  : >"$ADB_LOG"
  ANDROID_RETRY_CALLS=0
  printf -v "$restart_failure" '%s' 1
  set +e
  # The wait for the device to go down runs against $SECONDS, so shorten it.
  run_android_transport_recovery_once \
    7 "$TRANSPORT_ARTIFACTS" "emulator-5554" android_retry_command \
    >"$RECOVERY_OUTPUT"
  android_recovery_result=$?
  set -e
  printf -v "$restart_failure" '%s' 0
  [[ "$android_recovery_result" -eq 7 ]]
  [[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
  grep -Fq 'after failed restart' \
    "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"
done

unset ANDROID_DEVICE_DOWN_TIMEOUT_SECONDS
# A driver or ADB drop after the first launch is retried while the SDK has not
# yet identified this run's customer (the Maestro driver dying mid-login).
rm -f "$TEST_DIR/adb-offline-polls"
ADB_STATE="device"
ADB_BOOTED="1"
SUITE="geofence"
PRE_IDENTIFY_EMAIL="maestro+e2e-abc123@cio.test"
write_pre_identify_fixture() {
  printf '%s\n' \
    '16:39:00.482 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Run ../scripts/setup_run.js RUNNING' \
    '16:39:01.400 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Launch app "app" RUNNING' \
    '16:39:01.679 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandFinished: Launch app "app" COMPLETED' \
    '16:39:05.100 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Run ../scripts/wait.js RUNNING' \
    '16:39:08.200 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Input text Maestro Geofence Tester RUNNING' \
    'maestro.android.DeviceServerDiedException: Device server died during '"'"'viewHierarchy'"'"' on emulator-5554' \
    >"$TRANSPORT_ARTIFACTS/debug/maestro.log"
  printf '{"kind": "setup", "run_id": "abc123", "email": "%s", "path": "/setup"}\n' \
    "$PRE_IDENTIFY_EMAIL" >"$TRANSPORT_ARTIFACTS/sink.jsonl"
  printf '%s\n' 'screen LoginActivity' >"$TRANSPORT_ARTIFACTS/device-live.log"
  : >"$TRANSPORT_ARTIFACTS/run.log"
}
run_pre_identify_recovery() {
  ANDROID_RETRY_CALLS=0
  ANDROID_RETRY_RESULT=0
  set +e
  run_android_transport_recovery_once \
    7 "$TRANSPORT_ARTIFACTS" "${1:-emulator-5554}" android_retry_command \
    >"$RECOVERY_OUTPUT"
  android_recovery_result=$?
  set -e
}

write_pre_identify_fixture
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 0 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]
grep -Eq '^::warning::Android device went offline .* suite geofence;' \
  "$RECOVERY_OUTPUT"

# Once the run's customer shows up in the SDK log the app is logged in, so the
# original failure stands.
write_pre_identify_fixture
printf '%s\n' "identify userId=$PRE_IDENTIFY_EMAIL" \
  >>"$TRANSPORT_ARTIFACTS/device-live.log"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]

# A script other than setup_run.js and wait.js may have mutated the backend.
write_pre_identify_fixture
printf '%s\n' \
  '16:39:06.000 [ INFO] maestro.cli.runner.CliConsoleListener.onCommandStart: Run ../scripts/send_inbox_message.js RUNNING' \
  >>"$TRANSPORT_ARTIFACTS/debug/maestro.log"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]

# Without the run's email or the live SDK log there is no proof that nothing was
# identified, so nothing is retried.
write_pre_identify_fixture
rm "$TRANSPORT_ARTIFACTS/sink.jsonl"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
write_pre_identify_fixture
rm "$TRANSPORT_ARTIFACTS/device-live.log"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]

# A failure that is not a transport drop is never retried.
write_pre_identify_fixture
sed -i.bak 's/DeviceServerDiedException/AssertionError/' \
  "$TRANSPORT_ARTIFACTS/debug/maestro.log"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]

# A drop the retry does not cover (here: after the customer was identified)
# keeps its result but still records the transport state beside the final
# attempt, including Maestro's "device ... not found" wording.
FAKE_ADB_LOG_DIR="$TEST_DIR/adb-tmp"
mkdir -p "$FAKE_ADB_LOG_DIR"
printf '%s\n' 'emulator-5554: connection terminated: read failed' \
  >"$FAKE_ADB_LOG_DIR/adb.$(id -u).log"
write_pre_identify_fixture
printf '%s\n' "identify userId=$PRE_IDENTIFY_EMAIL" \
  >>"$TRANSPORT_ARTIFACTS/device-live.log"
sed -i.bak "s/DeviceServerDiedException.*/Command failed (host:transport:emulator-5554): device 'emulator-5554' not found/" \
  "$TRANSPORT_ARTIFACTS/debug/maestro.log"
rm -rf "$TRANSPORT_ARTIFACTS/device-transport-drop"
TMPDIR="$FAKE_ADB_LOG_DIR" run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 0 ]]
DROP_STATE="$TRANSPORT_ARTIFACTS/device-transport-drop/adb-state.txt"
grep -Fq '== at failure, not retried' "$DROP_STATE"
grep -Fq '12.34 10.00' "$DROP_STATE"
grep -Eq '321 +1 06:30 +05:12 adbd' "$DROP_STATE"
if grep -Eq 'screenrecord|surfaceflinger' "$DROP_STATE"; then
  echo "expected only adbd from the device process list" >&2
  exit 1
fi
# logcat's -t counts before -s filters, so the adbd lines are tailed after it.
grep -Fxq 'adbd log line 250' "$DROP_STATE"
grep -Fxq 'adbd log line 51' "$DROP_STATE"
! grep -Fxq 'adbd log line 50' "$DROP_STATE" || exit 1
grep -Fq 'crash buffer line' "$DROP_STATE"
grep -Fq 'connection terminated: read failed' \
  "$TRANSPORT_ARTIFACTS/device-transport-drop/adb-server.log"

# "Element not found" is an ordinary Maestro warning, not a transport drop, and
# a failure without a drop records nothing.
write_pre_identify_fixture
sed -i.bak "s/DeviceServerDiedException.*/CommandWarned: Element not found: Text matching regex: Continue/" \
  "$TRANSPORT_ARTIFACTS/debug/maestro.log"
rm -rf "$TRANSPORT_ARTIFACTS/device-transport-drop"
run_pre_identify_recovery
[[ "$android_recovery_result" -eq 7 ]]
[[ ! -e "$TRANSPORT_ARTIFACTS/device-transport-drop" ]]

# A retry that drops again records the state at the retry failure too. Its copy
# of the host ADB server log holds only what the log gained during the retry
# and names the recovery capture that holds the rest, so the two bundles
# together hold the whole log.
RETRY_SERVER_LOG="$TEST_DIR/adb-server-retry.log"
printf '%s\n' 'server started' 'emulator-5554: connection terminated: read failed' \
  >"$RETRY_SERVER_LOG"
ANDROID_ADB_SERVER_LOG_COPIED_PATH=""
ANDROID_ADB_SERVER_LOG_COPIED_INODE=""
ANDROID_ADB_SERVER_LOG_COPIED_OFFSET=""
retry_that_drops_again() {
  printf '%s\n' 'emulator-5554: connection terminated: read failed again' \
    >>"$RETRY_SERVER_LOG"
  android_retry_command
}
write_pre_identify_fixture
rm -rf "$TRANSPORT_ARTIFACTS/device-transport-drop"
ANDROID_RETRY_CALLS=0
ANDROID_RETRY_RESULT=9
set +e
ANDROID_ADB_LOG_PATH="$RETRY_SERVER_LOG" run_android_transport_recovery_once \
  7 "$TRANSPORT_ARTIFACTS" "emulator-5554" retry_that_drops_again \
  >"$RECOVERY_OUTPUT"
android_recovery_result=$?
set -e
ANDROID_RETRY_RESULT=0
[[ "$android_recovery_result" -eq 9 ]]
grep -Fq '== at retry failure' "$TRANSPORT_ARTIFACTS/device-transport-drop/adb-state.txt"
RECOVERY_SERVER_COPY="$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-server.log"
RETRY_DROP_SERVER_COPY="$TRANSPORT_ARTIFACTS/device-transport-drop/adb-server.log"
[[ "$(sed '/^== /d' "$RETRY_DROP_SERVER_COPY")" == \
   'emulator-5554: connection terminated: read failed again' ]]
grep -Fq "== at retry failure (" "$RETRY_DROP_SERVER_COPY"
grep -Fq "(appended since the previous capture, \"after restart\" in device-recovery-attempt-1; earlier part in that capture's adb-server.log)" \
  "$RETRY_DROP_SERVER_COPY"
[[ "$(sed '/^== /d' "$RECOVERY_SERVER_COPY" "$RETRY_DROP_SERVER_COPY")" == \
   "$(cat "$RETRY_SERVER_LOG")" ]]

# A query that hangs on a wedged transport is cut off, the rest of the capture
# still runs, and the capture cannot fail the caller.
rm -rf "$TRANSPORT_ARTIFACTS/device-transport-drop"
ADB_PS_HANGS=1
ANDROID_DIAGNOSTIC_TIMEOUT_SECONDS=2
capture_android_transport_diagnostics "$TRANSPORT_ARTIFACTS" "emulator-5554" "wedged" \
  "$TRANSPORT_ARTIFACTS/device-transport-drop"
unset ADB_PS_HANGS ANDROID_DIAGNOSTIC_TIMEOUT_SECONDS
grep -Fq '(gave up after 2s)' "$DROP_STATE"
grep -Fq 'crash buffer line' "$DROP_STATE"

# The first capture in a run copies the last 2 MiB of the host ADB server log;
# a later one copies only what the log gained since the previous capture.
SERVER_LOG="$TEST_DIR/adb-server-under-test.log"
SERVER_LOG_ARTIFACTS="$TEST_DIR/server-log-artifacts"
mkdir -p "$SERVER_LOG_ARTIFACTS"
server_log_body() {
  sed '/^== /d' "$SERVER_LOG_ARTIFACTS/$1/adb-server.log"
}
# Start this case the way a new run starts, with no earlier capture.
ANDROID_ADB_SERVER_LOG_COPIED_PATH=""
ANDROID_ADB_SERVER_LOG_COPIED_INODE=""
ANDROID_ADB_SERVER_LOG_COPIED_OFFSET=""
printf '%s\n' 'server started' 'emulator-5554: connection terminated: read failed' \
  >"$SERVER_LOG"
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "at failure" "$SERVER_LOG_ARTIFACTS/first"
printf '%s\n' 'emulator-5554: device came back' >>"$SERVER_LOG"
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "after restart" "$SERVER_LOG_ARTIFACTS/second"
[[ "$(server_log_body first)" == \
   $'server started\nemulator-5554: connection terminated: read failed' ]]
grep -Fq '(last 2 MiB)' "$SERVER_LOG_ARTIFACTS/first/adb-server.log"
[[ "$(server_log_body second)" == 'emulator-5554: device came back' ]]
grep -Fq "(appended since the previous capture, \"at failure\" in first; earlier part in that capture's adb-server.log)" \
  "$SERVER_LOG_ARTIFACTS/second/adb-server.log"
# A capture with nothing new copies nothing and runs no zero-byte head, which
# BSD head rejects (stubbed here the way macOS behaves).
head() {
  if [[ "${1:-}" == -c && "${2:-}" == 0 ]]; then
    echo "head: illegal byte count -- 0" >&2
    return 1
  fi
  command head "$@"
}
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "no growth" "$SERVER_LOG_ARTIFACTS/no-growth"
unset -f head
[[ -z "$(server_log_body no-growth)" ]]
grep -Fq '; nothing new)' "$SERVER_LOG_ARTIFACTS/no-growth/adb-server.log"
# The offset lives only in the shell, never in the evidence.
[[ -z "$(find "$SERVER_LOG_ARTIFACTS" -name '.*' -print)" ]]

# The next run starts in a fresh shell and copies the full tail again, even
# into the artifact directory an older run left behind.
mkdir -p "$SERVER_LOG_ARTIFACTS/next-run"
bash -c 'source "$1"; pgrep() { return 1; }
  ANDROID_ADB_LOG_PATH="$2" copy_android_adb_server_log "$3" "next run"' _ \
  "$ROOT/scripts/android_device.sh" "$SERVER_LOG" "$SERVER_LOG_ARTIFACTS/next-run"
[[ "$(server_log_body next-run)" == "$(cat "$SERVER_LOG")" ]]
grep -Fq '(last 2 MiB)' "$SERVER_LOG_ARTIFACTS/next-run/adb-server.log"

# adb appends to its log, so it only shrinks when the file is deleted and
# recreated (a tmp cleanup or a reboot); a log that shrank is copied whole
# again, as is a log at a different path.
rm -f "$SERVER_LOG"
printf '%s\n' 'new server' >"$SERVER_LOG"
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "recreated" "$SERVER_LOG_ARTIFACTS/recreated"
[[ "$(server_log_body recreated)" == 'new server' ]]
# A log deleted and recreated, then grown past the old offset, does not shrink;
# its inode tells it apart, and it is copied whole. The new file is written
# while the old one still exists, so the filesystem cannot hand it the old
# inode number.
printf '%s\n' 'newer server line one' 'newer server line two' >"$SERVER_LOG.new"
old_server_log_inode=$(ls -di "$SERVER_LOG" | awk '{ print $1 }')
mv -f "$SERVER_LOG.new" "$SERVER_LOG"
[[ "$(ls -di "$SERVER_LOG" | awk '{ print $1 }')" != "$old_server_log_inode" ]]
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "regrown" "$SERVER_LOG_ARTIFACTS/regrown"
[[ "$(server_log_body regrown)" == $'newer server line one\nnewer server line two' ]]
grep -Fq '(last 2 MiB)' "$SERVER_LOG_ARTIFACTS/regrown/adb-server.log"
# Where ls gives no inode, the path and size checks decide alone, as before.
ls() { return 1; }
printf '%s\n' 'newer server line three' >>"$SERVER_LOG"
ANDROID_ADB_LOG_PATH="$SERVER_LOG" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "no inode" "$SERVER_LOG_ARTIFACTS/no-inode"
unset -f ls
[[ "$(server_log_body no-inode)" == 'newer server line three' ]]
# A symlinked log is told apart by its target's inode: a target replaced and
# grown past the old offset is copied whole.
ln -s "$SERVER_LOG" "$SERVER_LOG.link"
ANDROID_ADB_LOG_PATH="$SERVER_LOG.link" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "link" "$SERVER_LOG_ARTIFACTS/link"
printf '%s\n' 'linked server line one' 'linked server line two' 'linked server line three' \
  'linked server line four' >"$SERVER_LOG.new"
mv -f "$SERVER_LOG.new" "$SERVER_LOG"
ANDROID_ADB_LOG_PATH="$SERVER_LOG.link" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "relinked" "$SERVER_LOG_ARTIFACTS/relinked"
[[ "$(server_log_body relinked)" == "$(cat "$SERVER_LOG")" ]]
rm -f "$SERVER_LOG.link"
printf '%s\n' 'other server line one' 'other server line two' >"$SERVER_LOG.moved"
ANDROID_ADB_LOG_PATH="$SERVER_LOG.moved" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "moved" "$SERVER_LOG_ARTIFACTS/moved"
[[ "$(server_log_body moved)" == $'other server line one\nother server line two' ]]

# No copy is longer than 2 MiB, however much the log gained.
head -c 3145728 /dev/zero | tr '\0' 'x' >>"$SERVER_LOG.moved"
ANDROID_ADB_LOG_PATH="$SERVER_LOG.moved" capture_android_transport_diagnostics \
  "$SERVER_LOG_ARTIFACTS" "emulator-5554" "flood" "$SERVER_LOG_ARTIFACTS/flood"
FLOOD_LOG="$SERVER_LOG_ARTIFACTS/flood/adb-server.log"
[[ "$(tail -n +2 "$FLOOD_LOG" | tr -cd x | wc -c | tr -d ' ')" -eq 2097152 ]]
[[ "$(tail -n +2 "$FLOOD_LOG" | wc -c | tr -d ' ')" -eq 2097152 ]]
grep -Fq "bytes $((3145728 - 2097152 + 44))-$((3145728 + 44)) (last 2 MiB)" \
  "$FLOOD_LOG"

# ADB moves onto adbd's TCP listener through the emulator's port redirect.
reset_adb_tcp() {
  rm -f "$TEST_DIR/adb-tcpip" "$TEST_DIR/adb-tcp-connected" "$TEST_DIR/adb-offline-polls" \
    "$TEST_DIR/adb-tcp-registered" "$TEST_DIR/adb-tcp-stale-connects" "$TEST_DIR/adb-redir" \
    "$TEST_DIR/adb-redir-refusals" "$TEST_DIR/adb-tcp-booting" "$TEST_DIR/adb-transport.log" \
    "$TEST_DIR/adb-tcp-online-after" "$TEST_DIR/adb-eth0" "$TEST_DIR/adb-default-data" \
    "$TEST_DIR/adb-isub-hang"
  : >"$ADB_LOG"
  NOTES=""
  ADB_TCP_ANSWERS=1
  ADB_TCP_DEFAULT_LISTENER=0
  ADB_TCP_ALWAYS_STALE=0
  ADB_TCP_BOOT_ID="boot-a"
  ADB_STATE="device"
  ADB_BOOTED="1"
  ADB_ETH0_LATE=0
  ADB_ETH0_IP=1
  ADB_ISUB=1
  ADB_ISUB_SLOT=1
  ADB_ISUB_SIM=LOADED
  ADB_RELOAD_CHOOSES_DEFAULT=1
  ADB_SET_DEFAULT_REFUSED=0
  ADB_ISUB_HANG_AFTER_RELOAD=0
  ADB_BUILD_ID=AE3A.240806.043
  ADB_REBOOT_CLEARS_DEFAULT=0
  ANDROID_DEFAULT_DATA_VERIFIED_BUILDS=AE3A.240806.043
  android_default_data_tried=""
  android_default_data_reopened=""
  unset ANDROID_ADB_SERIAL ANDROID_EMULATOR_SERIAL ANDROID_ADB_TCP_SWITCH E2E_DEVICE_ID
}
# TCP is on by default in CI and headless runs; these tests run as headless.
HEADLESS=1
reset_adb_tcp
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$ANDROID_EMULATOR_SERIAL" == "emulator-5554" ]]
grep -Fxq -- '-s emulator-5554 tcpip 5555' "$ADB_LOG"
grep -Fxq -- '-s emulator-5554 emu redir add tcp:5600:5555' "$ADB_LOG"
grep -Fxq -- 'connect 127.0.0.1:5600' "$ADB_LOG"
grep -Fq 'adb transport: tcp (127.0.0.1:5600' <<<"$NOTES"
grep -Fq 'connected to 127.0.0.1:5600' "$TEST_DIR/adb-transport.log"
grep -Fxq 'boot_id boot-a on both serials' "$TEST_DIR/adb-transport.log"
grep -Eq '^pass 1 \+[0-9]+s: device$' "$TEST_DIR/adb-transport.log"
# A boot whose eth0 is up costs one link dump before the dial, and the guest's
# settings and radio are neither read nor changed.
[[ "$(grep -c ' ip ' "$ADB_LOG")" -eq 1 ]]
[[ "$(grep -nx -- '-s emulator-5554 shell ip -o link' "$ADB_LOG" | cut -d: -f1)" -lt "$(grep -nx 'connect 127.0.0.1:5600' "$ADB_LOG" | cut -d: -f1)" ]]
! grep -Eq ' svc | cmd | settings | dumpsys |logcat -d -b ' "$ADB_LOG" || exit 1
grep -Fxq 'eth0 up' "$TEST_DIR/adb-transport.log"
# Once adbd listens on TCP, a second switch does not restart it again, and the
# emulator's existing redirect is used as it is.
: >"$ADB_LOG"
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
if grep -Fq 'tcpip' "$ADB_LOG"; then
  echo "expected no adbd restart when it already listens on TCP" >&2
  exit 1
fi
[[ "$(grep -Fxc -- '-s emulator-5554 emu redir add tcp:5600:5555' "$ADB_LOG")" -eq 1 ]]
grep -Fq 'host port already active' "$TEST_DIR/adb-transport.log"

# The first connect can leave the TCP serial registered but offline, after
# which `adb connect` only says "already connected". The switch logs the
# state on every pass, then disconnects the stale serial and dials again; the
# redirect, added once, is still there.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 1 >"$TEST_DIR/adb-tcp-stale-connects"
ANDROID_ADB_TCP_RECONNECT_SECONDS=0
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_RECONNECT_SECONDS
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 2 ]]
[[ "$(grep -Fxc 'disconnect 127.0.0.1:5600' "$ADB_LOG")" -eq 2 ]]
[[ "$(grep -Fxc -- '-s emulator-5554 emu redir add tcp:5600:5555' "$ADB_LOG")" -eq 1 ]]
grep -Eq '^pass 1 \+[0-9]+s: error: device offline$' "$TEST_DIR/adb-transport.log"
grep -Fq 'reconnecting: 127.0.0.1:5600 still not a device' "$TEST_DIR/adb-transport.log"
grep -Fq 'tcp:5600  => 5555' "$TEST_DIR/adb-transport.log"
grep -Eq '^pass 2 \+[0-9]+s: device$' "$TEST_DIR/adb-transport.log"
if grep -Fq 'already connected' "$TEST_DIR/adb-transport.log"; then
  echo "expected a redial, not another connect to the registered serial" >&2
  exit 1
fi
# Before the reconnect interval has passed, a pass leaves the connection alone.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 1 >"$TEST_DIR/adb-tcp-stale-connects"
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
ANDROID_ADB_TCP_RECONNECT_SECONDS=60
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"; printf 'serial=%s\n' "$ANDROID_ADB_SERIAL")
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS ANDROID_ADB_TCP_RECONNECT_SECONDS
grep -Fxq 'serial=emulator-5554' <<<"$TCP_OUTPUT"
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 1 ]]

# A serial that is a device but still booting is waited for, not redialled.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 2 >"$TEST_DIR/adb-tcp-booting"
ANDROID_ADB_TCP_RECONNECT_SECONDS=0
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_RECONNECT_SECONDS
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 1 ]]

# A redirect the console refuses at first is asked for again until it is
# added, then never again. A connect refused for want of it registers nothing,
# so the next pass dials straight away rather than waiting to redial.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 2 >"$TEST_DIR/adb-redir-refusals"
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$(grep -Fxc -- '-s emulator-5554 emu redir add tcp:5600:5555' "$ADB_LOG")" -eq 3 ]]
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 3 ]]
[[ "$(grep -Fxc 'disconnect 127.0.0.1:5600' "$ADB_LOG")" -eq 1 ]]
# Several stale connects in a row are each dropped and redialled.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 3 >"$TEST_DIR/adb-tcp-stale-connects"
ANDROID_ADB_TCP_RECONNECT_SECONDS=0
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_RECONNECT_SECONDS
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 4 ]]
[[ "$(grep -Fc 'reconnecting: 127.0.0.1:5600' "$TEST_DIR/adb-transport.log")" -eq 3 ]]

# Each 2 s sleep between passes moves the clock on 6 s, so the default 12 s
# reconnect interval is due on the third pass.
sleep() { SECONDS=$((SECONDS + 6)); }
# A serial left offline by its first connect that comes online by itself,
# answering get-state at the third pass's check, is not redialled: the state is
# asked again right before deciding.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
printf 1 >"$TEST_DIR/adb-tcp-stale-connects"
printf 2 >"$TEST_DIR/adb-tcp-online-after"
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -eq 1 ]]
[[ "$(grep -Fxc 'disconnect 127.0.0.1:5600' "$ADB_LOG")" -eq 1 ]]
grep -Eq '^pass 2 \+[0-9]+s: error: device offline$' "$TEST_DIR/adb-transport.log"
grep -Eq '^pass 3 \+[0-9]+s: device$' "$TEST_DIR/adb-transport.log"
if grep -Fq 'reconnecting:' "$TEST_DIR/adb-transport.log"; then
  echo "expected no redial of a serial that came online before the check" >&2
  exit 1
fi
sleep() { :; }

# A serial that never comes online, redialled on every pass, is still bounded
# by the budget and falls back to the emulator pipe without failing the run.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
ADB_TCP_ALWAYS_STALE=1
ANDROID_ADB_TCP_TIMEOUT_SECONDS=5
ANDROID_ADB_TCP_RECONNECT_SECONDS=0
STARTED_AT=$SECONDS
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"; printf 'status=%s serial=%s\n' "$?" "$ANDROID_ADB_SERIAL")
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS ANDROID_ADB_TCP_RECONNECT_SECONDS
(( SECONDS - STARTED_AT <= 20 ))
grep -Fxq 'status=0 serial=emulator-5554' <<<"$TCP_OUTPUT"
grep -Eq '^::warning::adb transport: emulator pipe \(emulator-5554\); adbd did not answer on 127.0.0.1:5600 within 5s' <<<"$TCP_OUTPUT"
[[ "$(grep -Fxc 'connect 127.0.0.1:5600' "$ADB_LOG")" -gt 1 ]]
awk '/^connect 127/ { c = NR } /^disconnect 127/ { d = NR } END { exit !(d > c) }' "$ADB_LOG"

# A switch that timed out right after boot is tried once more after the build,
# in the same log, and ends on TCP when adbd answers by then.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
ADB_TCP_ALWAYS_STALE=1
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
ANDROID_ADB_TCP_RECONNECT_SECONDS=0
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >/dev/null
[[ "$ANDROID_ADB_SERIAL" == "emulator-5554" && "$ANDROID_ADB_TCP_SWITCH" == timeout ]]
ADB_TCP_ALWAYS_STALE=0
ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS=2
retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS
# The retry's budget is scoped to its own switch.
[[ "$ANDROID_ADB_TCP_TIMEOUT_SECONDS" == 1 ]]
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
[[ "$ANDROID_EMULATOR_SERIAL" == "emulator-5554" ]]
[[ "$ANDROID_ADB_TCP_SWITCH" == tcp-after-retry ]]
# The retry checks eth0 before it dials, as the first switch did.
[[ "$(grep -Fxc 'eth0 up' "$TEST_DIR/adb-transport.log")" -eq 2 ]]
grep -Fq 'adb transport: tcp (127.0.0.1:5600' <<<"$NOTES"
grep -E '^== (switching|retrying)|^boot_id' "$TEST_DIR/adb-transport.log" >"$TEST_DIR/switch-order"
[[ "$(sed -E 's/ \([0-9:]+\)$//' "$TEST_DIR/switch-order" | paste -sd '|' -)" == \
   '== switching emulator-5554 to 127.0.0.1:5600|== retrying the switch, which timed out above|== switching emulator-5554 to 127.0.0.1:5600|boot_id boot-a on both serials' ]]
# The retry's budget leaves an unset ANDROID_ADB_TCP_TIMEOUT_SECONDS unset.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
ADB_TCP_ALWAYS_STALE=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >/dev/null
[[ "$ANDROID_ADB_TCP_SWITCH" == timeout ]]
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
ADB_TCP_ALWAYS_STALE=0
ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS=2
retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS
[[ -z "${ANDROID_ADB_TCP_TIMEOUT_SECONDS+set}" ]]
[[ "$ANDROID_ADB_TCP_SWITCH" == tcp-after-retry ]]
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
# Both attempts timing out keeps the emulator pipe, warns twice and never fails
# the run.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
ADB_TCP_ALWAYS_STALE=1
ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS=2
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
  retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
  printf 'status=%s serial=%s switch=%s\n' "$?" "$ANDROID_ADB_SERIAL" "$ANDROID_ADB_TCP_SWITCH")
unset ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS
grep -Fxq 'status=0 serial=emulator-5554 switch=timeout' <<<"$TCP_OUTPUT"
[[ "$(grep -c '^::warning::adb transport: emulator pipe (emulator-5554); adbd did not answer' <<<"$TCP_OUTPUT")" -eq 2 ]]
# The retry runs on its own budget, not the first switch's.
grep -Fq 'adbd did not answer on 127.0.0.1:5600 within 1s' <<<"$TCP_OUTPUT"
grep -Fq 'adbd did not answer on 127.0.0.1:5600 within 2s' <<<"$TCP_OUTPUT"
[[ "$(grep -c '^== switching ' "$TEST_DIR/adb-transport.log")" -eq 2 ]]
grep -q '^== retrying the switch' "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS ANDROID_ADB_TCP_RECONNECT_SECONDS
# An invalid retry budget is named in the warning, and the switch is not
# retried and still reads as timed out.
for bad_budget in soon 0; do
  reset_adb_tcp
  ADB_TCP_DEFAULT_LISTENER=1
  ADB_TCP_ALWAYS_STALE=1
  ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
  ANDROID_ADB_TCP_RECONNECT_SECONDS=0
  use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >/dev/null
  : >"$ADB_LOG"
  ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS=$bad_budget
  TCP_OUTPUT=$(retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
    printf 'serial=%s switch=%s\n' "$ANDROID_ADB_SERIAL" "$ANDROID_ADB_TCP_SWITCH")
  unset ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS ANDROID_ADB_TCP_TIMEOUT_SECONDS ANDROID_ADB_TCP_RECONNECT_SECONDS
  grep -Fxq 'serial=emulator-5554 switch=timeout' <<<"$TCP_OUTPUT"
  grep -Eq '^::warning::adb transport: emulator pipe \(emulator-5554\); invalid ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS, switch not retried$' <<<"$TCP_OUTPUT"
  ! grep -Fq 'invalid ANDROID_ADB_TCP_PORT' <<<"$TCP_OUTPUT" || exit 1
  ! grep -q '^== retrying the switch' "$TEST_DIR/adb-transport.log" || exit 1
  [[ ! -s "$ADB_LOG" ]]
done
# The run summary names the transport each attempt ran on.
[[ "$(android_adb_transport_label emulator-5554 timeout)" == "emulator pipe" ]]
[[ "$(android_adb_transport_label 127.0.0.1:5600 tcp)" == "tcp" ]]
[[ "$(android_adb_transport_label 127.0.0.1:5600 tcp-after-retry)" == "tcp after retry" ]]
[[ "$(android_adb_transport_label 127.0.0.1:5600)" == "tcp" ]]
# A switch that reached TCP, or was never tried, is not tried again.
reset_adb_tcp
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
: >"$ADB_LOG"
retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" && "$ANDROID_ADB_TCP_SWITCH" == tcp ]]
[[ ! -s "$ADB_LOG" ]]
reset_adb_tcp
ANDROID_ADB_TCP_PORT=off
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log"
unset ANDROID_ADB_TCP_PORT
[[ "$ANDROID_ADB_SERIAL" == "emulator-5554" && "$ANDROID_ADB_TCP_SWITCH" == off ]]
[[ ! -s "$ADB_LOG" && ! -e "$TEST_DIR/adb-transport.log" ]]
# An invalid reconnect interval keeps the emulator pipe.
reset_adb_tcp
ANDROID_ADB_TCP_RECONNECT_SECONDS=soon
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554; printf 'serial=%s\n' "$ANDROID_ADB_SERIAL")
unset ANDROID_ADB_TCP_RECONNECT_SECONDS
grep -Fxq 'serial=emulator-5554' <<<"$TCP_OUTPUT"
grep -Fq 'invalid ANDROID_ADB_TCP_PORT' <<<"$TCP_OUTPUT"
# A port in the emulators' own range, or past 65535, keeps the emulator pipe
# and never dials it.
for bad_port in 5554 5555 5585 70000; do
  reset_adb_tcp
  ANDROID_ADB_TCP_PORT=$bad_port
  TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554; printf 'serial=%s\n' "$ANDROID_ADB_SERIAL")
  unset ANDROID_ADB_TCP_PORT
  grep -Fxq 'serial=emulator-5554' <<<"$TCP_OUTPUT"
  grep -Fq 'invalid ANDROID_ADB_TCP_PORT' <<<"$TCP_OUTPUT"
  [[ "$(grep -Fc "connect 127.0.0.1:$bad_port" "$ADB_LOG" 2>/dev/null || true)" == 0 ]]
done

# adbd never answering on TCP keeps the emulator pipe, with a warning, and
# never fails the run.
reset_adb_tcp
ADB_TCP_ANSWERS=0
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"; printf 'serial=%s\n' "$ANDROID_ADB_SERIAL")
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
grep -Fxq 'serial=emulator-5554' <<<"$TCP_OUTPUT"
grep -Eq '^::warning::adb transport: emulator pipe \(emulator-5554\); adbd did not answer on 127.0.0.1:5600' <<<"$TCP_OUTPUT"
awk '/^connect 127/ { c = NR } /^disconnect 127/ { d = NR } END { exit !(d > c) }' "$ADB_LOG"

# The switch can be turned off.
reset_adb_tcp
ANDROID_ADB_TCP_PORT=off
use_android_adb_over_tcp emulator-5554
unset ANDROID_ADB_TCP_PORT
[[ "$ANDROID_ADB_SERIAL" == "emulator-5554" ]]
[[ ! -s "$ADB_LOG" ]]

# Outside CI and headless runs the switch is off unless ANDROID_ADB_TCP_PORT
# asks for it.
reset_adb_tcp
CI="" HEADLESS=0 use_android_adb_over_tcp emulator-5554
[[ "$ANDROID_ADB_SERIAL" == "emulator-5554" ]]
[[ ! -s "$ADB_LOG" ]]
grep -Fq 'TCP is the default only in CI or --headless' <<<"$NOTES"
reset_adb_tcp
CI=true HEADLESS=0 use_android_adb_over_tcp emulator-5554
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
reset_adb_tcp
CI="" HEADLESS=0 ANDROID_ADB_TCP_PORT=5600 use_android_adb_over_tcp emulator-5554
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]

# When adbd already listens on TCP by default, no `adb tcpip` restarts it.
reset_adb_tcp
ADB_TCP_DEFAULT_LISTENER=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
if grep -Fq 'tcpip' "$ADB_LOG"; then
  echo "expected no adb tcpip when adbd already listens on tcp:5555" >&2
  exit 1
fi
grep -Fq 'adbd already listens on tcp:5555' "$TEST_DIR/adb-transport.log"

# Something else answering on the port (another emulator's redirect, a stale
# one) is never used: its boot_id differs from the emulator's.
reset_adb_tcp
ADB_TCP_BOOT_ID="boot-b"
TCP_OUTPUT=$(use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"; printf 'serial=%s\n' "$ANDROID_ADB_SERIAL")
grep -Fxq 'serial=emulator-5554' <<<"$TCP_OUTPUT"
grep -Fq '::warning::adb transport: emulator pipe (emulator-5554); 127.0.0.1:5600 is another device (boot_id boot-b, not boot-a)' <<<"$TCP_OUTPUT"
[[ "$(tail -n 1 "$ADB_LOG")" == "disconnect 127.0.0.1:5600" ]]

# Evidence goes over TCP while it answers, and through the emulator serial once
# TCP has dropped.
reset_adb_tcp
use_android_adb_over_tcp emulator-5554
[[ "$(android_evidence_serial 127.0.0.1:5600 emulator-5554)" == "127.0.0.1:5600" ]]
rm -f "$TEST_DIR/adb-tcp-connected"
[[ "$(android_evidence_serial 127.0.0.1:5600 emulator-5554)" == "emulator-5554" ]]
[[ "$(android_evidence_serial emulator-5554 emulator-5554)" == "emulator-5554" ]]
[[ "$(android_evidence_serial emulator-5554 "")" == "emulator-5554" ]]

# A command that hangs is cut off at its deadline (at least 2 seconds).
STARTED_AT=$SECONDS
set +e
android_run_until $((SECONDS + 1)) /bin/sleep 30
RUN_UNTIL_RESULT=$?
set -e
[[ "$RUN_UNTIL_RESULT" -eq 124 ]]
(( SECONDS - STARTED_AT <= 5 ))
android_run_until $((SECONDS + 5)) true
[[ "$(android_run_until $((SECONDS + 5)) printf ok)" == ok ]]
set +e
android_run_until $((SECONDS + 5)) false
RUN_UNTIL_RESULT=$?
set -e
[[ "$RUN_UNTIL_RESULT" -eq 1 ]]

# A drop on TCP reboots through the emulator, whose transport survives the
# reboot, then moves the retry back onto TCP, since the reboot ended adbd's
# TCP listener.
reset_adb_tcp
use_android_adb_over_tcp emulator-5554
: >"$ADB_LOG"
write_pre_identify_fixture
run_pre_identify_recovery 127.0.0.1:5600
[[ "$android_recovery_result" -eq 0 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]
grep -Fxq -- '-s emulator-5554 reboot' "$ADB_LOG"
[[ "$(grep -Fxc -- '-s emulator-5554 tcpip 5555' "$ADB_LOG")" -eq 1 ]]
[[ "$E2E_DEVICE_ID" == "127.0.0.1:5600" && "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
grep -Fq '== after restart' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"
grep -Fq 'switching emulator-5554 to 127.0.0.1:5600' "$TRANSPORT_ARTIFACTS/adb-transport.log"
# The guest is asked through the emulator serial, and the TCP serial's own
# state is recorded beside it.
grep -Fxq -- '-- get-state 127.0.0.1:5600' \
  "$TRANSPORT_ARTIFACTS/device-recovery-attempt-1/adb-state.txt"
grep -Fxq -- '-s emulator-5554 shell cat /proc/uptime' "$ADB_LOG"
if grep -Fq -- '-s 127.0.0.1:5600 shell cat /proc/uptime' "$ADB_LOG"; then
  echo "expected guest diagnostics through the emulator serial" >&2
  exit 1
fi

# A drop that leaves the TCP serial missing ("not found") is retried too.
reset_adb_tcp
use_android_adb_over_tcp emulator-5554
write_pre_identify_fixture
sed -i.bak \
  "s/maestro.android.DeviceServerDiedException: .*/CommandFailed: device '127.0.0.1:5600' not found/" \
  "$TRANSPORT_ARTIFACTS/debug/maestro.log"
run_pre_identify_recovery 127.0.0.1:5600
[[ "$android_recovery_result" -eq 0 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]

# If TCP does not come back after the reboot, the retry runs on the emulator
# pipe rather than on a serial that no longer answers.
reset_adb_tcp
use_android_adb_over_tcp emulator-5554
ADB_TCP_ANSWERS=0
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
write_pre_identify_fixture
run_pre_identify_recovery 127.0.0.1:5600
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
[[ "$android_recovery_result" -eq 0 ]]
[[ "$ANDROID_RETRY_CALLS" -eq 1 ]]
[[ "$E2E_DEVICE_ID" == "emulator-5554" && "$ANDROID_ADB_SERIAL" == "emulator-5554" ]]
grep -Eq '^::warning::adb transport: emulator pipe' "$RECOVERY_OUTPUT"
unset ANDROID_ADB_SERIAL ANDROID_EMULATOR_SERIAL E2E_DEVICE_ID

# Guest eth0 down at the switch: it is read once and logged, and nothing in the
# guest is changed, captured or waited for before the dial. Each sleep moves
# the clock on 5 s, so a wait would show.
sleep() { SECONDS=$((SECONDS + 5)); }
eth0_calls() { grep -Ec -- "$1" "$ADB_LOG" || true; }
first_line() { grep -n -- "$1" "$2" | head -n 1 | cut -d: -f1; }
capture_headers='^== eth0|^-- (guest data link|ip |settings |emu gsm|dumpsys |logcat )'
# A healthy boot whose data call comes up just after the switch looks still
# gets TCP, for one link dump.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ADB_ETH0_LATE=1
STARTED_AT=$SECONDS
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" && "$ANDROID_ADB_TCP_SWITCH" == tcp ]]
# No sleep ran (each adds 5 s here).
(( SECONDS - STARTED_AT < 5 ))
[[ "$(eth0_calls ' shell ip ')" -eq 1 ]]
grep -Fxq 'eth0 down' "$TEST_DIR/adb-transport.log"
! grep -Eq ' svc | cmd | settings | dumpsys |logcat -d -b | emu gsm ' "$ADB_LOG" || exit 1
! grep -Eq "$capture_headers" "$TEST_DIR/adb-transport.log" || exit 1
# A link that never comes up ends on the emulator pipe within the dial budget
# (nothing waits for eth0), without failing the run, and leaves the guest's
# network and radio state in the log once, at the fallback.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
STARTED_AT=$SECONDS
# In this shell, not $(...), so errexit would stop the test on any failure.
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
[[ "$ANDROID_ADB_SERIAL" == emulator-5554 && "$ANDROID_ADB_TCP_SWITCH" == timeout ]]
[[ "$(grep -Ec '^::warning::' "$TEST_DIR/tcp-output")" -eq 1 ]]
grep -Eq '^::warning::adb transport: emulator pipe' "$TEST_DIR/tcp-output"
# The 1 s budget, overshot by one 5 s sleep here.
(( SECONDS - STARTED_AT <= 10 ))
grep -Fxq 'eth0 down' "$TEST_DIR/adb-transport.log"
[[ "$(grep -Ec '^-- guest data link at fallback \([0-9:]+\)$' "$TEST_DIR/adb-transport.log")" -eq 1 ]]
[[ "$(eth0_calls ' shell ip -o link$')" -eq 2 ]]
[[ "$(eth0_calls 'logcat -d -b radio$')" -eq 1 ]]
! grep -Eq '^== eth0|skipped:' "$TEST_DIR/adb-transport.log" || exit 1
# After the last dial.
awk '/^connect 127/ { c = NR } /^disconnect 127/ { d = NR } END { exit !(d > c) }' "$ADB_LOG"
[[ "$(first_line 'settings get global mobile_data$' "$ADB_LOG")" -gt "$(grep -n '^connect 127' "$ADB_LOG" | tail -n 1 | cut -d: -f1)" ]]
! grep -Eq ' svc |settings put| cmd ' "$ADB_LOG" || exit 1
sed -n '/^-- guest data link at fallback/,$p' "$TEST_DIR/adb-transport.log" >"$TEST_DIR/evidence"
grep -q '^15: eth0: <BROADCAST,MULTICAST> mtu 1500 qdisc noop state DOWN ' "$TEST_DIR/evidence"
grep -Fxq '1: lo    inet 127.0.0.1/8 scope host lo' "$TEST_DIR/evidence"
grep -Fxq -- '-- settings mobile_data / mobile_data_always_on / multi_sim_data_call / airplane_mode_on' "$TEST_DIR/evidence"
[[ "$(sed -n '/^-- settings mobile_data/{n;p;n;p;n;p;n;p;}' "$TEST_DIR/evidence" | tr -d '\r' | paste -sd ' ' -)" == '1 1 1 0' ]]
grep -Fxq 'gsm data state:  home' "$TEST_DIR/evidence"
grep -Fxq '  mDataConnectionState=0' "$TEST_DIR/evidence"
grep -Fxq '  mServiceState=Voice: IN_SERVICE' "$TEST_DIR/evidence"
# The subscriptions: which is the default for data, from the head of the dump,
# with every ICCID redacted.
sed -n '/^-- dumpsys isub/,/^-- logcat radio (network requests/p' "$TEST_DIR/evidence" | tr -d '\r' >"$TEST_DIR/isub"
grep -Fxq 'defaultDataSubId=-1' "$TEST_DIR/isub"
grep -Fxq '  Logical SIM slot 0: subId=1' "$TEST_DIR/isub"
grep -Fxq 'areAllSubscriptionsLoaded=true' "$TEST_DIR/isub"
grep -Fxq '  subId=1 iccId=<redacted> cardString=<redacted> cardId=0 carrierId=1' "$TEST_DIR/isub"
grep -Fxq '  [subId=2 iccId=<redacted>]' "$TEST_DIR/isub"
! grep -Eq 'past the head|8901|history' "$TEST_DIR/isub" || exit 1
# Network requests whole, each with its verdict (shouldApply, applied).
sed -n '/^-- logcat radio (network requests/,/^-- logcat radio and main (PhoneSwitcher/p' "$TEST_DIR/evidence" >"$TEST_DIR/requests"
grep -Eq 'REQUEST id=114, .*RequestorPkg: io\.customer\.android\.sample\.java_layout .*isMetered=true\] shouldApply false$' \
  "$TEST_DIR/requests"
grep -Fxq 'D TelephonyNetworkFactory[0]: onReleaseNetworkFor [NetworkRequest [ REQUEST id=110, [ Transports: CELLULAR ] ]] applied false' \
  "$TEST_DIR/requests"
! grep -Eq 'SETUP_DATA_CALL|PhoneSwitcher:' "$TEST_DIR/requests" || exit 1
# PhoneSwitcher from the radio and the main log.
sed -n '/^-- logcat radio and main (PhoneSwitcher/,/^-- logcat radio (data setup/p' "$TEST_DIR/evidence" >"$TEST_DIR/switcher"
grep -Fxq 'D PhoneSwitcher: evaluating due to SIM_LOADED retry' "$TEST_DIR/switcher"
grep -Fxq 'D PhoneSwitcher: main buffer line' "$TEST_DIR/switcher"
! grep -Eq 'ActivityManager|TelephonyNetworkFactory|DNC-0' "$TEST_DIR/switcher" || exit 1
sed -n '/^-- logcat radio (data setup/,$p' "$TEST_DIR/evidence" >"$TEST_DIR/setup"
grep -Fxq 'D DNC-0   : onAddNetworkRequest: added [NetworkRequest [ BACKGROUND_REQUEST id=2, [ Transports: CELLULAR ] ]]' \
  "$TEST_DIR/setup"
grep -Fxq 'D DNC-0   : Data evaluation: evaluation reason:NEW_REQUEST, Data disallowed reasons: RETRY_SCHEDULED, candidate profile=null' \
  "$TEST_DIR/setup"
grep -Fxq 'D RILJ : [0451]> SETUP_DATA_CALL' "$TEST_DIR/setup"
grep -Fxq 'D DataNetwork-1: setupDataCall: failed' "$TEST_DIR/setup"
grep -Fxq 'D RetryManager: next retry in 60000ms' "$TEST_DIR/setup"
! grep -Eq 'TelephonyNetworkFactory|PhoneSwitcher' "$TEST_DIR/setup" || exit 1
! grep -Eq 'mCallState|SIGNAL_STRENGTH|Poll ServiceState' "$TEST_DIR/evidence" || exit 1
# After the capture, a boot with subscription 1 loaded and no default data
# subscription gets the SIM's carrier config reloaded, and here that chooses
# the default at once, so nothing is set by hand.
grep -Eq '^== default data subscription -1 with subscription 1 loaded; reloading the carrier config \([0-9:]+\)$' \
  "$TEST_DIR/evidence"
grep -Fxq "updateConfigForPhoneId(0, LOADED): Result: Parcel(00000000    '....')" "$TEST_DIR/evidence"
# No sleep ran (each adds 5 s here); the reads themselves can cross a second.
grep -Eq '^default data subscription 1 after the carrier config reload \(\+[0-2]s\)$' "$TEST_DIR/evidence"
[[ "$(first_line 'service call carrier_config 5 i32 0 s16 LOADED$' "$ADB_LOG")" -gt "$(first_line 'logcat -d -b main$' "$ADB_LOG")" ]]
[[ "$(grep -c ' service call ' "$ADB_LOG")" -eq 1 ]]
# The retry after the build and the switch after a recovery reboot each
# capture once more at their own fallback; the select already ran on this boot,
# so they only read the default and say so.
ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS=1
retry_android_adb_over_tcp_after_timeout "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >>"$TEST_DIR/tcp-output"
unset ANDROID_ADB_TCP_RETRY_TIMEOUT_SECONDS ANDROID_ADB_TCP_TIMEOUT_SECONDS
[[ "$(grep -Ec '^-- guest data link at fallback' "$TEST_DIR/adb-transport.log")" -eq 3 ]]
[[ "$(grep -Fxc -- '-- ip -4 -o addr' "$TEST_DIR/adb-transport.log")" -eq 3 ]]
[[ "$(grep -Fxc -- '-- default data selection already tried this run (default 1)' "$TEST_DIR/adb-transport.log")" -eq 2 ]]
! grep -Fq 'nothing to select' "$TEST_DIR/adb-transport.log" || exit 1
[[ "$(grep -c ' service call ' "$ADB_LOG")" -eq 1 ]]
[[ "$(grep -c ' getprop ro\.build\.id$' "$ADB_LOG")" -eq 1 ]]
! grep -Eq '^== eth0' "$TEST_DIR/adb-transport.log" || exit 1
! grep -Eq ' svc |settings put| cmd ' "$ADB_LOG" || exit 1
# A reload that does not choose a default is waited on until
# ANDROID_DEFAULT_DATA_WAIT_SECONDS have passed and no longer: the last sleep is
# cut to the time left (this sleep moves the clock on by its argument and
# records it). Then the loaded subscription is set as the default, once, and
# read back.
reset_adb_tcp
ADB_RELOAD_CHOOSES_DEFAULT=0
ANDROID_DEFAULT_DATA_WAIT_SECONDS=12
sleep() { printf '%s\n' "$1" >>"$TEST_DIR/sleeps"; SECONDS=$((SECONDS + $1)); }
: >"$TEST_DIR/sleeps"
STARTED_AT=$SECONDS
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
# 12 s of sleeps at most, plus up to 2 s the reads themselves take.
(( SECONDS - STARTED_AT <= 14 ))
[[ "$(awk '{ s += $1 } END { print s + 0 }' "$TEST_DIR/sleeps")" -le 12 ]]
! grep -Eqv '^[1-5]$' "$TEST_DIR/sleeps" || exit 1
grep -Eq '^default data subscription -1 after the carrier config reload \(\+1[2-4]s\); setting it to 1$' "$TEST_DIR/select"
grep -Fxq "setDefaultDataSubId(1): Result: Parcel(00000000    '....')" "$TEST_DIR/select"
grep -Fxq 'default data subscription 1 after setDefaultDataSubId' "$TEST_DIR/select"
[[ "$(grep -c ' service call isub ' "$ADB_LOG")" -eq 1 ]]
[[ "$(first_line ' service call isub 31 i32 1$' "$ADB_LOG")" -gt "$(first_line ' service call carrier_config ' "$ADB_LOG")" ]]
# A read that hangs during the wait is cut off at the time left, not after its
# own 10 s, and the default is still set.
reset_adb_tcp
ADB_RELOAD_CHOOSES_DEFAULT=0
ADB_ISUB_HANG_AFTER_RELOAD=1
ANDROID_DEFAULT_DATA_WAIT_SECONDS=3
STARTED_AT=$SECONDS
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
(( SECONDS - STARTED_AT <= 6 ))
grep -Eq '^default data subscription unreadable after the carrier config reload \(\+[34]s\); setting it to 1$' "$TEST_DIR/select"
grep -Fxq 'default data subscription 1 after setDefaultDataSubId' "$TEST_DIR/select"
sleep() { SECONDS=$((SECONDS + 5)); }
# A refused setDefaultDataSubId (the default reads back -1) is logged, and the
# switch still ends on the emulator pipe without failing the run.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ADB_RELOAD_CHOOSES_DEFAULT=0
ADB_SET_DEFAULT_REFUSED=1
ANDROID_DEFAULT_DATA_WAIT_SECONDS=10
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
[[ "$ANDROID_ADB_SERIAL" == emulator-5554 && "$ANDROID_ADB_TCP_SWITCH" == timeout ]]
[[ "$(grep -Ec '^::warning::' "$TEST_DIR/tcp-output")" -eq 1 ]]
grep -Fxq "setDefaultDataSubId(1): Result: Parcel(ffffffff 0000001a 00650053 00750063 '........S.e.c.u')" \
  "$TEST_DIR/adb-transport.log"
grep -Fxq 'default data subscription -1 after setDefaultDataSubId' "$TEST_DIR/adb-transport.log"
[[ "$(grep -c ' service call isub 31 ' "$ADB_LOG")" -eq 1 ]]
# A reload that never answers is cut off, and the default is still set.
reset_adb_tcp
ADB_HANG_ON='* service call carrier_config *'
ANDROID_DEFAULT_DATA_WAIT_SECONDS=1
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
grep -Fxq 'updateConfigForPhoneId(0, LOADED): no answer' "$TEST_DIR/select"
grep -Fxq 'default data subscription 1 after setDefaultDataSubId' "$TEST_DIR/select"
unset ADB_HANG_ON
ANDROID_DEFAULT_DATA_WAIT_SECONDS=40
# Nothing is reloaded or set when a default is already chosen, when no SIM
# subscription is loaded (a radio that never came on), when the dump cannot be
# read, or on a build whose transaction numbers were not checked (one not in
# ANDROID_DEFAULT_DATA_VERIFIED_BUILDS, a prefix of one, or a build id adb did
# not return or that does not answer), and no such skip counts as a try.
for select_case in \
  'chosen|-- default data subscription 1; nothing to select' \
  'no-sim|-- default data subscription -1 with no SIM subscription loaded (slot 0 subId -, SIM UNKNOWN); nothing to select' \
  'not-loaded|-- default data subscription -1 with no SIM subscription loaded (slot 0 subId 1, SIM READY); nothing to select' \
  'unreadable|-- default data subscription unreadable from dumpsys isub; nothing selected' \
  'other-build|-- default data selection skipped: build AP2A.240905.003 not verified (verified: AE3A.240806.043)' \
  'prefix-build|-- default data selection skipped: build AE3A.240806 not verified (verified: AE3A.240806.043)' \
  'two-builds|-- default data selection skipped: build AE3A.240806.043 AP2A.240905.003 not verified (verified: AE3A.240806.043)' \
  'empty-build|-- default data selection skipped: build unknown not verified (verified: AE3A.240806.043)' \
  'hung-build|-- default data selection skipped: build unknown not verified (verified: AE3A.240806.043)' \
  'none-verified|-- default data selection skipped: build AE3A.240806.043 not verified (verified: none)'; do
  IFS='|' read -r select_name select_want <<<"$select_case"
  reset_adb_tcp
  case "$select_name" in
    chosen) printf '%s\n' 1 >"$TEST_DIR/adb-default-data" ;;
    no-sim) ADB_ISUB_SLOT=''; ADB_ISUB_SIM=UNKNOWN ;;
    not-loaded) ADB_ISUB_SIM=READY ;;
    unreadable) ADB_ISUB=0 ;;
    other-build) ADB_BUILD_ID=AP2A.240905.003 ;;
    prefix-build) ADB_BUILD_ID=AE3A.240806 ;;
    two-builds) ADB_BUILD_ID=$'AE3A.240806.043\r\nAP2A.240905.003' ;;
    empty-build) ADB_BUILD_ID='' ;;
    hung-build) ADB_HANG_ON='* shell getprop ro.build.id' ;;
    none-verified) ANDROID_DEFAULT_DATA_VERIFIED_BUILDS='' ;;
  esac
  select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
  unset ADB_HANG_ON
  [[ "$(<"$TEST_DIR/select")" == "$select_want" ]]
  ! grep -q ' service call ' "$ADB_LOG" || exit 1
  [[ -z "$android_default_data_tried" ]]
done
unset select_case select_name select_want
# A build added to ANDROID_DEFAULT_DATA_VERIFIED_BUILDS selects: the list, not
# one hard-coded build, decides.
reset_adb_tcp
ADB_BUILD_ID=AP2A.240905.003
ANDROID_DEFAULT_DATA_VERIFIED_BUILDS='AE3A.240806.043 AP2A.240905.003'
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
grep -Eq '^== default data subscription -1 with subscription 1 loaded; reloading the carrier config ' "$TEST_DIR/select"
[[ "$(grep -c ' service call carrier_config 5 ' "$ADB_LOG")" -eq 1 ]]
# The select runs once per boot. A second fallback on the same boot reads the
# default once and logs it: no build check, no service call and no sleep, even
# when no default came up.
reset_adb_tcp
ADB_RELOAD_CHOOSES_DEFAULT=0
ADB_SET_DEFAULT_REFUSED=1
ANDROID_DEFAULT_DATA_WAIT_SECONDS=3
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
[[ -n "$android_default_data_tried" ]]
[[ "$(grep -c ' service call ' "$ADB_LOG")" -eq 2 ]]
: >"$ADB_LOG"
sleep() { printf '%s\n' "$1" >>"$TEST_DIR/sleeps"; SECONDS=$((SECONDS + $1)); }
: >"$TEST_DIR/sleeps"
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
[[ "$(<"$TEST_DIR/select")" == '-- default data selection already tried this run (default -1)' ]]
[[ ! -s "$TEST_DIR/sleeps" ]]
[[ "$(grep -c . "$ADB_LOG")" -eq 1 ]]
grep -q ' dumpsys isub$' "$ADB_LOG"
! grep -Eq ' service call | getprop ' "$ADB_LOG" || exit 1
# One whose read fails says so.
ADB_ISUB=0
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
[[ "$(<"$TEST_DIR/select")" == '-- default data selection already tried this run (default unreadable)' ]]
[[ ! -s "$TEST_DIR/sleeps" ]]
sleep() { SECONDS=$((SECONDS + 5)); }
ANDROID_DEFAULT_DATA_WAIT_SECONDS=40
# The recovery reboot reopens the select once per run: the fresh boot may come
# up without a default again, and gets one more full select. A second reboot
# (or a fallback after it) does not reopen it, so a run selects at most twice.
reset_adb_tcp
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
[[ "$(grep -c ' service call carrier_config 5 ' "$ADB_LOG")" -eq 1 ]]
android_default_data_after_reboot
rm -f "$TEST_DIR/adb-default-data"
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
grep -Eq '^== default data subscription -1 with subscription 1 loaded; reloading the carrier config ' "$TEST_DIR/select"
[[ "$(grep -c ' service call carrier_config 5 ' "$ADB_LOG")" -eq 2 ]]
android_default_data_after_reboot
rm -f "$TEST_DIR/adb-default-data"
select_android_default_data_subscription emulator-5554 >"$TEST_DIR/select" 2>&1
[[ "$(<"$TEST_DIR/select")" == '-- default data selection already tried this run (default -1)' ]]
[[ "$(grep -c ' service call ' "$ADB_LOG")" -eq 2 ]]
# A reboot before any select ran leaves nothing to reopen and spends no reopen:
# the first select, and one more after a later reboot, still run.
reset_adb_tcp
android_default_data_after_reboot
[[ -z "$android_default_data_tried" && -z "$android_default_data_reopened" ]]
# Through the recovery: the first switch falls back and selects, the retry is on
# TCP when the drop comes, and the reboot comes back with no default. The
# switch after it falls back again and selects once more; a second recovery
# reboot in the same run only reads the default.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ADB_TCP_ANSWERS=0
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
[[ "$(grep -c ' service call carrier_config 5 ' "$ADB_LOG")" -eq 1 ]]
ANDROID_EMULATOR_SERIAL=emulator-5554
ADB_REBOOT_CLEARS_DEFAULT=1
: >"$TRANSPORT_ARTIFACTS/adb-transport.log"
write_pre_identify_fixture
run_pre_identify_recovery 127.0.0.1:5600
[[ "$android_recovery_result" -eq 0 && "$ANDROID_RETRY_CALLS" -eq 1 ]]
[[ "$(grep -Fxc -- '-s emulator-5554 reboot' "$ADB_LOG")" -eq 1 ]]
[[ "$(grep -c ' service call carrier_config 5 ' "$ADB_LOG")" -eq 2 ]]
grep -Eq '^== default data subscription -1 with subscription 1 loaded; reloading the carrier config ' \
  "$TRANSPORT_ARTIFACTS/adb-transport.log"
ANDROID_EMULATOR_SERIAL=emulator-5554
: >"$TRANSPORT_ARTIFACTS/adb-transport.log"
write_pre_identify_fixture
run_pre_identify_recovery 127.0.0.1:5600
[[ "$android_recovery_result" -eq 0 && "$ANDROID_RETRY_CALLS" -eq 1 ]]
[[ "$(grep -Fxc -- '-s emulator-5554 reboot' "$ADB_LOG")" -eq 2 ]]
[[ "$(grep -c ' service call ' "$ADB_LOG")" -eq 2 ]]
grep -Fxq -- '-- default data selection already tried this run (default -1)' \
  "$TRANSPORT_ARTIFACTS/adb-transport.log"
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS ANDROID_ADB_SERIAL ANDROID_EMULATOR_SERIAL E2E_DEVICE_ID
# A capture whose queries fail still ends and returns 0; what failed is logged.
reset_adb_tcp
ADB_ISUB=0
capture_android_data_link_evidence emulator-5554 >"$TEST_DIR/evidence" 2>&1
grep -Fxq "Can't find service: isub" "$TEST_DIR/evidence"
grep -Fxq 'D RILJ : [0451]> SETUP_DATA_CALL' "$TEST_DIR/evidence"
! grep -q 'skipped:' "$TEST_DIR/evidence" || exit 1
# The capture has one deadline. A query that hangs is cut off at the time left
# and stops the capture: the queries after it are skipped and named in one
# line, and the capture ends within the deadline (plus the 2 s floor).
reset_adb_tcp
ANDROID_DATA_LINK_CAPTURE_SECONDS=3
ADB_HANG_ON='* emu gsm status'
STARTED_AT=$SECONDS
capture_android_data_link_evidence emulator-5554 >"$TEST_DIR/evidence" 2>&1
(( SECONDS - STARTED_AT <= 5 ))
grep -Eq '^-- emu gsm status timed out after [23]s, capture stopped; skipped: dumpsys telephony\.registry, dumpsys isub, logcat radio, logcat main$' \
  "$TEST_DIR/evidence"
grep -Fxq -- '-- ip -4 -o addr' "$TEST_DIR/evidence"
grep -Eq '^\(gave up after [23]s\)$' "$TEST_DIR/evidence"
! grep -Eq ' dumpsys |logcat -d -b ' "$ADB_LOG" || exit 1
! grep -q '^-- logcat radio' "$TEST_DIR/evidence" || exit 1
# A capture that runs out of time without a hang skips what is left the same
# way: here the first query alone outlasts a 1 s deadline.
reset_adb_tcp
ANDROID_DATA_LINK_CAPTURE_SECONDS=1
ADB_HANG_ON=''
ADB_SLOW_ON='* shell ip -o link'
capture_android_data_link_evidence emulator-5554 >"$TEST_DIR/evidence" 2>&1
grep -Fxq -- '-- capture deadline reached; skipped: ip -4 -o addr, settings mobile_data, settings mobile_data_always_on, settings multi_sim_data_call, settings airplane_mode_on, emu gsm status, dumpsys telephony.registry, dumpsys isub, logcat radio, logcat main' \
  "$TEST_DIR/evidence"
grep -q '^15: eth0: ' "$TEST_DIR/evidence"
[[ "$(wc -l <"$ADB_LOG" | tr -d ' ')" -eq 1 ]]
ANDROID_DATA_LINK_CAPTURE_SECONDS=30
unset ADB_HANG_ON ADB_SLOW_ON capture_headers
# A capture that stops on a query adb did not answer skips the default data
# subscription too, in one line.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ANDROID_DATA_LINK_CAPTURE_SECONDS=3
ADB_HANG_ON='* emu gsm status'
ANDROID_ADB_TCP_TIMEOUT_SECONDS=1
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
[[ "$ANDROID_ADB_SERIAL" == emulator-5554 && "$ANDROID_ADB_TCP_SWITCH" == timeout ]]
grep -Eq '^-- emu gsm status timed out after [23]s, capture stopped; skipped: ' "$TEST_DIR/adb-transport.log"
[[ "$(grep -Fxc -- '-- adb stopped answering during the capture; default data subscription not checked' "$TEST_DIR/adb-transport.log")" -eq 1 ]]
! grep -Eq ' dumpsys isub| getprop ro\.build| service call ' "$ADB_LOG" || exit 1
! grep -q 'default data subscription [-0-9u]' "$TEST_DIR/adb-transport.log" || exit 1
# A capture that only ran out of time (adb answered, slowly) still selects.
reset_adb_tcp
printf '%s\n' down >"$TEST_DIR/adb-eth0"
ANDROID_DATA_LINK_CAPTURE_SECONDS=1
ADB_HANG_ON=''
ADB_SLOW_ON='* shell ip -o link'
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log" >"$TEST_DIR/tcp-output"
unset ANDROID_ADB_TCP_TIMEOUT_SECONDS
grep -Eq '^-- capture deadline reached; skipped: ' "$TEST_DIR/adb-transport.log"
grep -Eq '^== default data subscription -1 with subscription 1 loaded; reloading the carrier config ' \
  "$TEST_DIR/adb-transport.log"
! grep -q 'adb stopped answering' "$TEST_DIR/adb-transport.log" || exit 1
ANDROID_DATA_LINK_CAPTURE_SECONDS=30
unset ADB_HANG_ON ADB_SLOW_ON
# An eth0 the link dump has no line for is left alone, and what the dump
# returned goes in the log.
reset_adb_tcp
ADB_ETH0_IP=0
use_android_adb_over_tcp emulator-5554 "$TEST_DIR/adb-transport.log"
[[ "$ANDROID_ADB_SERIAL" == "127.0.0.1:5600" ]]
grep -Fxq 'eth0 unknown' "$TEST_DIR/adb-transport.log"
grep -Fxq 'eth0 unreadable from ip -o link: Cannot open netlink socket: Permission denied' "$TEST_DIR/adb-transport.log"
! grep -Eq ' svc | settings | dumpsys |logcat -d -b ' "$ADB_LOG" || exit 1
# The dump's line for the interface decides: UP and LOWER_UP with a state that
# is not DOWN is up; an `@` suffix names the same interface; a longer name does not.
for link_case in \
  'up|eth0|2: eth0@if5: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc mq state UP mode DEFAULT' \
  'down|eth0|2: eth0: <BROADCAST,MULTICAST,UP> mtu 1500 qdisc mq state UNKNOWN mode DEFAULT' \
  'down|eth0|2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc mq state DOWN' \
  'unknown|eth0|3: eth00: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 state UP mode DEFAULT' \
  'up|wlan0|16: wlan0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DORMANT'; do
  IFS='|' read -r link_want link_iface link_line <<<"$link_case"
  reset_adb_tcp
  ADB_LINK_DUMP="1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 state UNKNOWN"$'\r\n'"$link_line"$'\r'
  [[ "$(android_guest_link_state emulator-5554 "$link_iface" 2>/dev/null)" == "$link_want" ]]
  unset ADB_LINK_DUMP
done
sleep() { :; }
unset -f eth0_calls first_line

echo "Android device fallback tests passed"
