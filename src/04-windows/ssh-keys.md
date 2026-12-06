# SSH keys on Windows (command line)

**Problem:** Logging in to servers with a password is slow and weak. Windows has no `ssh-copy-id`.

**Scenario:** A Windows PC is the client and a Linux VM (or any Linux server) is the target. Everything runs on the Windows side from the command line; the server needs only a normal SSH login with a password for the first copy.

**Solution:** Use the OpenSSH client built into Windows 10 and 11 from `cmd` or PowerShell: create a key pair, copy the public key to the server with a one-line pipe, and log in with the private key. The same recipe for Linux is [SSH keys: create, distribute, log in](../07-linux/ssh-keys.md).

The private key never leaves the PC. Only the public key (`.pub`) goes to servers.

## 1. Check that the client is installed

```bat
ssh -V
```

If the command is not found, install the optional feature in an administrator PowerShell:

```powershell
Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
```

## 2. Create a key pair

In `cmd`:

```bat
mkdir %USERPROFILE%\.ssh
ssh-keygen -t ed25519 -C "alex@pc" -f %USERPROFILE%\.ssh\id_ed25519
```

In PowerShell, write `$env:USERPROFILE` instead of `%USERPROFILE%`:

```powershell
mkdir $env:USERPROFILE\.ssh
ssh-keygen -t ed25519 -C "alex@pc" -f $env:USERPROFILE\.ssh\id_ed25519
```

- Set a passphrase when asked. It protects the key if the file is stolen.
- Result: `id_ed25519` (private) and `id_ed25519.pub` (public) in `%USERPROFILE%\.ssh`.
- Use another file name per purpose, for example `id_ed25519_homelab`.

## 3. Copy the public key to a server

Windows has no `ssh-copy-id`; pipe the key into the server instead. It asks for the password once.

`cmd`:

```bat
type %USERPROFILE%\.ssh\id_ed25519.pub | ssh user@server "mkdir -p ~/.ssh && chmod 700 ~/.ssh && tr -d '\r' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

PowerShell:

```powershell
Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub | ssh user@server "mkdir -p ~/.ssh && chmod 700 ~/.ssh && tr -d '\r' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

`tr -d '\r'` removes the Windows line ending, which would otherwise make the key line invalid on the server. The target must be a Linux VM or another system with a Unix shell. A Windows server needs a different procedure (the key goes into `administrators_authorized_keys`), which this recipe does not cover.

## 4. Log in

```bat
ssh user@server
ssh -i %USERPROFILE%\.ssh\id_ed25519_homelab user@server
```

## 5. Shorter logins with a config file

```bat
notepad %USERPROFILE%\.ssh\config
```

```text
Host gamehost
    HostName 192.168.178.50
    User alex
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

```bat
ssh gamehost
```

## 6. Enter the passphrase only once (ssh-agent)

The agent service is disabled by default. In an administrator PowerShell:

```powershell
Get-Service ssh-agent | Set-Service -StartupType Automatic
Start-Service ssh-agent
```

Then, as a normal user:

```bat
ssh-add %USERPROFILE%\.ssh\id_ed25519
ssh-add -l
```

## Notes

- If ssh reports an unprotected private key file, remove the inherited permissions:
  ```bat
  icacls "%USERPROFILE%\.ssh\id_ed25519" /inheritance:r /grant:r "%USERNAME%:F"
  ```
- Turn off password login on the server only after key login works; see the [Linux recipe](../07-linux/ssh-keys.md#6-turn-off-password-login-optional).
- Remove access by deleting the key's line from `~/.ssh/authorized_keys` on the server.
- Show a key's fingerprint: `ssh-keygen -lf %USERPROFILE%\.ssh\id_ed25519.pub`.
- One key pair per PC. Never copy a private key to other machines or into a repository.
- Not tested here; the commands are standard OpenSSH for Windows.

## References

- [Microsoft: OpenSSH for Windows](https://learn.microsoft.com/windows-server/administration/openssh/openssh_overview)
- [Microsoft: OpenSSH key management](https://learn.microsoft.com/windows-server/administration/openssh/openssh_keymanagement)
