# VMware Wayland 剪贴板修复

让 VMware Tools 的剪贴板集成在 Wayland 会话下完整工作（guest↔host 文字和文件双向复制），适用于 Ubuntu 26.04 + KDE Plasma Wayland。

- English: [README.md](README.md) | 中文: [README.zh-CN.md](README.zh-CN.md)
- 更改日志: [CHANGELOG.md](CHANGELOG.md) | [CHANGELOG.zh-CN.md](CHANGELOG.zh-CN.md)

## 背景

VMware Tools 的 `vmusr` 剪贴板集成只支持 X11 后端（经 XWayland）。在 Wayland 会话下：

- **host → guest**：插件设置 X11 CLIPBOARD → KWin/XWayland 镜像到 Wayland → 原生应用可粘贴 ✓
- **guest → host**：原生 Wayland 应用（Konsole/Dolphin/Firefox）的复制进入 Wayland 剪贴板，X11 插件看不到 ✗

## 解决方案（三层）

### 1. open-vm-tools 源码补丁（`open-vm-tools-wayland-fixes.patch`）

基于 open-vm-tools master（13.1.0），以 GTK4 构建。修复内容：

| 文件 | 修复 |
|---|---|
| `copyPasteDnDX11.cpp` | GTK4 构建强制 X11 后端（GTK4 的 Wayland 剪贴板在该守护进程内不可靠）；X11 API 调用加显示类型保护 |
| `desktopEvents/x11Lock.c` | 同上强制 X11；Wayland display 下跳过 X11 锁 |
| `copyPasteUIX11GTK4.cpp` | `GetLocalClipboard` 始终读默认剪贴板（KWin Wayland 下 PRIMARY selection 永远为空/不可读）；**`CopyPasteSendText` 改用 `bytes()` 而非 `size()`**（字符数会在多字节 UTF-8 序列中间截断，UTF-8 校验失败导致中文 guest→host 复制静默失败） |
| `copyPasteCompatX11GTK4.c` | 始终读默认剪贴板 |
| `dnd/dnd.h` | **`DND_URI_LIST_PRE_KDE` 从 `"file:"` 改为 `"file://"`**（单斜杠 URI 无法被 Dolphin/KDE 解析，host→guest 文件粘贴失败） |
| `dragDetWndX11GTK4.cpp` | X11 surface 守卫（Wayland surface 下崩溃保护） |
| `dndUIX11GTK4.cpp` | 保护 `gdk_x11_display_get_default_group` |
| `pointer.cpp` | XQueryPointer/XWarpPointer NULL 保护 |
| `lib/rpcChannel/glib_stubs.c` | glib ≥ 2.78 `g_free` 宏冲突（`#undef g_free`） |

**构建**（Ubuntu 26.04，GCC 15 / glib 2.86 需要以下参数）：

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
sudo chmod 4755 /usr/bin/vmware-user-suid-wrapper   # make install 会丢失 setuid 位！
```

### 2. wl-clipboard 升级到 2.3.0

Ubuntu 26.04 的 wl-clipboard 2.2.1 只支持 `wlr-data-control` 协议——KWin 已移除该协议。KWin 提供 `ext-data-control-v1`，wl-clipboard **2.3.0** 起支持（使 `wl-paste --watch` 可用）。

```bash
git clone https://github.com/bugaevc/wl-clipboard.git
cd wl-clipboard
meson setup build && ninja -C build
sudo ninja -C build install    # 安装到 /usr/local/bin（优先于系统 2.2.1）
```

### 3. 剪贴板桥接守护进程（`vmware-clipboard-bridge-watch.sh`）

`wl-paste --watch`（基于 ext-data-control；无窗口、永不失效）监控 Wayland 剪贴板，变化时镜像到 X11 CLIPBOARD，让 X11 后端的插件能看到原生 Wayland 应用的复制：

- **文本** → `xclip` 默认目标
- **`file:` URI 列表**（Dolphin 复制文件）→ 幂等规范化为 `file:///` 后用 `xclip -t text/uri-list`（Dolphin 只认标准 URI）
- **去重**：内容与当前 X11 CLIPBOARD 相同则跳过（防 X11↔Wayland 回环）

部署：

```bash
cp vmware-clipboard-bridge-watch.sh ~/.local/bin/
chmod +x ~/.local/bin/vmware-clipboard-bridge-watch.sh
# 自启动：复制 vmware-clipboard-bridge.desktop 到 ~/.config/autostart/ 并替换 <USER_HOME>
```

## 最终效果

| 功能 | 状态 |
|---|---|
| guest → host 文字（原生 Wayland 应用） | ✓ |
| host → guest 文字 | ✓ |
| guest → host 文件（Dolphin） | ✓ |
| host → guest 文件 | ✓ |
| 拖拽 | ✗（Wayland 协议限制，需 X11 会话） |

## 备注

- 拖拽在 Wayland 会话下无法工作（VMware Tools 依赖 X11 拖拽协议，Wayland 不允许后台注入 DnD）。完整方案：`sudo apt install plasma-workspace` 后登录界面选择 Plasma (X11) 会话。
- 补丁基于 open-vm-tools master (13.1.0)，以 GTK4 构建替换发行版 13.0.10（GTK3）。`apt upgrade` 会还原为发行版版本，需要重跑构建。
