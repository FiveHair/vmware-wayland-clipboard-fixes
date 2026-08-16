# VMware Wayland Clipboard Fixes

Make VMware Tools clipboard integration fully work in a Wayland session
(guest↔host text and file copy/paste) on Ubuntu 26.04 + KDE Plasma Wayland.

- English: [README.md](README.md) | 中文: [README.zh-CN.md](README.zh-CN.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md) | [CHANGELOG.zh-CN.md](CHANGELOG.zh-CN.md)

## Background

VMware Tools' `vmusr` clipboard integration only supports the X11 backend
(via XWayland). In a Wayland session:

- **host → guest**: the plugin sets the X11 CLIPBOARD → KWin/XWayland mirrors
  it to Wayland → native apps can paste ✓
- **guest → host**: copies made by native Wayland apps (Konsole/Dolphin/
  Firefox) go to the Wayland clipboard, which the X11 plugin cannot see ✗

## Solution (three layers)

### 1. open-vm-tools source patch (`open-vm-tools-wayland-fixes.patch`)

Based on open-vm-tools master (13.1.0), built with GTK4. Fixes:

| File | Fix |
|---|---|
| `copyPasteDnDX11.cpp` | Force X11 backend for the GTK4 build (GTK4's Wayland clipboard is unreliable inside this daemon); guard X11 API calls |
| `desktopEvents/x11Lock.c` | Same X11-backend forcing; skip X11 lock on Wayland display |
| `copyPasteUIX11GTK4.cpp` | `GetLocalClipboard` always reads the default clipboard (the PRIMARY selection is permanently empty/unreadable on KWin Wayland); **`CopyPasteSendText` uses `bytes()` instead of `size()`** (character count truncated multi-byte UTF-8 mid-sequence, failing the UTF-8 validation and silently breaking guest→host copy of Chinese text) |
| `copyPasteCompatX11GTK4.c` | Always read the default clipboard |
| `dnd/dnd.h` | **`DND_URI_LIST_PRE_KDE` changed from `"file:"` to `"file://"`** (a single-slash URI cannot be parsed by Dolphin/KDE, breaking host→guest file paste) |
| `dragDetWndX11GTK4.cpp` | X11-surface guards (crash protection on Wayland surfaces) |
| `dndUIX11GTK4.cpp` | Guard `gdk_x11_display_get_default_group` |
| `pointer.cpp` | NULL guards on XQueryPointer/XWarpPointer |
| `lib/rpcChannel/glib_stubs.c` | glib ≥ 2.78 `g_free` macro conflict (`#undef g_free`) |

**Build** (Ubuntu 26.04, GCC 15 / glib 2.86 need these flags):

```bash
git clone https://github.com/vmware/open-vm-tools.git
cd open-vm-tools
autoreconf -i
./configure --prefix=/usr --libdir=/usr/lib/x86_64-linux-gnu --with-gtk4
make -j$(nproc) CFLAGS="-g -O2 -Wall -Werror -Wno-pointer-sign -Wno-unused-value \
  -fno-strict-aliasing -Wno-unknown-pragmas -Wno-uninitialized \
  -Wno-deprecated-declarations -Wno-unused-const-variable \
  -Wno-unused-but-set-variable -Wno-error=discarded-qualifiers \
  -Wno-error=incompatible-pointer-types -Wno-error=int-conversion \
  -Wno-error=unused-variable"
sudo make install
sudo chmod 4755 /usr/bin/vmware-user-suid-wrapper   # make install drops the setuid bit!
```

### 2. wl-clipboard upgrade to 2.3.0

Ubuntu 26.04 ships wl-clipboard 2.2.1, which only supports the
`wlr-data-control` protocol — a protocol KWin has removed. KWin provides
`ext-data-control-v1` instead, supported by wl-clipboard **2.3.0** onwards
(this makes `wl-paste --watch` work).

```bash
git clone https://github.com/bugaevc/wl-clipboard.git
cd wl-clipboard
meson setup build && ninja -C build
sudo ninja -C build install    # installs to /usr/local/bin (takes precedence)
```

### 3. Clipboard bridge daemon (`vmware-clipboard-bridge-watch.sh`)

`wl-paste --watch` (ext-data-control based; no window, never loses events)
monitors the Wayland clipboard and mirrors changes into the X11 CLIPBOARD so
the X11-backend plugin can see native Wayland app copies:

- **Text** → `xclip` default target
- **`file:` URI list** (Dolphin file copy) → idempotently normalized to
  `file:///`, set with `xclip -t text/uri-list` (Dolphin only accepts the
  standard URI form)
- **De-duplication**: skip if the content already equals the current X11
  CLIPBOARD (prevents X11↔Wayland echo loops)

Deploy:

```bash
cp vmware-clipboard-bridge-watch.sh ~/.local/bin/
chmod +x ~/.local/bin/vmware-clipboard-bridge-watch.sh
# Autostart: copy vmware-clipboard-bridge.desktop into ~/.config/autostart/
# and replace <USER_HOME> with your home directory.
```

## Result

| Feature | Status |
|---|---|
| guest → host text (native Wayland apps) | ✓ |
| host → guest text | ✓ |
| guest → host files (Dolphin) | ✓ |
| host → guest files | ✓ |
| Drag & drop | ✗ (Wayland protocol limitation; needs X11 session) |

## Notes

- Drag & drop cannot work in a Wayland session (VMware Tools relies on X11
  drag protocols; Wayland does not allow background DnD injection). Full
  solution: `sudo apt install plasma-workspace`, then choose the
  Plasma (X11) session at the login screen.
- The patch is based on open-vm-tools master (13.1.0), built with GTK4,
  replacing the distro 13.0.10 (GTK3) build. `apt upgrade` restores the
  distro version; rerun the build afterwards.
