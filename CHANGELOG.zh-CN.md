# 更改日志

让 VMware Tools 剪贴板在 Wayland 会话下工作的所有重要变更。

## [1.0.0] - 2026-08-16

### open-vm-tools 补丁（master / 13.1.0，GTK4 构建）

**剪贴板（guest → host）**

- `copyPasteUIX11GTK4.cpp`：`GetLocalClipboard` 现在始终读取默认（CLIPBOARD）选择。旧的时间戳启发式可能选中 PRIMARY 选择，而它在 KWin Wayland 下永远为空/不可读，导致所有 guest→host 读取返回空。
- `copyPasteUIX11GTK4.cpp`：`CopyPasteSendText` 现在向 `CPClipboard_SetItem` 传入**字节**长度（`bytes()`）而非 UTF-8 字符数（`size()`）。字符数会在多字节文本（如中文）序列中间截断，UTF-8 校验失败并静默丢弃 guest→host 复制。
- `copyPasteCompatX11GTK4.c`：v1 路径同样始终读取默认剪贴板。

**文件（host → guest）**

- `dnd/dnd.h`：`DND_URI_LIST_PRE_KDE` 从 `"file:"` 改为 `"file://"`。单斜杠 scheme 产生 `file:/tmp/...` 这类 Dolphin/KUrlMimeData 无法解析的 URI，导致 KDE 下 host→guest 文件粘贴失败。

**Wayland 安全性 / 后端**

- `copyPasteDnDX11.cpp` 和 `desktopEvents/x11Lock.c`：GTK4 构建强制 X11 后端（`gdk_set_allowed_backends("x11")`）——GTK4 的 Wayland 剪贴板在 vmtoolsd 守护进程内不可靠（自持 offer 被忽略、PRIMARY 损坏）。X11 API 调用加显示类型检查；保留一个小型映射窗口维持数据设备活动。
- `desktopEvents/x11Lock.c`：Wayland 显示下跳过 X11 锁原子逻辑（`GDK_GET_XDISPLAY` 会读到垃圾值）。
- `dragDetWndX11GTK4.cpp`：用 `GDK_IS_X11_SURFACE` 保护仅限 X11 的 surface 调用（防止 Wayland surface 下崩溃）；Wayland 路径使用 uinput 模拟鼠标。
- `dndUIX11GTK4.cpp`：保护 `gdk_x11_display_get_default_group`；使 `UpdateWorkArea` 空安全。
- `pointer.cpp`：保护 `XQueryPointer`/`XWarpPointer` 免受 NULL X display 影响。

**Ubuntu 26.04（GCC 15 / glib 2.86）构建修复**

- `lib/rpcChannel/glib_stubs.c`：定义 stub 前 `#undef g_free`（glib ≥ 2.78 把 `g_free` 变成函数式宏）。
- GCC 15：构建时加 `-Wno-error=discarded-qualifiers` 等（见 README）。

### wl-clipboard

- 升级到 2.3.0：Ubuntu 26.04 自带 2.2.1，只支持 `wlr-data-control`（KWin 已移除）。2.3.0 支持 `ext-data-control-v1`，使 `wl-paste --watch` 可用。

### 剪贴板桥接守护进程

- 新增 `vmware-clipboard-bridge-watch.sh`：`wl-paste --watch` 把 Wayland 剪贴板镜像到 X11 CLIPBOARD，让 X11 后端的插件能看到原生 Wayland 应用的复制。
  - 文本 → `xclip` 默认目标。
  - `file:` URI 列表 → 幂等规范化为 `file:///` 并用 `xclip -t text/uri-list` 设置（修复了规范化回环：每次 X11↔Wayland 往返斜杠数递增的问题）。
  - 与当前 X11 CLIPBOARD 的内容去重防止回环（同时修复：去重读取改用 `text/uri-list`，正确处理不提供 `text/plain` 的多格式 owner）。

### 结果

- guest → host 文字：✓（原生 Wayland 应用）
- host → guest 文字：✓
- guest → host 文件：✓（Dolphin）
- host → guest 文件：✓
- 拖拽：✗（Wayland 协议限制；需使用 X11 会话）
