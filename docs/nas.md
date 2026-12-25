# 在 NAS 或 N100 上安装 everNVR

everNVR 把录像和手机界面打包在一个免费容器里。支持有 Docker Compose 的 64 位 x86 和 ARM Linux 主机。安装前，让录像主机、摄像头和手机连接同一个可互访的局域网。

## 1. 导入项目

下载发行版的 `compose.yaml`，新建名为 `evernvr` 的项目并启动。保持默认配置即可使用 Docker 数据卷。若界面提供 YAML 编辑器，粘贴整份文件即可。

| 主机 | 安装入口 |
| --- | --- |
| 飞牛 fnOS | Docker → Compose → 新建项目 |
| 群晖 DSM | Container Manager → 项目 → 新增。[群晖项目说明](https://kb.synology.com/en-global/DSM/help/ContainerManager/docker_project) |
| 威联通 QTS／QuTS hero | Container Station → 应用程序 → 创建。[威联通安装说明](https://www.qnap.com/en-as/how-to/tutorial/article/how-to-use-container-station-3) |
| OMV／闲置 N100 | OMV Compose 界面，或在文件所在目录运行 `docker compose up -d`。N100 使用已安装 Docker Compose 的 Linux。 |

如果 NAS 无法访问镜像仓库，用电脑下载对应架构的 `evernvr-amd64.tar.gz` 或 `evernvr-arm64.tar.gz`，在 NAS 导入镜像后启动项目。命令行可用 `docker load -i evernvr-amd64.tar.gz`。

## 2. 配对手机

在 NAS 的容器列表打开 **everNVR 日志**，复制配对码。手机浏览器打开 `http://NAS的局域网IP:8787/`，点「配对录像主机」。手机首次打开主屏幕入口时，浏览器可能要求再配对一次。

- iPhone 从 Safari 的「分享」菜单添加到主屏幕，按系统提示选择「作为网页 App 打开」。[Apple 安装说明](https://support.apple.com/guide/iphone/iphea86e5236/ios)
- Android 从浏览器菜单添加快捷方式。完整的 PWA 安装提示需要浏览器信任的 HTTPS。[PWA 安装条件](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable)

默认地址使用局域网 HTTP。请在可信网络中使用，保持路由器的公网端口转发关闭。

## 3. 添加摄像头

1. 在摄像头设置启用 ONVIF。点「搜索摄像头」，选设备，输入 ONVIF 账号密码。
2. 点「读取码流」。界面填入推荐码流和凭据，确认名称后点「添加并启用录像」。ONVIF 与 RTSP 使用不同账号时，在录像表单修改账号。已有 RTSP 地址时，可直接填写。
3. 点「查看实时预览」。录像生成后，可按日期回放和下载。为提高手机播放兼容性，优先选择 H.264。

搜索走同网段组播。搜不到设备时，手动输入摄像头的局域网 IP 或 RTSP 地址。首版的告警页读取已配置的 Moonfire 移动信号。

## 存储与更新

默认数据卷包含录像、数据库和配对密钥。升级时保持 Compose 项目名和数据卷，停止容器后备份数据卷，再导入新版 Compose。删除卷会移除其中的数据。请确认 Docker 数据所在磁盘有足够的录像空间。

服务默认使用主机网络来发现 ONVIF。若 8787 已被占用，可在服务的 Compose 配置内覆盖 `command`，把下方端口改为所需值。

```yaml
command: ["host", "-data", "/data", "-listen", "0.0.0.0", "-nas", "-port", "18787"]
```

已有浏览器信任的 IP 证书时，可按只读方式挂载证书文件，并在 `command` 追加 `-tls-cert` 与 `-tls-key`，再使用匹配证书的局域网 IP 访问 HTTPS。

## 从源码构建

```sh
docker build -t ghcr.io/cosmicwalter/evernvr:0.7.1 .
docker compose up -d
```
