# everNVR 桌面录像主机

录像主机管理一套 Moonfire v0.7.33。首次运行会创建索引数据库并注册录像目录。配对后可在本机设置页搜索 ONVIF 设备、选择码流并启用录像。保存新摄像头时，everNVR 会短暂重启其管理的录像服务。

## 构建与安装

在目标架构上准备 Go、Rust 1.91 或更新版本、C/C++ 编译器和 Git，再运行 `./packaging/build-host.sh dist/host`。配套 Moonfire 的修改在 `packaging/moonfire/recording-dir.patch`，构建固定到上游 v0.7.33 的提交。首次构建需要访问上游源码和依赖。

| 系统 | 构建及安装 |
| --- | --- |
| Debian 12／13、Ubuntu 22.04／24.04 | 安装 `dpkg-dev`。运行 `./packaging/linux/package.sh deb dist/host dist 0.6.0`，用 `apt install ./dist/evernvr_0.6.0_amd64.deb` 安装。ARM64 使用对应文件。运行 `sudo evernvr-setup [绝对录像目录]`。 |
| RHEL／Rocky／AlmaLinux 9 | 安装 `rpm-build`。运行 `./packaging/linux/package.sh rpm dist/host dist 0.6.0`，用 `dnf install ./dist/evernvr-0.6.0-1.x86_64.rpm` 安装。ARM64 使用对应文件。运行 `sudo evernvr-setup [绝对录像目录]`。 |
| macOS 14+ | 运行 `./packaging/macos/package.sh dist/host dist 0.6.0`，安装生成的本架构 PKG。以桌面用户运行 `evernvr-setup [绝对录像目录]`。源码生成的包为未签名的开发包。 |
| Windows 11 x64／ARM64 | 在对应 Linux 架构上构建 Moonfire 和 everNVR，将两份 `dist/host` 内容分别放在 `packaging/windows/payload/amd64` 和 `packaging/windows/payload/arm64`。在 Windows 用 Inno Setup 6.5+ 编译 `packaging/windows/evernvr.iss`。安装后从开始菜单打开 everNVR，按提示启用 WSL2、选择录像磁盘位置。启用 WSL2 后如需重启，重新从开始菜单进入。 |

Linux 安装后通过 systemd 在开机时启动，macOS 和 Windows 在用户登录后启动。打开安装程序提示的本机网页，输入配对码。手机浏览器的跨设备配对需要另行支持。

升级已有安装前，先停止原桥接和录像服务。要接管手工部署，保留数据库目录和原录像路径，以能访问旧数据的账号运行 `evernvr host -data <包含原 db 的绝对目录> -moonfire-bin <配套 Moonfire>`。可将原配对文件以仅当前用户可读的权限放在该目录内，命名为 `pairing`。配套初始化程序保留已有的录像目录登记。卸载时保留数据目录。macOS 在移除程序之前，用 `launchctl bootout gui/$(id -u)/io.evernvr.host` 停止启动项，再删除对应的 LaunchAgent 文件。

平台列表是发行验收目标。源码构建、成功安装、登录或重启后恢复录像、保留旧数据分别验证。厂商 SDK 需要与平台架构和摄像头固件匹配。
