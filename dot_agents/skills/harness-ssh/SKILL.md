---
name: harness-ssh
description: Use when configuring SSH hosts, debugging SSH authentication or agent forwarding, or working with git SSH remotes and 1Password commit signing on this machine
---

# Machine SSH & 1Password Conventions

This machine's SSH and Git signing setup is managed by Joel's chezmoi dotfiles harness (`~/.local/share/chezmoi`).

## SSH Config Structure & Ordering

- `~/.ssh/config` contains `Include config.d/*`.
- Harness defaults live in `~/.ssh/config.d/99-defaults.conf` (`Host *`).
- **Ordering matters:** OpenSSH uses the **first** value it sees for each option. Name any custom or stowed host files with a numeric prefix **lower than `99`** (e.g. `50-work.conf`). Unprefixed names like `work.conf` sort after `99-` and lose to the defaults.
- OpenSSH ignores group- or world-writable config files: keep custom/stowed files in `~/.ssh/config.d/` at mode `0600` or `0644`.

## 1Password SSH Agent & Git Signing

- `SSH_AUTH_SOCK` is normalized to `~/.1password/agent.sock` across macOS (symlink), native Linux, and WSL (`npiperelay.service` relay).
- Inside incoming SSH sessions (`$SSH_CONNECTION` set), `SSH_AUTH_SOCK` is left untouched so a forwarded agent is never clobbered.
- Git commits are signed via 1Password SSH signing. **Never bypass signing (`--no-gpg-sign`) or disable signing in git config.**
- Default to SSH git remotes (`git@github.com:<owner>/<repo>.git`) rather than HTTPS.

## Connection & Auth Rules

- `ForwardAgent` is off by default. Only enable it per trusted host when needed; prefer `ProxyJump` for bastions.
- Git-over-SSH disables connection multiplexing (`core.sshCommand` in git config) so git operations do not fight with `ControlMaster` sockets.
- If a host fails with "Too many authentication failures" against the 1Password agent, add `IdentitiesOnly yes` and an `IdentityFile` pointing to the public key on that specific `Host` block (not globally).
