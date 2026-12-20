---
name: macos-vmware-control
description: >-
  Control, transfer files, and execute CLI commands on the local VMware Workstation
  Intel macOS 10.15 VM (D:/vm/macos-10.15-intel/macos.vmx) from a Windows host.
  Uses vmrun for VM lifecycle/fallback and SSH for live macOS CLI execution.
  Requires VMware Workstation Pro and VMware Tools in the guest.
compatibility: Windows host with VMware Workstation Pro; Intel macOS 10.15 guest
metadata:
  author: local-user
  version: "2.0"
---

# macOS 10.15 VMware Controller

Control an **Intel macOS 10.15 (Catalina)** virtual machine in VMware Workstation Pro from a **Windows host**.

## Configuration & Credentials

- **VMX Path:** `D:\vm\macos-10.15-intel\macos.vmx` (same VM as `D:/vm/macos-10.15-intel/macos.vmx`; prefer backslashes on Windows)
- **Guest OS:** Intel `x86_64` macOS 10.15 (`darwin`), default shell `/bin/zsh`
- **Credentials:** Read from environment variables (supports either naming convention):
  - Username: `$env:MACOS_VM_USER` or `$env:VM_MACOS_USER`
  - Password: `$env:MACOS_VM_PASS` or `$env:VM_MACOS_PASS`
  - Never hardcode plaintext passwords into this file or print them in logs. If unset and needed, ask the user once.

Initialize these helper variables at the start of a PowerShell session:

```powershell
$VMX   = "D:\vm\macos-10.15-intel\macos.vmx"
$VMRUN = if (Get-Command vmrun -ErrorAction SilentlyContinue) { "vmrun" } else { "C:\Program Files\VMware\VMware Workstation\vmrun.exe" }
$USER  = if ($env:MACOS_VM_USER) { $env:MACOS_VM_USER } else { $env:VM_MACOS_USER }
$PASS  = if ($env:MACOS_VM_PASS) { $env:MACOS_VM_PASS } else { $env:VM_MACOS_PASS }
```

---

## Architecture: Two-Tier Execution

1. **Control Plane (`vmrun`):** Power state, snapshots, guest IP discovery, and offline file/command fallback.
2. **Execution Plane (`ssh` primary, `vmrun` fallback):**
   - **Important:** `vmrun runProgramInGuest` and `vmrun runScriptInGuest` do **not** return `stdout`, `stderr`, or command exit codes to the host terminal.
   - **Always prefer `ssh`** for real-time `stdout`/`stderr`, exit codes, and `scp`.
   - **Use `vmrun` fallback** (redirecting output to `/tmp` + `CopyFileFromGuestToHost`) only when SSH is unreachable or needs to be bootstrapped.

---

## 1. Power Operations & IP Discovery

Always check `vmrun -T ws list` before booting. Note that `-T ws` flags go **before** the subcommand.

```powershell
# List running VMs
$running = & $VMRUN -T ws list

# Start headless (use 'gui' instead if VMware Tools hangs or macOS TCC popups appear)
if (-not ($running -match "macos-10\.15-intel[/\\]macos\.vmx")) {
    & $VMRUN -T ws start $VMX nogui
}

# Wait for VMware Tools to report guest IP
$MAC_IP = (& $VMRUN -T ws getGuestIPAddress $VMX -wait).Trim()
```

### Other Lifecycle Commands

```powershell
& $VMRUN -T ws stop $VMX soft      # Graceful macOS shutdown (default)
& $VMRUN -T ws stop $VMX hard      # Force power-off (emergency only)
& $VMRUN -T ws suspend $VMX soft   # Suspend VM state to disk
& $VMRUN -T ws reset $VMX soft     # Graceful reboot
```

---

## 2. Running macOS CLI Commands (Primary: SSH)

Test key-based SSH first with `BatchMode=yes` so it never hangs waiting for a password:

```powershell
ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "${USER}@${MAC_IP}" "/bin/zsh -l -c 'uname -a && sw_vers'"
```

### Safe Multi-Line Execution (Avoids Quoting Bugs)

Pipe LF-normalized scripts via stdin to `/bin/zsh -s`:

```powershell
$script = @'
set -euo pipefail
export PATH="/usr/local/bin:/usr/local/sbin:$PATH"
cd ~
which brew || true
'@ -replace "`r`n", "`n"

$script | ssh -o BatchMode=yes "${USER}@${MAC_IP}" "/bin/zsh -s"
```

### macOS 10.15 Intel Shell Rules
1. **Default shell is `/bin/zsh`** (Catalina switched from bash to zsh).
2. **Homebrew `PATH`:** Non-interactive shells on Intel macOS often miss `/usr/local/bin`. Always use `/bin/zsh -l` or export `PATH="/usr/local/bin:/usr/local/sbin:$PATH"`.
3. **Line Endings:** Always convert Windows CRLF (`\r\n`) to LF (`\n`) before piping or copying scripts to macOS.

---

## 3. Running Commands via `vmrun` (Fallback When SSH Is Unavailable)

Because `vmrun` returns no `stdout`/`stderr`, redirect output and exit code to a `/tmp` file, pull it back with `CopyFileFromGuestToHost`, and clean up with `deleteFileInGuest`. Auth flags (`-T ws -gu ... -gp ...`) **must** precede the subcommand.

### Option A: Quick One-Liner via `runScriptInGuest`
`runScriptInGuest` takes `<interpreter path> <script text>` directly (no upload step needed):

```powershell
$id       = [guid]::NewGuid().ToString("N").Substring(0, 8)
$guestOut = "/tmp/out_$id.txt"
$localOut = "$env:TEMP\mac_out_$id.txt"

& $VMRUN -T ws -gu $USER -gp $PASS runScriptInGuest $VMX /bin/zsh "export PATH=/usr/local/bin:/usr/local/sbin:`$PATH; sw_vers > $guestOut 2>&1; echo EXIT_CODE:`$? >> $guestOut"
& $VMRUN -T ws -gu $USER -gp $PASS CopyFileFromGuestToHost $VMX $guestOut $localOut
& $VMRUN -T ws -gu $USER -gp $PASS deleteFileInGuest $VMX $guestOut

Get-Content $localOut
Remove-Item $localOut -Force
```

### Option B: Complex/Multi-Line Scripts via `CopyFileFromHostToGuest` + `runProgramInGuest`
Avoids all Windows escaping issues:

```powershell
$id          = [guid]::NewGuid().ToString("N").Substring(0, 8)
$localScript = "$env:TEMP\mac_cmd_$id.sh"
$localOut    = "$env:TEMP\mac_out_$id.txt"
$guestScript = "/tmp/cmd_$id.sh"
$guestOut    = "/tmp/out_$id.txt"

$scriptBody = @"
#!/bin/zsh
export PATH="/usr/local/bin:/usr/local/sbin:`$PATH"
# --- COMMANDS START ---
sw_vers
uname -m
# --- COMMANDS END ---
echo "EXIT_CODE:`$?"
"@ -replace "`r`n", "`n"

[System.IO.File]::WriteAllText($localScript, $scriptBody, [System.Text.UTF8Encoding]::new($false))

& $VMRUN -T ws -gu $USER -gp $PASS CopyFileFromHostToGuest $VMX $localScript $guestScript
& $VMRUN -T ws -gu $USER -gp $PASS runProgramInGuest $VMX /bin/zsh -c "chmod +x $guestScript && $guestScript > $guestOut 2>&1"
& $VMRUN -T ws -gu $USER -gp $PASS CopyFileFromGuestToHost $VMX $guestOut $localOut
& $VMRUN -T ws -gu $USER -gp $PASS deleteFileInGuest $VMX $guestScript
& $VMRUN -T ws -gu $USER -gp $PASS deleteFileInGuest $VMX $guestOut

Get-Content $localOut
Remove-Item $localScript, $localOut -Force
```

---

## 4. First-Time SSH Bootstrap (If SSH Fails)

If SSH is disabled or key auth is not yet configured:

1. Ensure an SSH key exists on Windows (`$env:USERPROFILE\.ssh\id_ed25519.pub`); generate if missing:
   ```powershell
   if (-not (Test-Path "$env:USERPROFILE\.ssh\id_ed25519.pub")) {
       ssh-keygen -t ed25519 -N '""' -f "$env:USERPROFILE\.ssh\id_ed25519"
   }
   ```
2. Copy `id_ed25519.pub` to `/tmp/host_key.pub` with `CopyFileFromHostToGuest`, then run via `runScriptInGuest`:
   ```zsh
   mkdir -p ~/.ssh && chmod 700 ~/.ssh
   touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys
   grep -qxFf /tmp/host_key.pub ~/.ssh/authorized_keys || cat /tmp/host_key.pub >> ~/.ssh/authorized_keys
   rm -f /tmp/host_key.pub
   ```
3. Ensure Remote Login (`sshd`) is enabled in macOS. If `sudo systemsetup -setremotelogin on` is blocked by Catalina TCC/Full Disk Access without a TTY, ask the user once to toggle **System Preferences -> Sharing -> Remote Login** in the VM window.

---

## 5. File Transfers

**Primary (`scp` over SSH):**
```powershell
scp -r .\local-dir "${USER}@${MAC_IP}:~/work/local-dir"   # Host -> macOS
scp -r "${USER}@${MAC_IP}:~/work/artifacts" .\artifacts  # macOS -> Host
```

**Fallback (`vmrun` single files; `.tar.gz` directories first):**
```powershell
& $VMRUN -T ws -gu $USER -gp $PASS CopyFileFromHostToGuest $VMX "C:\temp\payload.tar.gz" "/tmp/payload.tar.gz"
& $VMRUN -T ws -gu $USER -gp $PASS CopyFileFromGuestToHost $VMX "/tmp/output.tar.gz" "C:\temp\output.tar.gz"
```

---

## 6. Snapshots

Always snapshot before installing system packages, altering `/Library`, or running risky/destructive tests:

```powershell
& $VMRUN -T ws listSnapshots $VMX showTree
& $VMRUN -T ws snapshot $VMX "pre-agent-task"
& $VMRUN -T ws revertToSnapshot $VMX "pre-agent-task"
& $VMRUN -T ws deleteSnapshot $VMX "pre-agent-task"
```

---

## Troubleshooting

- **`VMware Tools are not running` / `getGuestIPAddress` timeout:** Wait 20–30s after boot and retry, start with `gui` instead of `nogui`, or install/reinstall VMware Tools inside macOS (`VM -> Install VMware Tools`).
- **Authentication failed in `vmrun`:** Verify `$USER` (macOS short username, e.g., `whoami`, not Full Name) and `$PASS`.
- **`command not found` (`brew`, `python3`, `git`, `node`):** Ensure `/usr/local/bin` is prepended to `PATH` or invoke `/bin/zsh -l`.
- **`bad interpreter: /bin/zsh^M`:** File has Windows `\r\n` line endings; convert to `\n` before transfer.
- **macOS permission popup hang (TCC / Full Disk Access / Codesign):** Switch to `gui` mode (`vmrun -T ws start $VMX gui`) and have the user approve the prompt.
- **`vmrun` not recognized:** Use `"C:\Program Files\VMware\VMware Workstation\vmrun.exe"`.
