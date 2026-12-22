# lena's fish init. Sourced from conf.d, before the home-manager generated
# config.fish (which wires up session vars, starship, direnv, completions).

set api_key_file "$HOME/.config/sops-nix/secrets/kiro-gateway-api-key"
if test -f "$api_key_file"
    set -gx KIRO_GATEWAY_API_KEY (cat $api_key_file)
end
set -e api_key_file

status is-interactive; and begin
    set -g fish_greeting ""
    command -v ff >/dev/null 2>&1 && ff

    alias claude "nix run github:NixOS/nixpkgs/nixos-unstable#claude-code --impure --"
    alias ls "eza --group-directories-first --icons=auto"
end
