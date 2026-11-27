# vpn-proxy: the PIA stack — WireGuard tunnel + sing-box forwarder.
#
# Design invariants (nothing here may ever endanger ssh — see the
# 2026-11-15 incident in git history):
#
#   * The main routing table is NEVER modified. The tunnel runs with
#     Table = off and installs `default dev pia` in table 51820 only,
#     plus a source rule `from <peer_ip> table 51820`. Only the
#     forwarder binds that interface/source, so tunnel-down means the
#     proxy's dials fail closed — while ssh/LAN/DNS are untouched.
#   * Host resolved stays on 1.1.1.1/8.8.8.8 via ens18. The forwarder
#     resolves client hostnames itself through PIA's DNS inside the
#     tunnel (use socks5h); nothing leaks.
#   * WireGuard keys are ephemeral per connection (PIA's own
#     manual-connections pattern): each connect registers a fresh key
#     via the CA-verified addKey API. No long-lived secrets outside sops.
#   * Region pinned to "mexico" (2026-11-16: best Canadian latency in
#     the Polymarket-allowed candidate set). Probe alternatives with
#     `sudo pia-probe <region>...`; re-pin below if the verdict changes.
#
# Ops:
#   edit credentials : pia-secrets-edit          (on this host)
#   probe regions    : sudo pia-probe mexico switzerland ...
#   health           : systemctl status pia-tunnel pia-forwarder
#                      journalctl -u pia-tunnel -u pia-forwarder -f
#   logs of tests    : journalctl -u pia-watchdog.service
{
  flake.modules.nixos.vpn-proxy =
    {
      config,
      pkgs,
      lib,
      ...
    }:

    let
      region = "mexico";
      lanIP = "172.19.134.185";
      listenPort = 1080;

      # PIA's addKey API CA — github.com/pia-foss/manual-connections
      # blob/master/ca.rsa.4096.crt (2026-11-16)
      piaCA = pkgs.writeText "ca.rsa.4096.crt" ''
        -----BEGIN CERTIFICATE-----
        MIIHqzCCBZOgAwIBAgIJAJ0u+vODZJntMA0GCSqGSIb3DQEBDQUAMIHoMQswCQYD
        VQQGEwJVUzELMAkGA1UECBMCQ0ExEzARBgNVBAcTCkxvc0FuZ2VsZXMxIDAeBgNV
        BAoTF1ByaXZhdGUgSW50ZXJuZXQgQWNjZXNzMSAwHgYDVQQLExdQcml2YXRlIElu
        dGVybmV0IEFjY2VzczEgMB4GA1UEAxMXUHJpdmF0ZSBJbnRlcm5ldCBBY2Nlc3Mx
        IDAeBgNVBCkTF1ByaXZhdGUgSW50ZXJuZXQgQWNjZXNzMS8wLQYJKoZIhvcNAQkB
        FiBzZWN1cmVAcHJpdmF0ZWludGVybmV0YWNjZXNzLmNvbTAeFw0xNDA0MTcxNzQw
        MzNaFw0zNDA0MTIxNzQwMzNaMIHoMQswCQYDVQQGEwJVUzELMAkGA1UECBMCQ0Ex
        EzARBgNVBAcTCkxvc0FuZ2VsZXMxIDAeBgNVBAoTF1ByaXZhdGUgSW50ZXJuZXQg
        QWNjZXNzMSAwHgYDVQQLExdQcml2YXRlIEludGVybmV0IEFjY2VzczEgMB4GA1UE
        AxMXUHJpdmF0ZSBJbnRlcm5ldCBBY2Nlc3MxIDAeBgNVBCkTF1ByaXZhdGUgSW50
        ZXJuZXQgQWNjZXNzMS8wLQYJKoZIhvcNAQkBFiBzZWN1cmVAcHJpdmF0ZWludGVy
        bmV0YWNjZXNzLmNvbTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBALVk
        hjumaqBbL8aSgj6xbX1QPTfTd1qHsAZd2B97m8Vw31c/2yQgZNf5qZY0+jOIHULN
        De4R9TIvyBEbvnAg/OkPw8n/+ScgYOeH876VUXzjLDBnDb8DLr/+w9oVsuDeFJ9K
        V2UFM1OYX0SnkHnrYAN2QLF98ESK4NCSU01h5zkcgmQ+qKSfA9Ny0/UpsKPBFqsQ
        25NvjDWFhCpeqCHKUJ4Be27CDbSl7lAkBuHMPHJs8f8xPgAbHRXZOxVCpayZ2SND
        fCwsnGWpWFoMGvdMbygngCn6jA/W1VSFOlRlfLuuGe7QFfDwA0jaLCxuWt/BgZyl
        p7tAzYKR8lnWmtUCPm4+BtjyVDYtDCiGBD9Z4P13RFWvJHw5aapx/5W/CuvVyI7p
        Kwvc2IT+KPxCUhH1XI8ca5RN3C9NoPJJf6qpg4g0rJH3aaWkoMRrYvQ+5PXXYUzj
        tRHImghRGd/ydERYoAZXuGSbPkm9Y/p2X8unLcW+F0xpJD98+ZI+tzSsI99Zs5wi
        jSUGYr9/j18KHFTMQ8n+1jauc5bCCegN27dPeKXNSZ5riXFL2XX6BkY68y58UaNz
        meGMiUL9BOV1iV+PMb7B7PYs7oFLjAhh0EdyvfHkrh/ZV9BEhtFa7yXp8XR0J6vz
        1YV9R6DYJmLjOEbhU8N0gc3tZm4Qz39lIIG6w3FDAgMBAAGjggFUMIIBUDAdBgNV
        HQ4EFgQUrsRtyWJftjpdRM0+925Y6Cl08SUwggEfBgNVHSMEggEWMIIBEoAUrsRt
        yWJftjpdRM0+925Y6Cl08SWhge6kgeswgegxCzAJBgNVBAYTAlVTMQswCQYDVQQI
        EwJDQTETMBEGA1UEBxMKTG9zQW5nZWxlczEgMB4GA1UEChMXUHJpdmF0ZSBJbnRl
        cm5ldCBBY2Nlc3MxIDAeBgNVBAsTF1ByaXZhdGUgSW50ZXJuZXQgQWNjZXNzMSAw
        HgYDVQQDExdQcml2YXRlIEludGVybmV0IEFjY2VzczEgMB4GA1UEKRMXUHJpdmF0
        ZSBJbnRlcm5ldCBBY2Nlc3MxLzAtBgkqhkiG9w0BCQEWIHNlY3VyZUBwcml2YXRl
        aW50ZXJuZXRhY2Nlc3MuY29tggkAnS7684Nkme0wDAYDVR0TBAUwAwEB/zANBgkq
        hkiG9w0BAQ0FAAOCAgEAJsfhsPk3r8kLXLxY+v+vHzbr4ufNtqnL9/1Uuf8NrsCt
        pXAoyZ0YqfbkWx3NHTZ7OE9ZRhdMP/RqHQE1p4N4Sa1nZKhTKasV6KhHDqSCt/dv
        Em89xWm2MVA7nyzQxVlHa9AkcBaemcXEiyT19XdpiXOP4Vhs+J1R5m8zQOxZlV1G
        tF9vsXmJqWZpOVPmZ8f35BCsYPvv4yMewnrtAC8PFEK/bOPeYcKN50bol22QYaZu
        LfpkHfNiFTnfMh8sl/ablPyNY7DUNiP5DRcMdIwmfGQxR5WEQoHL3yPJ42LkB5zs
        6jIm26DGNXfwura/mi105+ENH1CaROtRYwkiHb08U6qLXXJz80mWJkT90nr8Asj3
        5xN2cUppg74nG3YVav/38P48T56hG1NHbYF5uOCske19F6wi9maUoto/3vEr0rnX
        JUp2KODmKdvBI7co245lHBABWikk8VfejQSlCtDBXn644ZMtAdoxKNfR2WTFVEwJ
        iyd1Fzx0yujuiXDROLhISLQDRjVVAvawrAtLZWYK31bY7KlezPlQnl/D9Asxe85l
        8jO5+0LdJ6VyOs/Hd4w52alDW/MFySDZSfQHMTIc30hLBJ8OnCEIvluVQQ2UQvoW
        +no177N9L2Y+M9TcTA62ZyMXShHQGeh20rb4kK8f+iFX8NxtdHVSkxMEFSfDDyQ=
        -----END CERTIFICATE-----
      '';

      binPath = lib.makeBinPath (
        with pkgs;
        [
          curl
          jq
          gawk
          wireguard-tools
          iproute2
          systemd
          sing-box
          coreutils
        ]
      );

      # Decrypts the four PIA secrets LIVE from the sops file (via the host
      # ssh key — same identity sops-nix uses at activation). sops-nix only
      # renders /run/secrets at activation; reading here means an edit via
      # pia-secrets-edit is picked up by the very next generator/watchdog
      # run with no rebuild. Emits shell-assignments; callers eval it.
      piaReadCreds = pkgs.writeShellScriptBin "pia-read-creds" ''
        export PATH="${
          lib.makeBinPath (
            with pkgs;
            [
              coreutils
              sops
              ssh-to-age
            ]
          )
        }:$PATH"
        set -euo pipefail
        [[ $EUID == 0 ]] || { echo "pia-read-creds: must run as root" >&2; exit 1; }
        key=$(mktemp /run/pia-age-key.XXXXXX)
        trap 'rm -f "$key"' EXIT
        ssh-to-age -private-key -i /etc/ssh/ssh_host_ed25519_key -o "$key" 2>/dev/null
        f=/home/lena/nix-config/modules/hosts/vpn-proxy/secrets/pia.yaml
        for k in username password proxy-user proxy-pass; do
          v=$(SOPS_AGE_KEY_FILE="$key" sops -d --extract "[\"pia\"][\"$k\"]" "$f")
          printf '%s=%q\n' "''${k//-/_}" "$v"
        done
      '';

      # Runs as root in ExecStartPre of pia-tunnel: auth -> serverlist ->
      # addKey -> /etc/wireguard/pia.conf. Ephemeral keys, fresh token each
      # time (PIA tokens live 24h; we never cache one).
      piaGenerateConf = pkgs.writeShellScriptBin "pia-generate-conf" ''
            export PATH="${binPath}:$PATH"
            set -euo pipefail

            eval "$(${piaReadCreds}/bin/pia-read-creds)"
            if [[ "$username" == CHANGEME* ]]; then
              echo "pia: credentials are still placeholders — run pia-secrets-edit on this host," >&2
              echo "pia: then: systemctl restart pia-tunnel pia-forwarder (or wait ~2min for the watchdog)" >&2
              exit 75 # temp-fail: systemd retries at RestartSec, no tight loop
            fi

            token=$(curl -fsS --max-time 25 --location --request POST \
              https://www.privateinternetaccess.com/api/client/v2/token \
              --form "username=$username" --form "password=$password" | jq -er .token) \
              || { echo "pia: token fetch failed (bad credentials?)" >&2; exit 1; }

            servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
              https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
              || { echo "pia: serverlist fetch failed" >&2; exit 1; }

            rjson=$(jq -e --arg r "${region}" '.regions[] | select((.name|ascii_downcase) == $r)' <<<"$servers") \
              || { echo "pia: region '${region}' not found in server list" >&2; exit 1; }
            wg_ip=$(jq -r '.servers.wg[0].ip' <<<"$rjson")
            wg_cn=$(jq -r '.servers.wg[0].cn' <<<"$rjson")

            # ephemeral client keypair (PIA's own manual-connections pattern)
            priv=$(wg genkey)
            pub=$(wg pubkey <<<"$priv")

            wgjson=$(curl -fsS -G --max-time 25 \
              --connect-to "$wg_cn::$wg_ip:" --cacert ${piaCA} \
              --data-urlencode "pt=$token" --data-urlencode "pubkey=$pub" \
              "https://$wg_cn:1337/addKey") \
              || { echo "pia: addKey request failed" >&2; exit 1; }
            jq -e '.status == "OK"' <<<"$wgjson" >/dev/null \
              || { echo "pia: addKey rejected: $wgjson" >&2; exit 1; }

            peer_ip=$(jq -r .peer_ip <<<"$wgjson")
            server_key=$(jq -r .server_key <<<"$wgjson")
            server_port=$(jq -r .server_port <<<"$wgjson")

            umask 077
            mkdir -p /etc/wireguard
            dns1=$(jq -r '.dns_servers[0]' <<<"$wgjson")
            cat > /etc/wireguard/pia.env <<EOF
        PEER_IP=$peer_ip
        DNS1=$dns1
        SERVER_CN=$wg_cn
        EOF
            cat > /etc/wireguard/pia.conf <<EOF
        # generated by pia-generate-conf (${region}) at $(date -Is)
        [Interface]
        Address = $peer_ip/32
        PrivateKey = $priv
        MTU = 1380
        Table = off
        PostUp = ip rule del pref 100 2>/dev/null || true; ip rule add pref 100 from $peer_ip table 51820; ip route replace default dev pia table 51820
        PostDown = ip rule del pref 100 2>/dev/null || true; ip route flush table 51820

        [Peer]
        PublicKey = $server_key
        AllowedIPs = 0.0.0.0/0
        Endpoint = $wg_ip:$server_port
        PersistentKeepalive = 25
        EOF
            echo "pia: registered with $wg_cn ($wg_ip) — peer $peer_ip, port $server_port"
      '';

      # Runs as root in ExecStartPre of pia-forwarder: renders the sing-box
      # config from sops proxy creds + the tunnel's peer address, then
      # validates it (sing-box check) before the daemon starts.
      piaForwarderConf = pkgs.writeShellScriptBin "pia-forwarder-conf" ''
            export PATH="${binPath}:$PATH"
            set -euo pipefail

            eval "$(${piaReadCreds}/bin/pia-read-creds)"
            # the tunnel's handed-out identity: peer ip + this server's resolver
            # (PIA's DNS differs per region — e.g. mexico is 10.0.0.243, NOT
            # the 10.0.0.1 you'd assume)
            . /etc/wireguard/pia.env
            [[ -n "''${PEER_IP:-}" && -n "''${DNS1:-}" ]] || { echo "pia-forwarder: /etc/wireguard/pia.env missing — tunnel not up yet" >&2; exit 1; }

            umask 027
            cat > /run/pia-forwarder/config.json <<EOF
        {
          "log": {"level": "info", "timestamp": true},
          "dns": {
            "servers": [
              {"type": "udp", "tag": "pia-dns", "server": "$DNS1", "detour": "pia"}
            ]
          },
          "inbounds": [
            {
              "type": "mixed",
              "tag": "in",
              "listen": "0.0.0.0",
              "listen_port": ${toString listenPort},
              "users": [{"username": "$proxy_user", "password": "$proxy_pass"}]
            }
          ],
          "outbounds": [
            {
              "type": "direct",
              "tag": "pia",
              "bind_interface": "pia",
              "inet4_bind_address": "$PEER_IP"
            }
          ],
          "route": {
            "final": "pia",
            "auto_detect_interface": false,
            "default_domain_resolver": "pia-dns"
          }
        }
        EOF
            chown pia-fwd:pia-fwd /run/pia-forwarder/config.json
            ${pkgs.sing-box}/bin/sing-box check -c /run/pia-forwarder/config.json
      '';

      # Every 2 min: placeholder? -> nothing. Tunnel up but handshake stale
      # (>180s)? -> reconnect. Tunnel up but forwarder down? -> bring it up.
      # This is also what picks the stack up after pia-secrets-edit.
      piaWatchdog = pkgs.writeShellScriptBin "pia-watchdog" ''
        export PATH="${binPath}:$PATH"
        set -u

        [[ $EUID == 0 ]] || exec sudo "$0" "$@"
        eval "$(${piaReadCreds}/bin/pia-read-creds)" || exit 0
        [[ "$username" == CHANGEME* ]] && exit 0

        if ! systemctl is-active --quiet pia-tunnel.service; then
          echo "pia: tunnel not active — starting it"
          systemctl restart pia-tunnel.service
        else
          hs=$(wg show pia latest-handshakes 2>/dev/null | awk '{print $2}')
          now=$(date +%s)
          if [[ -z "''${hs:-}" ]] || (( now - hs > 180 )); then
            echo "pia: handshake stale (''${hs:-none}) — reconnecting"
            systemctl restart pia-tunnel.service
          fi
        fi

        if systemctl is-active --quiet pia-tunnel.service; then
          if ! systemctl is-active --quiet pia-forwarder.service; then
            echo "pia: tunnel up but forwarder down — starting it"
            systemctl restart pia-forwarder.service || true
          fi
        fi
      '';

      # Region prober: for each named region, spin a THROWAWAY tunnel
      # (iface piaprobe, table 51821) + a throwaway sing-box on
      # 127.0.0.1:11080, measure exit IP / RTT / resolver geo / Polymarket
      # status codes, then tear it all down. Touches nothing the live stack
      # uses. Needs sudo (wg). Defaults to the candidate shortlist.
      piaProbe = pkgs.writeShellScriptBin "pia-probe" ''
            export PATH="${binPath}:$PATH"
            set -u

            export PATH="${binPath}:$PATH"
            set -u

            [[ $EUID == 0 ]] || exec sudo "$0" "$@"
            eval "$(${piaReadCreds}/bin/pia-read-creds)" \
              || { echo "pia-probe: cannot read secrets" >&2; exit 1; }
            if [[ "$username" == CHANGEME* ]]; then
              echo "pia-probe: set real credentials first (pia-secrets-edit)" >&2
              exit 1
            fi
            [[ $EUID == 0 ]] || exec sudo "$0" "$@"

            regions=("$@")
            [[ $# -gt 0 ]] || regions=(mexico switzerland brazil japan)

            proxy="socks5h://$proxy_user:$proxy_pass@127.0.0.1:11080"

            token=$(curl -fsS --max-time 25 --location --request POST \
              https://www.privateinternetaccess.com/api/client/v2/token \
              --form "username=$username" --form "password=$password" | jq -er .token) \
              || { echo "pia-probe: token fetch failed" >&2; exit 1; }
            servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
              https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
              || { echo "pia-probe: serverlist fetch failed" >&2; exit 1; }

            for r in "''${regions[@]}"; do
              echo "== $r"
              rjson=$(jq -e --arg r "$r" '.regions[] | select((.name|ascii_downcase) == $r)' <<<"$servers") \
                || { echo "   region not found in server list"; continue; }
              wg_ip=$(jq -r '.servers.wg[0].ip' <<<"$rjson")
              wg_cn=$(jq -r '.servers.wg[0].cn' <<<"$rjson")

              priv=$(wg genkey); pub=$(wg pubkey <<<"$priv")
              wgjson=$(curl -fsS -G --max-time 25 \
                --connect-to "$wg_cn::$wg_ip:" --cacert ${piaCA} \
                --data-urlencode "pt=$token" --data-urlencode "pubkey=$pub" \
                "https://$wg_cn:1337/addKey") || { echo "   addKey request failed"; continue; }
              jq -e '.status == "OK"' <<<"$wgjson" >/dev/null || { echo "   addKey rejected"; continue; }
              peer_ip=$(jq -r .peer_ip <<<"$wgjson")
              server_key=$(jq -r .server_key <<<"$wgjson")
              server_port=$(jq -r .server_port <<<"$wgjson")
              dns=$(jq -r '.dns_servers[0]' <<<"$wgjson")

              umask 077
              cat > /tmp/piaprobe.conf <<EOF
        [Interface]
        Address = $peer_ip/32
        PrivateKey = $priv
        MTU = 1380
        Table = off
        PostUp = ip rule del pref 110 2>/dev/null || true; ip rule add pref 110 from $peer_ip table 51821; ip route replace default dev piaprobe table 51821
        PostDown = ip rule del pref 110 2>/dev/null || true; ip route flush table 51821

        [Peer]
        PublicKey = $server_key
        AllowedIPs = 0.0.0.0/0
        Endpoint = $wg_ip:$server_port
        PersistentKeepalive = 25
        EOF
              wg-quick up /tmp/piaprobe.conf >/dev/null 2>&1 || { echo "   wg-quick up failed"; continue; }

              cat > /tmp/piaprobe-sb.json <<EOF
        {
          "log": {"level": "error"},
          "dns": {"servers": [{"type": "udp", "tag": "d", "server": "$dns", "detour": "t"}]},
          "inbounds": [{"type": "mixed", "listen": "127.0.0.1", "listen_port": 11080, "users": [{"username": "$proxy_user", "password": "$proxy_pass"}]}],
          "outbounds": [{"type": "direct", "tag": "t", "bind_interface": "piaprobe", "inet4_bind_address": "$peer_ip"}],
          "route": {"final": "t", "auto_detect_interface": false, "default_domain_resolver": "d"}
        }
        EOF
              sing-box run -c /tmp/piaprobe-sb.json >/dev/null 2>&1 &
              sbpid=$!
              sleep 2

              exit_ip=$(curl -fsS -m 20 -x "$proxy" https://api.ipify.org 2>/dev/null || echo FAIL)
              if [[ "$exit_ip" == FAIL || -z "$exit_ip" ]]; then
                echo "   exit-ip: FAIL (tunnel or proxy broken)"
              else
                rtt=$(curl -fsS -o /dev/null -m 20 -x "$proxy" -w '%{time_total}' https://api.ipify.org 2>/dev/null || echo "?")
                country=$(curl -fsS -m 10 "http://ip-api.com/json/$exit_ip?fields=countryCode" 2>/dev/null | jq -r .countryCode 2>/dev/null || echo "?")
                echo "   exit-ip: $exit_ip ($country)  rtt: ''${rtt}s"
              fi
              dnsgeo=$(curl -fsSL -m 20 -x "$proxy" https://edns.ip-api.com/json 2>/dev/null | jq -c '{ip:.dns.ip,geo:.dns.geo}' 2>/dev/null || echo "?")
              echo "   resolver(through-proxy): $dnsgeo"
              codes=""
              for h in polymarket.com clob.polymarket.com gamma-api.polymarket.com; do
                code=$(curl -s -o /dev/null -m 15 -x "$proxy" -w '%{http_code}' "https://$h/" 2>/dev/null || echo 000)
                codes="$codes ''${h%%.*}=$code"
              done
              echo "   polymarket:$codes"

              kill "$sbpid" 2>/dev/null
              wait "$sbpid" 2>/dev/null
              wg-quick down /tmp/piaprobe.conf >/dev/null 2>&1
              rm -f /tmp/piaprobe.conf /tmp/piaprobe-sb.json
            done
      '';

      # The user-facing entry point for editing PIA credentials ON this
      # host: converts the host ssh key to an age identity (the same one
      # sops-nix uses at activation), runs $EDITOR on the encrypted file,
      # then restarts the stack.
      piaSecretsEdit = pkgs.writeShellScriptBin "pia-secrets-edit" ''
        set -euo pipefail
        [[ $EUID == 0 ]] || exec sudo "$0" "$@"
        export PATH="${
          lib.makeBinPath (
            with pkgs;
            [
              systemd
              coreutils
            ]
          )
        }:$PATH"
        export EDITOR="''${EDITOR:-${pkgs.helix}/bin/hx}"

        key=$(mktemp /run/pia-age-key.XXXXXX)
        trap 'rm -f "$key"' EXIT
        ${pkgs.ssh-to-age}/bin/ssh-to-age -private-key -i /etc/ssh/ssh_host_ed25519_key -o "$key" 2>/dev/null
        chmod 600 "$key"

        SOPS_AGE_KEY_FILE="$key" ${pkgs.sops}/bin/sops /home/lena/nix-config/modules/hosts/vpn-proxy/secrets/pia.yaml

        echo "pia: secrets updated — restarting the stack"
        systemctl restart pia-tunnel.service pia-forwarder.service 2>/dev/null || true
        echo "pia: check: journalctl -u pia-tunnel -u pia-forwarder -f"
      '';
    in
    {

      environment.systemPackages = with pkgs; [
        sing-box
        wireguard-tools
        piaProbe
        piaSecretsEdit
      ];

      systemd.tmpfiles.rules = [
        "d /etc/wireguard 0700 root root -"
      ];

      users.users.pia-fwd = {
        isSystemUser = true;
        group = "pia-fwd";
        description = "sing-box forwarder (PIA)";
      };
      users.groups.pia-fwd = { };

      systemd.services.pia-tunnel = {
        description = "PIA WireGuard tunnel (${region})";
        documentation = [ "https://github.com/pia-foss/manual-connections" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStartPre = "+${piaGenerateConf}/bin/pia-generate-conf";
          ExecStart = "${pkgs.wireguard-tools}/bin/wg-quick up /etc/wireguard/pia.conf";
          ExecStop = "${pkgs.wireguard-tools}/bin/wg-quick down /etc/wireguard/pia.conf";
          Restart = "on-failure";
          RestartSec = 120;
        };
      };

      systemd.services.pia-forwarder = {
        description = "PIA SOCKS5/HTTP forwarder (sing-box on 0.0.0.0:${toString listenPort} — LAN + tailnet, user-pass auth)";
        after = [ "pia-tunnel.service" ];
        requires = [ "pia-tunnel.service" ];
        partOf = [ "pia-tunnel.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          User = "pia-fwd";
          Group = "pia-fwd";
          ExecStartPre = "+${piaForwarderConf}/bin/pia-forwarder-conf";
          ExecStart = "${pkgs.sing-box}/bin/sing-box run -c /run/pia-forwarder/config.json";
          RuntimeDirectory = "pia-forwarder";
          RuntimeDirectoryMode = "0750";
          Restart = "on-failure";
          RestartSec = 15;
          NoNewPrivileges = true;
          # SO_BINDTODEVICE (bind_interface) needs CAP_NET_RAW — grant it,
          # nothing else, and lift it into ambient for the non-root user.
          CapabilityBoundingSet = [ "CAP_NET_RAW" ];
          AmbientCapabilities = [ "CAP_NET_RAW" ];
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          ProtectKernelTunables = true;
          ProtectControlGroups = true;
          RestrictNamespaces = true;
          LockPersonality = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
            "AF_NETLINK"
          ];
        };
      };

      systemd.services.pia-watchdog = {
        description = "PIA stack watchdog (handshake freshness + stack pickup)";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${piaWatchdog}/bin/pia-watchdog";
        };
      };

      systemd.timers.pia-watchdog = {
        description = "Run the PIA watchdog every 2 minutes";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "4min";
          OnUnitActiveSec = "2min";
          AccuracySec = "30s";
        };
      };
    };
}
