# agy-jump (pure Blood)

Use **Antigravity CLI (`agy`)** from your `ssh jump` host while all API/LLM requests, OAuth credentials, and the `agy` binary itself stay on this machine — and all **files, edits, git repos, and shell commands** run live on `ssh jump`.

Written 100% in **Blood (`0.0.28`)** with an in-process pure-Blood Linux `/dev/fuse` kernel protocol server (no Python, no C source files, no `libfuse3-dev`). Inspired by [`oshinop/claudette`](https://github.com/oshinop/claudette), tailored specifically for Antigravity CLI's native hooks + FUSE + `bwrap`.

## How it works

```
┌────────────────────────────────────────┐          ssh -R (127.0.0.1:47891)          ┌───────────────────────────────────────┐
│  Remote SSH host (e.g. ssh jump)       │ ◄════════════════════════════════════════► │  Local machine (agy signed in)        │
│                                        │      Multiplexed binary framed TCP +       │                                       │
│  ~/.local/bin/agy  (native Blood ELF,  │      256-bit shared token handshake        │  agy-jump-host (native Blood ELF)     │
│                     GLIBC <= 2.34)     │                                            │   ├─ PTY / pipes <-> bwrap + agy CLI  │
│   ├─ Raw TTY / stdio + resize polling  │ ─────────────────────────────────────────► │   ├─ In-process /dev/fuse server      │
│   ├─ Local FS RPC worker pool          │ ◄───────────────────────────────────────── │   └─ agy-jump-hook + agy-jump-exec    │
│   └─ Local bash exec + process groups  │ ◄───────────────────────────────────────── │        └─ All Google API traffic      │
│                                        │                                            │           leaves ONLY from here!      │
│  (No agy install, no Python, no VPN!)  │                                            │                                       │
└────────────────────────────────────────┘                                            └───────────────────────────────────────┘
```

### Architecture & Blood modules
- [`package.blood`](package.blood) — Blood `0.0.28` manifest (`pty`, `regex`, direct POSIX FFI symbols)
- [`main.blood`](main.blood) — Multi-call host entrypoint (`agy-jump-host`, `agy-jump-hook`, `agy-jump-exec`, `agy`)
- [`client_entry.blood`](client_entry.blood) — Portable standalone jump client entrypoint (`GLIBC <= 2.34`, ~726 KB stripped ELF)
- [`posix.blood`](posix.blood) — Safe FFI layer for Linux x86_64 POSIX syscalls + `SCM_RIGHTS` fd passing
- [`proto.blood`](proto.blood) — 9-byte big-endian multiplexed framing, blob pack/unpack, constant-time token compare
- [`perms.blood`](perms.blood) — Remote/local path mapping + native Antigravity `command(...)` `Deny > Ask > Allow` + `regex:` evaluator
- [`fuse_dev.blood`](fuse_dev.blood) — Pure-Blood Linux `/dev/fuse` protocol server (ABI 7.31) via `fusermount3`, with virtual in-memory `.agents/hooks.json` overlay and absolute symlink rewriting
- [`hook.blood`](hook.blood) — `SessionStart` / `PreToolUse` / `PostToolUse` hook handler
- [`exec_proxy.blood`](exec_proxy.blood) — Remote `run_command` streaming proxy (`exec.sock`) with signal forwarding
- [`host.blood`](host.blood) — Host daemon, reverse SSH tunnel supervisor, `bwrap` workspace isolation, `pty` interactive TUI & piped modes, `install-jump`, `doctor`, `status`
- [`client.blood`](client.blood) — Remote jump client (FS RPC workers, concurrent bash exec workers, raw TTY + resize)
- [`proto_tests.blood`](proto_tests.blood) — Native `blood test` unit test suite
- [`e2e.blood`](e2e.blood) — Pure-Blood live end-to-end test suite (`agy-jump e2e`)

### Key design highlights
- **Zero Antigravity install, zero Python, and zero internet access needed on `jump`**: `jump` only runs a single native stripped ELF binary (`~/.local/bin/agy`, requiring only `GLIBC <= 2.34`). Uses an outbound reverse SSH tunnel `ssh -R` from your main machine.
- **Native Antigravity file tools + `@` mentions + `/diff`**: The in-process pure-Blood `/dev/fuse` server mounts `jump`'s working directory and root filesystem live over the bridge, isolated per-session via `bwrap` at a stable workspace path (so `agy -c` / `agy --resume` work across sessions).
- **Zero repo pollution**: The bridge injects its `SessionStart`/`PreToolUse`/`PostToolUse` hooks via an in-memory FUSE overlay on `.agents/hooks.json` (merging with any real `.agents/hooks.json` in your repo), so `git status` on `jump` stays 100% clean.
- **Native `run_command` + permissions**: `PreToolUse` evaluates Antigravity `permissions.deny > ask > allow` on the original command before rewriting `run_command` to execute transparently on `jump` via `agy-jump-exec` with `BypassSandbox: true`.

## Build, Test & Install

```bash
blood check && blood test && blood lint
./install.sh                            # defaults to SSH host 'jump', port 47891
# or a custom host / multiple remote hosts simultaneously (comma-separated):
./install.sh user@remote-host 47891
./install.sh host1,user@host2 47891
```

## Usage (from `ssh jump`)

```bash
ssh jump
cd ~/your-project

agy                                    # Full interactive Antigravity TUI
agy -p "What files are in this dir?"   # Headless print mode
agy --model gemini-4-neon-high         # Any standard agy flag works
agy -c                                 # Continue last conversation for this jump folder
agy --mode accept-edits                # Execution mode
agy --dangerously-skip-permissions     # Auto-approve tools
agy models                             # Passthrough subcommands (fast, no mount)

# Bridge meta-commands:
agy +doctor                            # Verify tunnel, host auth, and environment
agy +status                            # Show active sessions & bridge info
agy +version                           # Show bridge and host agy versions
agy +help                              # Show bridge help
```

## Management (on this machine)

```bash
agy-jump-host doctor                   # Full local + tunnel + jump health check
agy-jump-host status                   # systemd --user service status
systemctl --user restart agy-jump-host # Restart host daemon + SSH tunnel
journalctl --user -u agy-jump-host -f  # Live bridge logs
agy-jump-host install-jump             # Re-deploy client binary & token to jump
```
