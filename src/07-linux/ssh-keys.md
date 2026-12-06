# SSH keys: create, distribute, log in

**Problem:** Logging in to servers with a password is slow and weak, and one password per server does not scale.

**Solution:** Create one key pair per client machine, copy the public key to every server, and log in with the private key. Optionally turn off password login afterwards. The same recipe for Windows is [SSH keys on Windows](../04-windows/ssh-keys.md).

The private key never leaves the client. Only the public key (`.pub`) goes to servers.

## 1. Create a key pair

```bash
ssh-keygen -t ed25519 -C "alex@laptop" -f ~/.ssh/id_ed25519
```

- Set a passphrase when asked. It protects the key if the file is stolen.
- `-C` is a label to recognise the key later; use the user and machine name.
- Result: `~/.ssh/id_ed25519` (private) and `~/.ssh/id_ed25519.pub` (public).
- For separate keys per purpose, use another file name, for example `-f ~/.ssh/id_ed25519_homelab`.

## 2. Copy the public key to a server

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@server
```

This asks for the password once, then appends the key to `~/.ssh/authorized_keys` on the server with the right permissions. For several servers, repeat per host.

Without `ssh-copy-id`:

```bash
cat ~/.ssh/id_ed25519.pub | ssh user@server \
  "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

## 3. Log in

```bash
ssh user@server
```

If you use a non-default key file: `ssh -i ~/.ssh/id_ed25519_homelab user@server`.

## 4. Shorter logins with a config file

`~/.ssh/config`:

```text
Host gamehost
    HostName 192.168.178.50
    User alex
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

```bash
chmod 600 ~/.ssh/config
ssh gamehost
```

## 5. Enter the passphrase only once (ssh-agent)

```bash
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
ssh-add -l          # list loaded keys
```

Many desktops start an agent at login. Add `AddKeysToAgent yes` to the `Host` entry to load keys on first use.

## 6. Turn off password login (optional)

Do this only after key login works. Keep a second terminal open while you change it.

On the server, `/etc/ssh/sshd_config.d/10-keys-only.conf`:

```text
PasswordAuthentication no
```

```bash
sudo sshd -t && sudo systemctl reload ssh
sudo sshd -T | grep -i passwordauthentication     # expect: no
```

The service is named `sshd` on some distributions. Test from a new terminal before closing the old one.

## Notes

- One key pair per client machine. Never copy a private key to other machines or into a repository.
- Remove access by deleting the key's line from `~/.ssh/authorized_keys` on the server. The `-C` label helps to find it.
- Permissions matter. `~/.ssh` must be `700`, `authorized_keys` and private keys `600`, or the server or client ignores them.
- Show a key's fingerprint: `ssh-keygen -lf ~/.ssh/id_ed25519.pub`.
- Change the passphrase: `ssh-keygen -p -f ~/.ssh/id_ed25519`.
- On a server you reach only through a jump host, add `ProxyJump <host>` to the `Host` entry.
- Not tested here; the commands are standard OpenSSH.

## References

- [OpenSSH manual pages](https://www.openssh.com/manual.html)
- [Debian: SSH](https://wiki.debian.org/SSH)
