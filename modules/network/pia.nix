# PIA WireGuard tunnels. Used on marigold and every offsite-poller-<n>. Adapted from the vpn-proxy module (deleted in
# ecdf5ed). A host runs one or more tunnels (host.pia.tunnels.<name>). Each is one exit IP for the egress pool (one
# egressd.exit per tunnel, bound to that tunnel's sourceAddress; weather repo) and has its own interface pia-<name>,
# routing table and units (pia-policy-<name>, pia-tunnel-<name>). Two modes, per tunnel (background):
#
#   background = true  (proxy mode; marigold and the pollers): only sockets bound to the tunnel's sourceAddress use
#                      it, i.e. the egress exit proxies. The hosts run other things (on marigold: the trader, bookd,
#                      the pollers and egressd), and none of them may ever leave through PIA.
#   background = false (full tunnel): this tunnel is the host's default route; at most one per host. See "Full-tunnel
#                      mode" below.
#
# The design rules (for background = true; full-tunnel mode relaxes rules 1 and 2 only):
#
#   1. PIA never becomes the default route. wg-quick runs with `Table = off`; each tunnel's default route lives only in
#      its own table (51830 + the last octet of its sourceAddress), and only ONE policy rule leads there:
#      `from <sourceAddress> lookup <table>` (pref 80). A socket goes through a tunnel only if it binds that tunnel's
#      sourceAddress. The exit proxies do (EXIT_SOURCE_ADDRESS); nothing else does. The main table is never touched.
#   2. No kill-switch. There are no firewall filter rules. The only netfilter rules are the SNATs on the pia-<name>
#      interfaces (see below). When a tunnel is down, its table still has an `unreachable` default, so its
#      sourceAddress traffic fails closed (the exit answers 502) and never falls through to the home route.
#      Everything else carries on.
#   3. DNS is untouched. There's no `DNS =` line, the PIA resolvers that addKey returns are ignored, and
#      resolv.conf/resolved are left alone.
#   4. Tailscale is untouched. Its rules (5210-5270, table 52) are left alone, and the WireGuard endpoint traffic
#      itself goes out through the main table like everything else.
#   5. Keys renew themselves. Every connect registers a fresh ephemeral key (addKey, PIA's manual-connections pattern).
#      pia-watchdog reconnects a tunnel when its handshake goes stale (the key expired or the server dropped it), and
#      pia-rekey renews every tunnel daily, one after another. The host logs in once a day for all of them (pia-token):
#      PIA refuses an account's logins (429) after some 20 in an hour, for about an hour, and with one login a tunnel
#      the 22 tunnels of three hosts passed that nearly every night (2026-12-17 to 12-29: a host or two without PIA from
#      04:35 to 05:35). No tunnel is touched before the new token is there.
#   6. One server per tunnel. egressd counts each exit as one per-IP allowance, so two tunnels behind one PIA server
#      would make it plan for twice what the vendors allow. A tunnel takes the first server (its regions in preference
#      order, each region's servers in the server list's order) that no sibling tunnel on this host holds. The claims
#      are /run/pia/<name>.server, taken under a lock, so tunnels starting together can't pick the same one. Servers
#      are compared by IP, since two regions can list the same server (ca_ontario and ca_ontario-so did on
#      2026-12-04). This holds within one host only: tunnels on different hosts don't see each other's claims, so
#      every PIA host gets regions of its own (see "Regions in use"). And a distinct server is not quite a distinct
#      exit IP: the IP a tunnel leaves from is not its server's, and PIA picks it anew on every connect from a pool
#      the region's servers share (2026-12-05: Brooklyn's three servers all left from 147.90.241.x, and one New York
#      server from 72.9.255.165, then 158.173.185.174). Two tunnels in one region would collide sooner or later, so
#      it's one region per tunnel; check the exit IPs themselves after a change (below).
#
# Regions in use: one per tunnel, no fallbacks, disjoint across hosts, and no two sharing a server or an exit pool
# (server lists compared 2026-12-30). marigold and offsite-poller-1 get the closest regions, split so both stay low;
# celosia gets any that are still usable. Keep it that way, and this list current, when adding a tunnel or a host:
#   marigold          pia1 ca-toronto         pia2 us-west-virginia  pia3 us-newjersey      pia4 us-baltimore
#                     pia5 us-virginia        pia6 us-north-carolina pia7 us-kentucky
#   offsite-poller-1  pia1 ca-montreal        pia2 ca-ontario        pia3 us-chicago        pia4 us-wisconsin
#                     pia5 us-north-dakota    pia6 us-minnesota      pia7 us-massachusetts
#   celosia           pia1 us-brooklyn        pia2 us-new-york-city  pia3 us-maine          pia4 us-new-hampshire
#                     pia9 us-ohio            pia10 us-pennsylvania  pia11 us-vermont       pia12 us-connecticut
# Left out because they share servers with a region above: ca-ontario-so (ca-ontario), us-streaming (us-newjersey).
# Still free nearby: us-iowa, us-missouri, us-nebraska, us-michigan, us-rhode-island, us-wilmington, us-indiana (virtual,
# 21-24 ms), us-washington-dc (26 ms).
# Exit IPs, on every PIA host, all distinct:
#   for a in $(ip -4 -o addr | awk '$2 ~ /^pia-/ {sub("/32", "", $4); print $4}'); do
#     curl -s --interface $a https://api.ipify.org; echo; done
#
# Why a fixed sourceAddress plus SNAT: PIA hands out a new peer_ip with every key, but EXIT_SOURCE_ADDRESS has to be
# a fixed IP literal. So each interface carries a fixed private address (its sourceAddress), and packets leaving it
# are SNATed to whatever peer_ip its current key got (nft table `ip pia_snat_<name>`).
#
# Full-tunnel mode (background = false), on top of the above, while that tunnel is up (wg-quick's own pattern, with
# fixed prefs): `lookup main suppress_prefixlength 0` (pref 98) keeps LAN and other connected routes, then
# `not fwmark 51820 lookup <table>` (pref 99) sends everything else into the tunnel. Every tunnel's WireGuard socket
# carries fwmark 51820, so the endpoint traffic stays on the main table, and the source rules (pref 80) come first, so
# the background tunnels' traffic still leaves through their own tunnels. Connections that came IN on another
# interface (port forwards, LAN) get ct mark 51820, and their replies the same fwmark, so they leave the way they came
# in. Tailscale marks its own traffic and has rules before ours, so it's unaffected. When the tunnel is down the two
# rules are gone and traffic falls back to the home route (no kill-switch); pia-watchdog brings it back.
#
# Credentials: one PIA account for every host, in modules/network/secrets/pia.yaml, encrypted to each PIA host's ssh
# host key (that directory's .sops.yaml). A new offsite-poller needs its key added there plus `sops updatekeys`.
#
# Ops (on the host itself):
#   credentials : pia-secrets-edit                (restarts the tunnels; commit + push, then pull on the other hosts)
#   health      : systemctl status 'pia-tunnel-*'; sudo wg show all endpoints; cat /run/pia/*.server
#                 journalctl -u 'pia-tunnel-*' -u pia-watchdog -u pia-rekey
#   check exit  : curl --interface 172.31.255.1 https://ifconfig.me   (that tunnel's PIA IP; without --interface: the
#                                                                      home IP, or the full tunnel's with background = false)
#   regions     : sudo pia-probe ca-toronto us-east ...                (a throwaway tunnel on every server of each region,
#                                                                      exit IP against server IP; the live ones are untouched)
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
      inherit (cfg) secretsFile;
      hostName = config.networking.hostName;

      # Every tunnel's WireGuard socket carries this mark; in full-tunnel mode marked traffic stays on the main table.
      wgMark = "51820";
      # the source rules: ahead of the full-tunnel rules, so a background tunnel's traffic never lands in the full tunnel
      rulePref = "80";
      # full-tunnel mode only (see the header): keep connected routes, then everything unmarked into its table
      fullMainPref = "98";
      fullTunnelPref = "99";

      lastOctet = addr: lib.toInt (lib.last (lib.splitString "." addr));

      # The tunnels as a list, with what each one's name and sourceAddress fix. Nothing depends on the attrset's order,
      # so adding, removing or renaming a tunnel never moves another one's table or address.
      tunnels = lib.mapAttrsToList (name: t: {
        inherit name;
        inherit (t) background region sourceAddress;
        iface = "pia-${name}";
        table = toString (51830 + lastOctet t.sourceAddress);
        unit = "pia-tunnel-${name}";
        policyUnit = "pia-policy-${name}";
        snatTable = "pia_snat_${name}";
        claim = "/run/pia/${name}.server";
      }) cfg.tunnels;
      tunnelUnits = map (t: "${t.unit}.service") tunnels;
      allRegions = lib.unique (lib.concatMap (t: t.region) tunnels);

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
          util-linux # flock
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

      # Prints the host's token (rule 5): the one in /run/pia/token (root's only) while it is good for some hours more (PIA's
      # live 24 h), else a new one; `pia-token new` always logs in. After a refusal nobody on this host asks for 10 min:
      # twelve tunnels retrying every 2 min would keep the account refused.
      piaToken = pkgs.writeShellScriptBin "pia-token" ''
        export PATH="${binPath}:$PATH"
        set -euo pipefail
        mkdir -p /run/pia
        cd /run/pia
        umask 077
        age() { echo $(($(date +%s) - $(stat -c %Y "$1" 2>/dev/null || echo 0))); }

        exec 9>token.lock
        flock -w 120 9 || { echo "pia-token: timed out waiting for another login" >&2; exit 1; }
        if [[ "''${1:-}" != new ]] && (($(age token) < 20 * 3600)); then
          cat token
          exit
        fi
        if (($(age token.refused) < 600)); then
          echo "pia-token: PIA refused a login less than 10 min ago, not asking again yet" >&2
          exit 1
        fi
        eval "$(${piaReadCreds}/bin/pia-read-creds)"
        if [[ "$username" == CHANGEME* ]]; then
          echo "pia-token: credentials are still placeholders: run pia-secrets-edit on ${hostName}" >&2
          exit 1
        fi
        failed=0
        answer=$(curl -fsS --max-time 25 --location --request POST \
          https://www.privateinternetaccess.com/api/client/v2/token \
          --form-string "username=$username" --form-string "password=$password") || failed=$?
        if ((failed)); then
          if ((failed == 22)); then touch token.refused; fi # curl's word for an HTTP error
          echo "pia-token: login failed (429: too many logins of the account, over within the hour; 401: the credentials)" >&2
          exit 1
        fi
        jq -er .token <<<"$answer" > token.new
        mv token.new token
        rm -f token.refused
        cat token
      '';

      # A tunnel's policy plumbing that has to exist even while it is down: its source rule, plus an unreachable default
      # in its table. While the tunnel is down, its sourceAddress traffic hits `unreachable` and doesn't fall through
      # to the main table (and so to the home IP). Idempotent.
      mkPolicy =
        t:
        pkgs.writeShellScript "pia-policy-${t.name}" ''
          export PATH="${binPath}:$PATH"
          set -eu
          while ip rule del pref ${rulePref} from ${t.sourceAddress} 2>/dev/null; do :; done
          ip rule add pref ${rulePref} from ${t.sourceAddress} lookup ${t.table}
          ip route replace unreachable default metric 4096 table ${t.table}

          # what the single-tunnel layout (before 2026-12-04: interface pia, table 51820 at pref 100) left behind
          while ip rule del pref 100 lookup 51820 2>/dev/null; do :; done
          ip route flush table 51820 2>/dev/null || true
          rm -f /etc/wireguard/pia.conf /etc/wireguard/pia-snat.nft
        '';

      # ExecStop of pia-policy-<name>, i.e. the tunnel was removed from the config (or the unit changed). The tunnel
      # requires this unit and is ordered after it, so it has stopped first and its address is already gone.
      mkPolicyStop =
        t:
        pkgs.writeShellScript "pia-policy-${t.name}-stop" ''
          export PATH="${binPath}:$PATH"
          while ip rule del pref ${rulePref} from ${t.sourceAddress} 2>/dev/null; do :; done
          ip route flush table ${t.table} 2>/dev/null || true
        '';

      # ExecCondition of the tunnels: exit 1 (skip the start) while the credentials are still placeholders.
      piaHasCreds = pkgs.writeShellScript "pia-has-creds" ''
        set -eu
        eval "$(${piaReadCreds}/bin/pia-read-creds)"
        if [[ "$username" == CHANGEME* ]]; then
          echo "pia: credentials are still placeholders: run pia-secrets-edit on ${hostName}" >&2
          exit 1
        fi
      '';

      # Runs as root in ExecStartPre of pia-tunnel-<name>: the host's token, then serverlist, then a server no sibling
      # holds (rule 6), then addKey, then /etc/wireguard/pia-<name>.conf plus its SNAT ruleset. Ephemeral keys every time.
      mkGenerateConf =
        t:
        let
          siblingClaims = map (s: s.claim) (lib.filter (s: s.name != t.name) tunnels);

          # full-tunnel mode only (see the header): connections that came in on another interface reply the way they
          # came in
          fullTunnelNft = lib.optionalString (!t.background) ''
            chain inbound {
              type filter hook prerouting priority mangle; policy accept;
              iifname != "${t.iface}" ct state new ct mark set ${wgMark}
              iifname != "${t.iface}" ct mark ${wgMark} meta mark set ${wgMark}
            }
            chain replies {
              type route hook output priority mangle; policy accept;
              ct mark ${wgMark} meta mark set ${wgMark}
            }
          '';
          fullTunnelUp =
            lib.optionalString (!t.background)
              "; ${ip} rule add pref ${fullMainPref} lookup main suppress_prefixlength 0; ${ip} rule add pref ${fullTunnelPref} not fwmark ${wgMark} lookup ${t.table}";
          fullTunnelDown =
            lib.optionalString (!t.background)
              "; ${ip} rule del pref ${fullMainPref} 2>/dev/null; ${ip} rule del pref ${fullTunnelPref} 2>/dev/null; true";
          # stale full-tunnel rules from an unclean stop would send the API calls below into a dead tunnel
          fullTunnelCleanup = lib.optionalString (!t.background) ''
            while ip rule del pref ${fullMainPref} 2>/dev/null; do :; done
            while ip rule del pref ${fullTunnelPref} 2>/dev/null; do :; done
          '';
        in
        pkgs.writeShellScriptBin "pia-generate-conf-${t.name}" ''
              export PATH="${binPath}:$PATH"
              set -euo pipefail

              # leftovers from an unclean stop (crash, kill -9): wg-quick up refuses an existing interface
              ip link del ${t.iface} 2>/dev/null || true
              ${fullTunnelCleanup}
              token=$(${piaToken}/bin/pia-token) || { echo "pia-${t.name}: no token" >&2; exit 1; }

              servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
                https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
                || { echo "pia-${t.name}: serverlist fetch failed" >&2; exit 1; }

              # Rule 6. The lock is held until this tunnel's claim is written, so a sibling starting at the same time
              # sees it.
              mkdir -p /run/pia
              exec 9>/run/pia/select.lock
              flock -w 120 9 || { echo "pia-${t.name}: timed out waiting for /run/pia/select.lock" >&2; exit 1; }
              rm -f ${t.claim}
              declare -A held=()
              for f in ${lib.escapeShellArgs siblingClaims}; do
                if [[ -s "$f" ]]; then held[$(<"$f")]=1; fi
              done

              # first region (in preference order) that's in the list, online, and has a server that no sibling holds
              # and that accepts our key
              region=""
              for r in ${lib.escapeShellArgs t.region}; do
                rjson=$(jq -e --arg r "$r" 'def norm: ascii_downcase | gsub("[ _-]"; ""); [.regions[] | select((.id|norm) == ($r|norm) or (.name|norm) == ($r|norm))][0] // empty' <<<"$servers") \
                  || { echo "pia-${t.name}: region '$r' not in the server list, trying the next" >&2; continue; }
                jq -e '.offline != true' <<<"$rjson" >/dev/null \
                  || { echo "pia-${t.name}: region '$r' is offline, trying the next" >&2; continue; }

                mapfile -t candidates < <(jq -r '.servers.wg[]? | "\(.ip) \(.cn)"' <<<"$rjson")
                for c in "''${candidates[@]}"; do
                  read -r wg_ip wg_cn <<<"$c"
                  if [[ -n "''${held[$wg_ip]:-}" ]]; then
                    echo "pia-${t.name}: '$r': $wg_cn ($wg_ip) is held by a sibling tunnel, trying the next" >&2
                    continue
                  fi

                  priv=$(wg genkey)
                  pub=$(wg pubkey <<<"$priv")

                  wgjson=$(curl -fsS -G --max-time 25 \
                    --connect-to "$wg_cn::$wg_ip:" --cacert ${piaCA} \
                    --data-urlencode "pt=$token" --data-urlencode "pubkey=$pub" \
                    "https://$wg_cn:1337/addKey") \
                    || { echo "pia-${t.name}: addKey request to '$r' ($wg_cn) failed, trying the next" >&2; continue; }
                  jq -e '.status == "OK"' <<<"$wgjson" >/dev/null \
                    || { echo "pia-${t.name}: addKey rejected by '$r' ($wg_cn): $wgjson" >&2; continue; }
                  region=$r
                  break
                done
                if [[ -n "$region" ]]; then break; fi
              done
              [[ -n "$region" ]] || { echo "pia-${t.name}: no free server of ${toString t.region} worked" >&2; exit 1; }

              echo "$wg_ip" > ${t.claim}
              exec 9>&-

              peer_ip=$(jq -r .peer_ip <<<"$wgjson")
              server_key=$(jq -r .server_key <<<"$wgjson")
              server_port=$(jq -r .server_port <<<"$wgjson")

              umask 077
              mkdir -p /etc/wireguard

              # outgoing on ${t.iface}: rewrite its sourceAddress to this key's peer_ip (the only source PIA's server
              # accepts). The replies are un-NATed by conntrack back to the sourceAddress.
              cat > /etc/wireguard/${t.iface}-snat.nft <<EOF
          table ip ${t.snatTable}
          delete table ip ${t.snatTable}
          table ip ${t.snatTable} {
            chain postrouting {
              type nat hook postrouting priority srcnat; policy accept;
              oifname "${t.iface}" snat to $peer_ip
            }
          ${fullTunnelNft}}
          EOF

              # No DNS line (rule 3). Table = off (rule 1): the only routes into the tunnel are table ${t.table}'s rules.
              cat > /etc/wireguard/${t.iface}.conf <<EOF
          # generated by pia-generate-conf-${t.name} ($region, $wg_cn, peer $peer_ip) at $(date -Is)
          [Interface]
          Address = ${t.sourceAddress}/32
          PrivateKey = $priv
          MTU = 1380
          Table = off
          FwMark = ${wgMark}
          PostUp = ${nft} -f /etc/wireguard/${t.iface}-snat.nft; ${ip} route replace default dev ${t.iface} table ${t.table}${fullTunnelUp}
          PostDown = ${nft} delete table ip ${t.snatTable} 2>/dev/null || true${fullTunnelDown}

          [Peer]
          PublicKey = $server_key
          AllowedIPs = 0.0.0.0/0
          Endpoint = $wg_ip:$server_port
          PersistentKeepalive = 25
          EOF
              echo "pia-${t.name}: $region: registered with $wg_cn ($wg_ip): peer $peer_ip, port $server_port"
        '';

      # Every 2 min, per tunnel: placeholder creds? Do nothing. Tunnel not active, or handshake stale (>180s: the key
      # expired or the server dropped it)? Reconnect, which registers a fresh key.
      piaWatchdog = pkgs.writeShellScriptBin "pia-watchdog" ''
        export PATH="${binPath}:$PATH"
        set -u

        eval "$(${piaReadCreds}/bin/pia-read-creds)" || exit 0
        [[ "$username" == CHANGEME* ]] && exit 0

        check() { # <unit> <interface>
          local unit=$1 iface=$2 hs now
          if ! systemctl is-active --quiet "$unit"; then
            echo "pia: $unit not active, starting it"
            systemctl restart "$unit"
            return
          fi
          hs=$(wg show "$iface" latest-handshakes 2>/dev/null | awk '{print $2}')
          now=$(date +%s)
          if [[ -z "$hs" || "$hs" == 0 ]] || (( now - hs > 180 )); then
            echo "pia: $iface handshake stale (''${hs:-none}), reconnecting with a fresh key"
            systemctl restart "$unit"
          fi
        }

        ${lib.concatMapStringsSep "\n" (t: "check ${t.unit}.service ${t.iface}") tunnels}
      '';

      # Region prober: for every server of each region, it brings up a THROWAWAY tunnel (iface piaprobe, table 51821,
      # rule pref 90, bound to its own peer_ip), measures exit IP (against the server's IP: rule 6 tells servers apart
      # by IP), country and RTT with curl --interface, then tears it all down. The live tunnels aren't touched. Pref 90
      # is ahead of the full-tunnel rules, and the probe's WireGuard socket carries fwmark 51820, so in full-tunnel mode
      # it doesn't nest inside the full tunnel.
      piaProbe = pkgs.writeShellScriptBin "pia-probe" ''
            export PATH="${binPath}:$PATH"
            set -u
            [[ $EUID == 0 ]] || exec sudo "$0" "$@"

            regions=("$@")
            [[ $# -gt 0 ]] || regions=(${lib.escapeShellArgs allRegions} us-east)

            tmp=$(mktemp -d)
            trap 'wg-quick down "$tmp/piaprobe.conf" >/dev/null 2>&1; rm -rf "$tmp"' EXIT

            token=$(${piaToken}/bin/pia-token) || { echo "pia-probe: no token" >&2; exit 1; }
            servers=$(curl -fsS --max-time 25 --compressed -H 'Accept: application/json' \
              https://serverlist.piaservers.net/vpninfo/servers/v6 | head -n1) \
              || { echo "pia-probe: serverlist fetch failed" >&2; exit 1; }

            for r in "''${regions[@]}"; do
              echo "== $r"
              rjson=$(jq -e --arg r "$r" 'def norm: ascii_downcase | gsub("[ _-]"; ""); [.regions[] | select((.id|norm) == ($r|norm) or (.name|norm) == ($r|norm))][0] // empty' <<<"$servers") \
                || { echo "   region not found in server list"; continue; }

              mapfile -t candidates < <(jq -r '.servers.wg[]? | "\(.ip) \(.cn)"' <<<"$rjson")
              for c in "''${candidates[@]}"; do
                read -r wg_ip wg_cn <<<"$c"
                at="$wg_cn ($wg_ip)"

                priv=$(wg genkey); pub=$(wg pubkey <<<"$priv")
                wgjson=$(curl -fsS -G --max-time 25 \
                  --connect-to "$wg_cn::$wg_ip:" --cacert ${piaCA} \
                  --data-urlencode "pt=$token" --data-urlencode "pubkey=$pub" \
                  "https://$wg_cn:1337/addKey") || { echo "   $at: addKey request failed"; continue; }
                jq -e '.status == "OK"' <<<"$wgjson" >/dev/null || { echo "   $at: addKey rejected"; continue; }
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
        FwMark = ${wgMark}
        PostUp = ip rule del pref 90 2>/dev/null || true; ip rule add pref 90 from $peer_ip table 51821; ip route replace default dev piaprobe table 51821
        PostDown = ip rule del pref 90 2>/dev/null || true; ip route flush table 51821

        [Peer]
        PublicKey = $server_key
        AllowedIPs = 0.0.0.0/0
        Endpoint = $wg_ip:$server_port
        PersistentKeepalive = 25
        EOF
                wg-quick up "$tmp/piaprobe.conf" >/dev/null 2>&1 || { echo "   $at: wg-quick up failed"; continue; }

                exit_ip=$(curl -fsS -m 20 --interface "$peer_ip" https://api.ipify.org 2>/dev/null || echo FAIL)
                if [[ "$exit_ip" == FAIL || -z "$exit_ip" ]]; then
                  echo "   $at  exit-ip: FAIL (tunnel broken)"
                else
                  rtt=$(curl -fsS -o /dev/null -m 20 --interface "$peer_ip" -w '%{time_total}' https://api.ipify.org 2>/dev/null || echo "?")
                  country=$(curl -fsS -m 10 "http://ip-api.com/json/$exit_ip?fields=countryCode" 2>/dev/null | jq -r .countryCode 2>/dev/null || echo "?")
                  same="the server's IP"
                  [[ "$exit_ip" == "$wg_ip" ]] || same="NOT the server's IP"
                  echo "   $at  exit-ip: $exit_ip ($country, $same)  rtt: ''${rtt}s"
                fi

                wg-quick down "$tmp/piaprobe.conf" >/dev/null 2>&1
              done
            done
      '';

      # Edit the PIA credentials ON this host: it converts the host ssh key to its age identity, runs $EDITOR on the
      # encrypted file, then restarts the tunnels.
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

        rm -f /run/pia/token /run/pia/token.refused # the old account's
        echo "pia: secrets updated, restarting the tunnels"
        systemctl restart ${lib.escapeShellArgs tunnelUnits} 2>/dev/null || true
        echo "pia: check: journalctl -u 'pia-tunnel-*' -f"
      '';
    in
    {
      options.host.pia = {
        tunnels = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                background = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = ''
                    Proxy mode: only sockets bound to this tunnel's sourceAddress (its egress exit proxy) go through
                    it, and nothing else on the host is routed through it. false makes this tunnel the host's default
                    route (full tunnel); at most one tunnel per host.
                  '';
                };

                region = lib.mkOption {
                  type = with lib.types; coercedTo str lib.singleton (nonEmptyListOf str);
                  example = [
                    "ca-toronto"
                    "ca-ontario"
                  ];
                  description = ''
                    PIA region (server-list id or name, e.g. "ca-toronto"), or a list in preference order: the closest
                    first, the rest as fallbacks when one is offline, refuses the key, or has no server left that a
                    sibling tunnel doesn't hold. `sudo pia-probe <region>...` measures candidates.
                  '';
                };

                sourceAddress = lib.mkOption {
                  type = lib.types.strMatching "[0-9]{1,3}(\\.[0-9]{1,3}){3}";
                  example = "172.31.255.1";
                  description = ''
                    The fixed address this tunnel's exit proxy binds (EXIT_SOURCE_ADDRESS in the weather repo's exit
                    unit). Set explicitly, never derived, so it can't move when tunnels are added, removed or renamed.
                    Its last octet numbers the tunnel's routing table (51830 + it), so that octet is unique per host.
                    Pick it in 172.31.255.0/24: outside 10/8 (PIA's peer and DNS addresses, and the home LAN),
                    100.64/10 (tailscale) and 192.168.193/24 (zerotier). It never leaves the box: it's SNATed to
                    peer_ip on the way out.
                  '';
                };
              };
            }
          );
          default = { };
          example = lib.literalExpression ''
            {
              exit1 = { region = [ "ca-toronto" "ca-ontario" ]; sourceAddress = "172.31.255.1"; };
              exit2 = { region = [ "ca-toronto" "ca-ontario" ]; sourceAddress = "172.31.255.2"; };
            }
          '';
          description = ''
            The PIA tunnels, by name: 1-11 lowercase letters or digits (the interface is pia-<name>, the units
            pia-tunnel-<name> and pia-policy-<name>). Each one is one exit IP: no two tunnels on a host share a PIA
            server (rule 6 in modules/network/pia.nix).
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

      config = lib.mkIf (tunnels != [ ]) {
        assertions = [
          {
            assertion = lib.count (t: !t.background) tunnels <= 1;
            message = "host.pia.tunnels: at most one tunnel can have background = false (a host has one default route)";
          }
          {
            assertion =
              let
                octets = map (t: lastOctet t.sourceAddress) tunnels;
              in
              lib.length (lib.unique octets) == lib.length octets;
            message = "host.pia.tunnels: every sourceAddress needs its own last octet (it numbers the tunnel's routing table)";
          }
        ]
        ++ lib.concatMap (t: [
          {
            assertion = builtins.match "[a-z0-9]{1,11}" t.name != null;
            message = "host.pia.tunnels.${t.name}: the name must be 1-11 lowercase letters or digits (the interface is pia-<name>)";
          }
          {
            assertion =
              let
                o = lastOctet t.sourceAddress;
              in
              o >= 1 && o <= 254;
            message = "host.pia.tunnels.${t.name}: sourceAddress ${t.sourceAddress} must end in 1-254";
          }
        ]) tunnels;

        environment.systemPackages = [
          pkgs.wireguard-tools
          piaProbe
          piaSecretsEdit
        ];

        # the tunnels are wg-quick's, not NetworkManager's
        networking.networkmanager.unmanaged = map (t: "interface-name:${t.iface}") tunnels ++ [
          "interface-name:piaprobe"
        ];

        systemd.tmpfiles.rules = [
          "d /etc/wireguard 0700 root root -"
        ];

        systemd.services =
          lib.listToAttrs (
            lib.concatMap (t: [
              # The rule and the unreachable fallback, independent of the tunnel's lifecycle (see mkPolicy).
              (lib.nameValuePair t.policyUnit {
                description = "PIA policy routing for ${t.name}: ${t.sourceAddress} -> table ${t.table} (unreachable while the tunnel is down)";
                wantedBy = [ "multi-user.target" ];
                before = [ "${t.unit}.service" ];
                after = [ "network-pre.target" ];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  ExecStart = mkPolicy t;
                  ExecStop = mkPolicyStop t;
                };
              })

              (lib.nameValuePair t.unit {
                description =
                  "PIA WireGuard tunnel ${t.name} (${lib.head t.region} first), "
                  + (if t.background then "for sockets bound to ${t.sourceAddress} only" else "as the default route");
                documentation = [ "https://github.com/pia-foss/manual-connections" ];
                after = [
                  "network-online.target"
                  "${t.policyUnit}.service"
                ];
                wants = [ "network-online.target" ];
                requires = [ "${t.policyUnit}.service" ];
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  # placeholder credentials: the start is skipped (not failed), so there's no restart loop.
                  # pia-secrets-edit starts it once real credentials are in.
                  ExecCondition = "+${piaHasCreds}";
                  ExecStartPre = "+${mkGenerateConf t}/bin/pia-generate-conf-${t.name}";
                  ExecStart = "${pkgs.wireguard-tools}/bin/wg-quick up /etc/wireguard/${t.iface}.conf";
                  ExecStop = "${pkgs.wireguard-tools}/bin/wg-quick down /etc/wireguard/${t.iface}.conf";
                  # release the server (rule 6); also runs when the start failed
                  ExecStopPost = "${pkgs.coreutils}/bin/rm -f ${t.claim}";
                  Restart = "on-failure";
                  RestartSec = 120;
                };
              })
            ]) tunnels
          )
          // {
            pia-watchdog = {
              description = "PIA watchdog (every tunnel up, handshakes fresh)";
              serviceConfig = {
                Type = "oneshot";
                ExecStart = "${piaWatchdog}/bin/pia-watchdog";
              };
            };

            # one tunnel at a time, so the host's PIA exits don't all drop out together; without a new token none is touched,
            # and it tries again
            pia-rekey = {
              description = "PIA daily key renewal (a new token, then reconnect each tunnel with a fresh key)";
              serviceConfig = {
                Type = "oneshot";
                Restart = "on-failure";
                RestartSec = "15min";
                ExecStart = pkgs.writeShellScript "pia-rekey" ''
                  ${piaToken}/bin/pia-token new > /dev/null \
                    || { echo "pia-rekey: no new token: the tunnels keep their keys, trying again in 15 min" >&2; exit 1; }
                  for u in ${lib.escapeShellArgs tunnelUnits}; do
                    ${pkgs.systemd}/bin/systemctl try-restart "$u" \
                      || echo "pia: $u: rekey failed (pia-watchdog retries)" >&2
                  done
                '';
              };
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
        # the keys mid-day (the watchdog would catch that too, but only after a few minutes of dead tunnel).
        systemd.timers.pia-rekey = {
          description = "Renew the PIA WireGuard keys daily";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 04:30:00";
            RandomizedDelaySec = "10min";
          };
        };
      };
    };
}
