# PIA WireGuard tunnel. Used on marigold and every offsite-poller-<n>. Adapted from the vpn-proxy module (deleted in
# ecdf5ed). Two modes (host.pia.background):
#
#   background = true  (proxy mode; marigold and the pollers): only sockets bound to sourceAddress use PIA, i.e. the
#                      egress exit proxy (egressd.exit, weather repo). The hosts run other things (on marigold: the
#                      trader, bookd, the pollers and egressd), and none of them may ever leave through PIA.
#   background = false (full tunnel): PIA is the host's default route. See "Full-tunnel mode" below.
#
# The design rules (for background = true; full-tunnel mode relaxes rules 1 and 2 only):
#
#   1. PIA never becomes the default route. wg-quick runs with `Table = off`; the tunnel's default route lives only in
#      table 51820, and only ONE policy rule leads there: `from <sourceAddress> lookup 51820` (pref 100). A
#      socket goes through PIA only if it binds sourceAddress. The exit proxy does (EXIT_SOURCE_ADDRESS); nothing else
#      does. The main table is never touched.
#   2. No kill-switch. There are no firewall filter rules. The only netfilter rule is the SNAT on the pia interface
#      (see below). When the tunnel is down, table 51820 still has an `unreachable` default, so sourceAddress traffic
#      fails closed (the exit answers 502) and never falls through to the home route. Everything else carries on.
#   3. DNS is untouched. There's no `DNS =` line, the PIA resolvers that addKey returns are ignored, and
#      resolv.conf/resolved are left alone.
#   4. Tailscale is untouched. Its rules (5210-5270, table 52) are left alone, and the WireGuard endpoint traffic
#      itself goes out through the main table like everything else.
#   5. Keys renew themselves. Every connect fetches a fresh token and registers a fresh ephemeral key (addKey,
#      PIA's manual-connections pattern). pia-watchdog reconnects when the handshake goes stale (the key expired or
#      the server dropped it), and pia-rekey renews it daily anyway.
#
# Why a fixed sourceAddress plus SNAT: PIA hands out a new peer_ip with every key, but EXIT_SOURCE_ADDRESS has to be
# a fixed IP literal. So the interface carries a fixed private address (sourceAddress), and packets leaving pia are
# SNATed to whatever peer_ip the current key got (nft table `ip pia_snat`).
#
# Full-tunnel mode (background = false), on top of the above, while the tunnel is up (wg-quick's own pattern, with
# fixed prefs): `lookup main suppress_prefixlength 0` (pref 98) keeps LAN and other connected routes, then
# `not fwmark 51820 lookup 51820` (pref 99) sends everything else into the tunnel; the WireGuard socket carries fwmark
# 51820, so the endpoint traffic stays on the main table. Connections that came IN on another interface (port
# forwards, LAN) get ct mark 51820, and their replies the same fwmark, so they leave the way they came in. Tailscale
# marks its own traffic and has rules before ours, so it's unaffected. When the tunnel is down the two rules are
# gone and traffic falls back to the home route (no kill-switch); pia-watchdog brings it back.
#
# Credentials: one PIA account for every host, in modules/network/secrets/pia.yaml, encrypted to each PIA host's ssh
# host key (that directory's .sops.yaml). A new offsite-poller needs its key added there plus `sops updatekeys`.
#
# Ops (on the host itself):
#   credentials : pia-secrets-edit                (restarts the tunnel; commit + push, then pull on the other hosts)
#   health      : systemctl status pia-tunnel; sudo wg show pia
#                 journalctl -u pia-tunnel -u pia-watchdog -u pia-rekey
#   check exit  : curl --interface 172.31.255.1 https://ifconfig.me   (PIA's IP; without --interface: the home IP,
#                                                                      or PIA's too with background = false)
#   regions     : sudo pia-probe ca-toronto us-east ...                (throwaway tunnels, the live one is untouched)
{
  flake.modules.nixos.pia =
    {
      config,
      pkgs,
      lib,
      ...
    }:

    let
      cfg = config.host.pia;
      inherit (cfg) sourceAddress secretsFile background;
      regions = cfg.region;
      hostName = config.networking.hostName;
      table = "51820";
      rulePref = "100";
      # full-tunnel mode only (see the header): keep connected routes, then everything unmarked into table 51820
      fullMainPref = "98";
      fullTunnelPref = "99";

      # full-tunnel mode only: connections that came in on another interface reply the way they came in
      fullTunnelNft = lib.optionalString (!background) ''
        chain inbound {
          type filter hook prerouting priority mangle; policy accept;
          iifname != "pia" ct state new ct mark set ${table}
          iifname != "pia" ct mark ${table} meta mark set ${table}
        }
        chain replies {
          type route hook output priority mangle; policy accept;
          ct mark ${table} meta mark set ${table}
        }
      '';
      fullTunnelUp =
        lib.optionalString (!background)
          "; ${ip} rule add pref ${fullMainPref} lookup main suppress_prefixlength 0; ${ip} rule add pref ${fullTunnelPref} not fwmark ${table} lookup ${table}";
      fullTunnelDown =
        lib.optionalString (!background)
          "; ${ip} rule del pref ${fullMainPref} 2>/dev/null; ${ip} rule del pref ${fullTunnelPref} 2>/dev/null; true";

      ip = "${pkgs.iproute2}/bin/ip";
      nft = "${pkgs.nftables}/bin/nft";

      # PIA's addKey API CA: github.com/pia-foss/manual-connections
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
          nftables
          systemd
          coreutils
        ]
      );

      # Decrypts the PIA account LIVE from the sops file in the checkout, using the host ssh key (the same identity
      # sops-nix uses). So an edit made with pia-secrets-edit takes effect on the next connect, with no rebuild.
      # Prints shell assignments; callers eval them.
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
        for k in username password; do
          v=$(SOPS_AGE_KEY_FILE="$key" sops -d --extract "[\"pia\"][\"$k\"]" ${secretsFile})
          printf '%s=%q\n' "$k" "$v"
        done
      '';

      # The policy plumbing that has to exist even while the tunnel is down: the source rule, plus an unreachable
      # default in table 51820. While pia is down, sourceAddress traffic hits `unreachable` and doesn't fall through
      # to the main table (and so to the home IP). Idempotent.
      piaPolicy = pkgs.writeShellScript "pia-policy" ''
        export PATH="${binPath}:$PATH"
        set -eu
        while ip rule del pref ${rulePref} 2>/dev/null; do :; done
        ip rule add pref ${rulePref} from ${sourceAddress} lookup ${table}
        ip route replace unreachable default metric 4096 table ${table}
      '';

      # ExecCondition of pia-tunnel: exit 1 (skip the start) while the credentials are still placeholders.
      piaHasCreds = pkgs.writeShellScript "pia-has-creds" ''
        set -eu
        eval "$(${piaReadCreds}/bin/pia-read-creds)"
        if [[ "$username" == CHANGEME* ]]; then
          echo "pia: credentials are still placeholders: run pia-secrets-edit on ${hostName}" >&2
          exit 1
        fi
      '';

      # Runs as root in ExecStartPre of pia-tunnel: auth, then serverlist, then addKey, then /etc/wireguard/pia.conf
      # plus the SNAT ruleset. Ephemeral keys and a fresh token every time (PIA tokens live 24h; none is cached).
      piaGenerateConf = pkgs.writeShellScriptBin "pia-generate-conf" ''
            export PATH="${binPath}:$PATH"
            set -euo pipefail

            eval "$(${piaReadCreds}/bin/pia-read-creds)"
            if [[ "$username" == CHANGEME* ]]; then
              echo "pia: credentials are still placeholders: run pia-secrets-edit on ${hostName}" >&2
              exit 1 # normally unreachable: ExecCondition (piaHasCreds) skips the start first
            fi

            # leftovers from an unclean stop (crash, kill -9): wg-quick up refuses an existing interface, and stale
            # full-tunnel rules would send the API calls below into a dead tunnel
            ip link del pia 2>/dev/null || true
            while ip rule del pref ${fullMainPref} 2>/dev/null; do :; done
            while ip rule del pref ${fullTunnelPref} 2>/dev/null; do :; done

            token=$(curl -fsS --max-time 25 --location --request POST \
              https://www.privateinternetaccess.com/api/client/v2/token \
              --form-string "username=$username" --form-string "password=$password" | jq -er .token) \
              || { echo "pia: token fetch failed (bad credentials?)" >&2; exit 1; }

            servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
              https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
              || { echo "pia: serverlist fetch failed" >&2; exit 1; }

            # first region (in preference order) that's in the list, online, and accepts our key
            region=""
            for r in ${lib.escapeShellArgs regions}; do
              rjson=$(jq -e --arg r "$r" 'def norm: ascii_downcase | gsub("[ _-]"; ""); [.regions[] | select((.id|norm) == ($r|norm) or (.name|norm) == ($r|norm))][0] // empty' <<<"$servers") \
                || { echo "pia: region '$r' not in the server list, trying the next" >&2; continue; }
              jq -e '.offline != true' <<<"$rjson" >/dev/null \
                || { echo "pia: region '$r' is offline, trying the next" >&2; continue; }
              wg_ip=$(jq -r '.servers.wg[0].ip' <<<"$rjson")
              wg_cn=$(jq -r '.servers.wg[0].cn' <<<"$rjson")

              priv=$(wg genkey)
              pub=$(wg pubkey <<<"$priv")

              wgjson=$(curl -fsS -G --max-time 25 \
                --connect-to "$wg_cn::$wg_ip:" --cacert ${piaCA} \
                --data-urlencode "pt=$token" --data-urlencode "pubkey=$pub" \
                "https://$wg_cn:1337/addKey") \
                || { echo "pia: addKey request to '$r' ($wg_cn) failed, trying the next" >&2; continue; }
              jq -e '.status == "OK"' <<<"$wgjson" >/dev/null \
                || { echo "pia: addKey rejected by '$r': $wgjson" >&2; continue; }
              region=$r
              break
            done
            [[ -n "$region" ]] || { echo "pia: no region of ${toString regions} worked" >&2; exit 1; }

            peer_ip=$(jq -r .peer_ip <<<"$wgjson")
            server_key=$(jq -r .server_key <<<"$wgjson")
            server_port=$(jq -r .server_port <<<"$wgjson")

            umask 077
            mkdir -p /etc/wireguard

            # outgoing on pia: rewrite sourceAddress to this key's peer_ip (the only source PIA's server accepts).
            # The replies are un-NATed by conntrack back to sourceAddress.
            cat > /etc/wireguard/pia-snat.nft <<EOF
        table ip pia_snat
        delete table ip pia_snat
        table ip pia_snat {
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            oifname "pia" snat to $peer_ip
          }
        ${fullTunnelNft}}
        EOF

            # No DNS line (rule 3). Table = off (rule 1): the only routes into the tunnel are table ${table}'s rules.
            cat > /etc/wireguard/pia.conf <<EOF
        # generated by pia-generate-conf ($region, $wg_cn, peer $peer_ip) at $(date -Is)
        [Interface]
        Address = ${sourceAddress}/32
        PrivateKey = $priv
        MTU = 1380
        Table = off
        FwMark = ${table}
        PostUp = ${nft} -f /etc/wireguard/pia-snat.nft; ${ip} route replace default dev pia table ${table}${fullTunnelUp}
        PostDown = ${nft} delete table ip pia_snat 2>/dev/null || true${fullTunnelDown}

        [Peer]
        PublicKey = $server_key
        AllowedIPs = 0.0.0.0/0
        Endpoint = $wg_ip:$server_port
        PersistentKeepalive = 25
        EOF
            echo "pia: $region: registered with $wg_cn ($wg_ip): peer $peer_ip, port $server_port"
      '';

      # Every 2 min: placeholder creds? Do nothing. Tunnel not active, or handshake stale (>180s: the key expired or
      # the server dropped it)? Reconnect, which registers a fresh key.
      piaWatchdog = pkgs.writeShellScriptBin "pia-watchdog" ''
        export PATH="${binPath}:$PATH"
        set -u

        eval "$(${piaReadCreds}/bin/pia-read-creds)" || exit 0
        [[ "$username" == CHANGEME* ]] && exit 0

        if ! systemctl is-active --quiet pia-tunnel.service; then
          echo "pia: tunnel not active, starting it"
          systemctl restart pia-tunnel.service
          exit 0
        fi

        hs=$(wg show pia latest-handshakes 2>/dev/null | awk '{print $2}')
        now=$(date +%s)
        if [[ -z "''${hs:-}" || "$hs" == 0 ]] || (( now - hs > 180 )); then
          echo "pia: handshake stale (''${hs:-none}), reconnecting with a fresh key"
          systemctl restart pia-tunnel.service
        fi
      '';

      # Region prober: for each region, it brings up a THROWAWAY tunnel (iface piaprobe, table 51821, rule pref 90,
      # bound to its own peer_ip), measures exit IP, country and RTT with curl --interface, then tears it all down. The
      # live tunnel isn't touched. Pref 90 is ahead of the full-tunnel rules, and the probe's WireGuard socket carries
      # fwmark 51820, so in full-tunnel mode it doesn't nest inside pia.
      piaProbe = pkgs.writeShellScriptBin "pia-probe" ''
            export PATH="${binPath}:$PATH"
            set -u
            [[ $EUID == 0 ]] || exec sudo "$0" "$@"

            eval "$(${piaReadCreds}/bin/pia-read-creds)" \
              || { echo "pia-probe: cannot read secrets" >&2; exit 1; }
            if [[ "$username" == CHANGEME* ]]; then
              echo "pia-probe: set real credentials first (pia-secrets-edit)" >&2
              exit 1
            fi

            regions=("$@")
            [[ $# -gt 0 ]] || regions=(${lib.escapeShellArgs regions} us-east)

            tmp=$(mktemp -d)
            trap 'wg-quick down "$tmp/piaprobe.conf" >/dev/null 2>&1; rm -rf "$tmp"' EXIT

            token=$(curl -fsS --max-time 25 --location --request POST \
              https://www.privateinternetaccess.com/api/client/v2/token \
              --form-string "username=$username" --form-string "password=$password" | jq -er .token) \
              || { echo "pia-probe: token fetch failed" >&2; exit 1; }
            servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
              https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
              || { echo "pia-probe: serverlist fetch failed" >&2; exit 1; }

            for r in "''${regions[@]}"; do
              echo "== $r"
              rjson=$(jq -e --arg r "$r" 'def norm: ascii_downcase | gsub("[ _-]"; ""); [.regions[] | select((.id|norm) == ($r|norm) or (.name|norm) == ($r|norm))][0] // empty' <<<"$servers") \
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

              umask 077
              cat > "$tmp/piaprobe.conf" <<EOF
        [Interface]
        Address = $peer_ip/32
        PrivateKey = $priv
        MTU = 1380
        Table = off
        FwMark = 51820
        PostUp = ip rule del pref 90 2>/dev/null || true; ip rule add pref 90 from $peer_ip table 51821; ip route replace default dev piaprobe table 51821
        PostDown = ip rule del pref 90 2>/dev/null || true; ip route flush table 51821

        [Peer]
        PublicKey = $server_key
        AllowedIPs = 0.0.0.0/0
        Endpoint = $wg_ip:$server_port
        PersistentKeepalive = 25
        EOF
              wg-quick up "$tmp/piaprobe.conf" >/dev/null 2>&1 || { echo "   wg-quick up failed"; continue; }

              exit_ip=$(curl -fsS -m 20 --interface "$peer_ip" https://api.ipify.org 2>/dev/null || echo FAIL)
              if [[ "$exit_ip" == FAIL || -z "$exit_ip" ]]; then
                echo "   exit-ip: FAIL (tunnel broken)"
              else
                rtt=$(curl -fsS -o /dev/null -m 20 --interface "$peer_ip" -w '%{time_total}' https://api.ipify.org 2>/dev/null || echo "?")
                country=$(curl -fsS -m 10 "http://ip-api.com/json/$exit_ip?fields=countryCode" 2>/dev/null | jq -r .countryCode 2>/dev/null || echo "?")
                echo "   $wg_cn  exit-ip: $exit_ip ($country)  rtt: ''${rtt}s"
              fi

              wg-quick down "$tmp/piaprobe.conf" >/dev/null 2>&1
            done
      '';

      # Edit the PIA credentials ON this host: it converts the host ssh key to its age identity, runs $EDITOR on the
      # encrypted file, then restarts the tunnel.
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

        SOPS_AGE_KEY_FILE="$key" ${pkgs.sops}/bin/sops ${secretsFile}

        echo "pia: secrets updated, restarting the tunnel"
        systemctl restart pia-tunnel.service 2>/dev/null || true
        echo "pia: check: journalctl -u pia-tunnel -f"
      '';
    in
    {
      options.host.pia = {
        background = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Proxy mode: only sockets bound to sourceAddress (the egress exit proxy) go through PIA, and nothing
            else on the host is routed through it. false makes PIA the host's default route (full tunnel).
          '';
        };

        region = lib.mkOption {
          type = with lib.types; coercedTo str lib.singleton (nonEmptyListOf str);
          example = [
            "ca-montreal"
            "ca-toronto"
          ];
          description = ''
            PIA region (server-list id or name, e.g. "ca-toronto"), or a list in preference order: the closest
            first, the rest as fallbacks when one is offline or refuses the key. `sudo pia-probe <region>...`
            measures candidates.
          '';
        };

        sourceAddress = lib.mkOption {
          type = lib.types.str;
          default = "172.31.255.1";
          description = ''
            The fixed address the exit proxy binds (EXIT_SOURCE_ADDRESS); with background = true, only sockets
            bound to it use the tunnel.
            It's outside 10/8 (PIA's peer and DNS addresses, and the home LAN), 100.64/10 (tailscale) and
            192.168.193/24 (zerotier). It never leaves the box: it's SNATed to peer_ip on the way out.
          '';
        };

        secretsFile = lib.mkOption {
          type = lib.types.str;
          default = "/home/lena/nix-config/modules/network/secrets/pia.yaml";
          description = ''
            The sops file with pia.username / pia.password, as a path in the live checkout (not the store), so
            an edit takes effect on the next connect without a rebuild.
          '';
        };
      };

      config = {
        environment.systemPackages = [
          pkgs.wireguard-tools
          piaProbe
          piaSecretsEdit
        ];

        # the tunnels are wg-quick's, not NetworkManager's
        networking.networkmanager.unmanaged = [
          "interface-name:pia"
          "interface-name:piaprobe"
        ];

        systemd.tmpfiles.rules = [
          "d /etc/wireguard 0700 root root -"
        ];

        # The rule and the unreachable fallback, independent of the tunnel's lifecycle (see piaPolicy).
        systemd.services.pia-policy = {
          description = "PIA policy routing: ${sourceAddress} -> table ${table} (unreachable while the tunnel is down)";
          wantedBy = [ "multi-user.target" ];
          before = [ "pia-tunnel.service" ];
          after = [ "network-pre.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = piaPolicy;
          };
        };

        systemd.services.pia-tunnel = {
          description =
            "PIA WireGuard tunnel (${lib.head regions} first), "
            + (if background then "for sockets bound to ${sourceAddress} only" else "as the default route");
          documentation = [ "https://github.com/pia-foss/manual-connections" ];
          after = [
            "network-online.target"
            "pia-policy.service"
          ];
          wants = [ "network-online.target" ];
          requires = [ "pia-policy.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # placeholder credentials: the start is skipped (not failed), so there's no restart loop.
            # pia-secrets-edit starts it once real credentials are in.
            ExecCondition = "+${piaHasCreds}";
            ExecStartPre = "+${piaGenerateConf}/bin/pia-generate-conf";
            ExecStart = "${pkgs.wireguard-tools}/bin/wg-quick up /etc/wireguard/pia.conf";
            ExecStop = "${pkgs.wireguard-tools}/bin/wg-quick down /etc/wireguard/pia.conf";
            Restart = "on-failure";
            RestartSec = 120;
          };
        };

        systemd.services.pia-watchdog = {
          description = "PIA watchdog (tunnel up, handshake fresh)";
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

        # Proactive renewal: a fresh token and key once a day, at a quiet hour, instead of waiting for PIA to expire
        # the key mid-day (the watchdog would catch that too, but only after a few minutes of dead tunnel).
        systemd.services.pia-rekey = {
          description = "PIA daily key renewal (reconnect with a fresh token and key)";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.systemd}/bin/systemctl try-restart pia-tunnel.service";
          };
        };
        systemd.timers.pia-rekey = {
          description = "Renew the PIA WireGuard key daily";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 04:30:00";
            RandomizedDelaySec = "10min";
          };
        };
      };
    };
}
