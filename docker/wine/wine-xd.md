# Building and running XD / Qt Windows projects under Wine

Companion to [`wine.md`](wine.md) (which covers the image itself and `wine.sh`).
This file is about the **XD workflow**: `run-xd.sh` cross-builds the XD framework
and `.pro` projects to Windows and runs their tests under Wine; `debug-xd.sh`
opens a debug console over a produced `.exe`. Everything runs inside the
`agent-tools:wine-mingw` image, so prefix commands with `DOCKER="sudo docker"`
(Docker needs sudo here). The scripts live beside this file in
`~/AGENT-tools/docker/wine/`.

## Example commands

Worked with **`client-windows`** (a Qt/XD app in `~/projects/vpnbackend`), in the
order you need them -- each step depends on the ones before it.

Build the Wine + MinGW toolchain image once (the environment everything else runs in):

```sh
DOCKER="sudo docker" ~/AGENT-tools/docker/wine/wine.sh --mingw
```

Build the XD framework itself -- client-windows links XD's Windows Qt DLLs, so a MinGW XD must exist first:

```sh
DOCKER="sudo docker" ~/AGENT-tools/docker/wine/run-xd.sh
```

Build the Rust `shoes` Xray engine for the GNU (MinGW) ABI on the host -- client-windows links it, and a windows-*msvc* build cannot (one-time; the `.a` is picked up via the mounted tree):

```sh
cd ~/projects/vpnbackend/xray/shoes && \
CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-gcc \
CC_x86_64_pc_windows_gnu=x86_64-w64-mingw32-gcc \
AR_x86_64_pc_windows_gnu=x86_64-w64-mingw32-ar \
cargo build --release --lib --target x86_64-pc-windows-gnu
```

Build client-windows and run its whole QtTest suite under Wine (`--test` builds, then runs `make check` with `TESTRUNNER=wine`):

```sh
DOCKER="sudo docker" ~/AGENT-tools/docker/wine/run-xd.sh \
    --project ~/projects/vpnbackend/client-windows/client-windows.pro --test
```

Run the client-windows app itself under Wine in a debug console -- `--debug=<rel.pro>` targets that project's exe (here the `xkalq-vpn` app, relative to the `--project` dir); type `cont` to let it run, `bt all` to inspect a hang:

```sh
DOCKER="sudo docker" ~/AGENT-tools/docker/wine/debug-xd.sh \
    --debug=src/xkalq.pro \
    --project ~/projects/vpnbackend/client-windows/client-windows.pro
```
