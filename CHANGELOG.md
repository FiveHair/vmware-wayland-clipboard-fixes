# Changelog

All notable changes to make VMware Tools clipboard work in a Wayland session.

## [1.0.0] - 2026-08-16

### open-vm-tools patch (master / 13.1.0, GTK4 build)

**Clipboard (guest → host)**

- `copyPasteUIX11GTK4.cpp`: `GetLocalClipboard` now always reads the default
  (CLIPBOARD) selection. The old timestamp heuristic could pick the PRIMARY
  selection, which is permanently empty/unreadable on KWin Wayland, causing
  all guest→host reads to return empty.
- `copyPasteUIX11GTK4.cpp`: `CopyPasteSendText` now passes the **byte**
  length (`bytes()`) to `CPClipboard_SetItem` instead of the UTF-8 character
  count (`size()`). The character count truncated multi-byte text (e.g.
  Chinese) mid-sequence, failing the UTF-8 validation and silently dropping
  guest→host copies.
- `copyPasteCompatX11GTK4.c`: v1 path also always reads the default
  clipboard.

**Files (host → guest)**

- `dnd/dnd.h`: `DND_URI_LIST_PRE_KDE` changed from `"file:"` to `"file://"`.
  The single-slash scheme produced URIs like `file:/tmp/...` that Dolphin/
  KUrlMimeData cannot parse, breaking host→guest file paste on KDE.

**Wayland-safety / backend**

- `copyPasteDnDX11.cpp` and `desktopEvents/x11Lock.c`: the GTK4 build forces
  the X11 backend (`gdk_set_allowed_backends("x11")`) — GTK4's Wayland
  clipboard is unreliable inside the vmtoolsd daemon (self-owned offers are
  ignored, PRIMARY is broken). X11 API calls are guarded by display-type
  checks; a tiny mapped window keeps the data device active.
- `desktopEvents/x11Lock.c`: skip the X11 lock-atom logic on Wayland
  displays (GDK_GET_XDISPLAY would read garbage).
- `dragDetWndX11GTK4.cpp`: guard X11-only surface calls with
  `GDK_IS_X11_SURFACE` (prevent crashes on Wayland surfaces); Wayland path
  uses the uinput fake-mouse for mouse simulation.
- `dndUIX11GTK4.cpp`: guard `gdk_x11_display_get_default_group`; make
  `UpdateWorkArea` NULL-safe.
- `pointer.cpp`: guard `XQueryPointer`/`XWarpPointer` against a NULL X
  display.

**Build fixes for Ubuntu 26.04 (GCC 15 / glib 2.86)**

- `lib/rpcChannel/glib_stubs.c`: `#undef g_free` before defining the stub
  (glib ≥ 2.78 turns `g_free` into a function-like macro).
- GCC 15: build with `-Wno-error=discarded-qualifiers` etc. (see README).

### wl-clipboard

- Upgraded to 2.3.0: Ubuntu 26.04 ships 2.2.1, which only supports
  `wlr-data-control` (removed by KWin). 2.3.0 supports
  `ext-data-control-v1`, enabling `wl-paste --watch`.

### Clipboard bridge daemon

- New `vmware-clipboard-bridge-watch.sh`: `wl-paste --watch` mirrors the
  Wayland clipboard into the X11 CLIPBOARD so the X11-backend plugin can see
  native Wayland app copies.
  - Text → `xclip` default target.
  - `file:` URI lists → idempotently normalized to `file:///` and set with
    `xclip -t text/uri-list` (fixes a normalization echo-loop where the
    slash count grew on every X11↔Wayland round trip).
  - Content de-duplication against the current X11 CLIPBOARD prevents echo
    loops (also fixed: the de-dup read now uses `text/uri-list` so
    multi-format owners without `text/plain` are handled correctly).

### Result

- guest → host text: ✓ (native Wayland apps)
- host → guest text: ✓
- guest → host files: ✓ (Dolphin)
- host → guest files: ✓
- Drag & drop: ✗ (Wayland protocol limitation; use an X11 session)
