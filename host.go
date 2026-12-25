package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"strconv"
	"sync"
	"syscall"
	"time"
)

type hostSettings struct {
	Data       string
	Recordings string
}

type managedHost struct {
	mu      sync.Mutex
	bin     string
	config  string
	process *exec.Cmd
	done    chan struct{}
	b       *bridge
	folders []recordingFolder
}

func (h *managedHost) start(ctx context.Context) error {
	h.process = exec.Command(h.bin, "run", "--config", h.config)
	// Moonfire logs can include user-entered camera addresses.
	if err := h.process.Start(); err != nil {
		h.process = nil
		return errors.New("无法启动 Moonfire")
	}
	h.done = make(chan struct{})
	go func(process *exec.Cmd, done chan struct{}) {
		process.Wait()
		close(done)
	}(h.process, h.done)
	wait, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	tick := time.NewTicker(100 * time.Millisecond)
	defer tick.Stop()
	for {
		select {
		case <-h.done:
			return errors.New("Moonfire 无法读取录像配置。请确认旧录像服务已停止，且录像目录可用")
		case <-wait.Done():
			return errors.New("Moonfire 启动超时")
		case <-tick.C:
			target := h.b.requestURL("/api/", nil)
			req, _ := http.NewRequestWithContext(wait, http.MethodGet, target.String(), nil)
			if response, err := h.b.client.Do(req); err == nil {
				response.Body.Close()
				if response.StatusCode == http.StatusOK {
					return nil
				}
			}
		}
	}
}

func (h *managedHost) stop() {
	if h.process == nil {
		return
	}
	h.process.Process.Signal(syscall.SIGTERM)
	timer := time.NewTimer(15 * time.Second)
	defer timer.Stop()
	select {
	case <-h.done:
	case <-timer.C:
		h.process.Process.Kill()
		<-h.done
	}
	h.process = nil
}

func (h *managedHost) addCamera(ctx context.Context, form cameraSetupForm) error {
	h.mu.Lock()
	defer h.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return err
	}
	h.stop()
	write, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	err := h.b.setup.create(write, form)
	cancel()
	if restart := h.start(context.Background()); restart != nil {
		h.stop()
		return errors.New("Moonfire 重启失败，请检查录像服务状态后刷新设备列表")
	}
	return err
}

func runPairingCode(args []string) error {
	flags := flag.NewFlagSet("pairing-code", flag.ContinueOnError)
	data := flags.String("data", "", "录像主机数据目录")
	if err := flags.Parse(args); err != nil {
		return err
	}
	if *data == "" {
		return errors.New("请指定录像主机数据目录")
	}
	value, err := readPrivate(filepath.Join(*data, "pairing"))
	if err != nil {
		return errors.New("请先启动录像主机并用有权限的账号查看配对码")
	}
	fmt.Println(value)
	return nil
}

func runHost(args []string) error {
	if runtime.GOOS == "windows" {
		return errors.New("请在 everNVR 的 WSL2 环境中运行录像主机")
	}
	flags := flag.NewFlagSet("host", flag.ContinueOnError)
	settingsFile := flags.String("settings", "", "包含 data 与 recordings 的 JSON")
	data := flags.String("data", "", "录像主机数据目录")
	recordings := flags.String("recordings", "", "录像目录，默认放在数据目录内")
	moonfire := flags.String("moonfire-bin", "moonfire-nvr", "配套 Moonfire 录像程序")
	listen := flags.String("listen", "127.0.0.1", "监听 IP")
	nas := flags.Bool("nas", false, "启用 NAS 局域网控制台和手机配对")
	tlsCert := flags.String("tls-cert", "", "NAS 控制台的 TLS 证书")
	tlsKey := flags.String("tls-key", "", "NAS 控制台的 TLS 私钥")
	port := flags.Int("port", 8787, "本机控制台端口")
	if err := flags.Parse(args); err != nil {
		return err
	}
	settings := hostSettings{Data: *data, Recordings: *recordings}
	if *settingsFile != "" {
		content, err := os.ReadFile(*settingsFile)
		if err != nil || json.Unmarshal(content, &settings) != nil {
			return errors.New("录像主机配置无效")
		}
	}
	if !filepath.IsAbs(settings.Data) || *port < 1 || *port > 65535 {
		return errors.New("请指定绝对数据目录和有效的本机端口")
	}
	if settings.Recordings == "" {
		settings.Recordings = filepath.Join(settings.Data, "recordings")
	}
	if net.ParseIP(*listen) == nil || (!*nas && *listen != "127.0.0.1") {
		return errors.New("请指定有效的监听 IP。启用局域网访问需要 -nas")
	}
	if (*tlsCert == "") != (*tlsKey == "") || (*tlsCert != "" && !*nas) {
		return errors.New("NAS HTTPS 需要同时指定 TLS 证书和私钥")
	}
	if !filepath.IsAbs(settings.Recordings) {
		return errors.New("请指定绝对录像目录")
	}
	binary, err := exec.LookPath(*moonfire)
	if err != nil {
		return errors.New("找不到配套 Moonfire 程序")
	}
	if _, err := exec.LookPath("sqlite3"); err != nil {
		return errors.New("录像主机需要 sqlite3")
	}
	if err := os.MkdirAll(settings.Data, 0700); err != nil {
		return errors.New("无法创建录像主机数据目录")
	}
	database := filepath.Join(settings.Data, "db")
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	address := net.JoinHostPort(*listen, strconv.Itoa(*port))
	listener, err := net.Listen("tcp", address)
	if err != nil {
		return errors.New("控制台端口已被占用，请先停止旧版桥接")
	}
	defer listener.Close()
	initCtx, cancel := context.WithTimeout(ctx, 60*time.Second)
	cmd := exec.CommandContext(initCtx, binary, "init", "--db-dir="+database, "--recordings-dir="+settings.Recordings)
	initErr := cmd.Run()
	cancel()
	if initErr != nil {
		return errors.New("无法初始化录像目录。请确认目录可写、Moonfire 版本正确且旧录像服务已停止")
	}

	temp, err := os.MkdirTemp("/tmp", "evernvr-")
	if err != nil {
		return errors.New("无法创建私有服务目录")
	}
	defer os.RemoveAll(temp)
	socket := filepath.Join(temp, "nvr.sock")
	config := filepath.Join(temp, "moonfire.toml")
	// A private Unix socket keeps the raw Moonfire API inside the appliance.
	content := fmt.Sprintf("dbDir = %q\nuiDir = %q\n[[binds]]\nunix = %q\nallowUnauthenticatedPermissions = { viewVideo = true }\n",
		database, temp, socket)
	if err := os.WriteFile(config, []byte(content), 0600); err != nil {
		return errors.New("无法保存录像服务配置")
	}
	b, err := newBridge(address, "unix:"+socket, "")
	if err != nil {
		return err
	}
	b.nas = *nas
	b.setup, err = openCameraSetup(database, binary)
	if err != nil {
		return err
	}
	b.token, err = persistentToken(filepath.Join(settings.Data, "pairing"), b.token)
	if err != nil {
		return err
	}
	h := &managedHost{bin: binary, config: config, b: b}
	h.folders, err = b.setup.folders(ctx)
	if err != nil {
		return err
	}
	b.managed = h
	defer func() {
		h.mu.Lock()
		h.stop()
		h.mu.Unlock()
	}()
	if err := h.start(ctx); err != nil {
		return err
	}
	server := &http.Server{Handler: b, ReadHeaderTimeout: 5 * time.Second, IdleTimeout: 30 * time.Second}
	failed := make(chan error, 1)
	go func() {
		if *tlsCert != "" {
			failed <- server.ServeTLS(listener, *tlsCert, *tlsKey)
			return
		}
		failed <- server.Serve(listener)
	}()
	defer server.Close()
	if *nas {
		scheme := "http"
		if *tlsCert != "" {
			scheme = "https"
		}
		fmt.Printf("手机连接同一个 Wi-Fi 后，在浏览器打开 %s://NAS局域网IP:%d/\n配对码：%s\n", scheme, *port, b.token)
	} else {
		fmt.Printf("everNVR 正在运行 · http://%s/#devices\n", address)
	}
	tick := time.NewTicker(2 * time.Second)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case <-failed:
			return errors.New("本机控制台已停止")
		case <-tick.C:
			if !h.mu.TryLock() {
				continue
			}
			active := h.process != nil
			if active {
				select {
				case <-h.done:
					active = false
				default:
				}
			}
			h.mu.Unlock()
			if !active {
				return errors.New("Moonfire 录像进程已停止")
			}
		}
	}
}
