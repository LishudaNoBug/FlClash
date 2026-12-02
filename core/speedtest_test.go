package core

import (
	"bytes"
	"io"
	"net/http"
	"slices"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/constant"
)

func TestResolveSpeedTestEndpoints(t *testing.T) {
	cases := []struct {
		name     string
		raw      string
		bytes    int64
		wantDown string
		wantUp   string
		wantErr  bool
	}{
		{
			name:     "root base url",
			raw:      "https://speed.example.com",
			bytes:    10485760,
			wantDown: "https://speed.example.com/download?bytes=10485760",
			wantUp:   "https://speed.example.com/upload",
		},
		{
			name:     "subpath with trailing slash",
			raw:      "http://1.2.3.4:18080/st/",
			bytes:    5242880,
			wantDown: "http://1.2.3.4:18080/st/download?bytes=5242880",
			wantUp:   "http://1.2.3.4:18080/st/upload",
		},
		{
			name:     "explicit download endpoint normalizes base",
			raw:      "https://speed.example.com/api/download?bytes=100",
			bytes:    1048576,
			wantDown: "https://speed.example.com/api/download?bytes=1048576",
			wantUp:   "https://speed.example.com/api/upload",
		},
		{
			name:     "cloudflare endpoint",
			raw:      "https://speed.cloudflare.com/__down",
			bytes:    2097152,
			wantDown: "https://speed.cloudflare.com/__down?bytes=2097152",
			wantUp:   "https://speed.cloudflare.com/__up",
		},
		{
			name:    "invalid scheme rejected",
			raw:     "ftp://speed.example.com",
			bytes:   1024,
			wantErr: true,
		},
		{
			name:    "empty url rejected",
			raw:     "   ",
			bytes:   1024,
			wantErr: true,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			down, up, err := resolveSpeedTestEndpoints(tc.raw, tc.bytes)
			if tc.wantErr {
				if err == nil {
					t.Fatalf("expected error for %q, got down=%q up=%q", tc.raw, down, up)
				}
				return
			}
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if down != tc.wantDown {
				t.Errorf("download = %q, want %q", down, tc.wantDown)
			}
			if up != tc.wantUp {
				t.Errorf("upload = %q, want %q", up, tc.wantUp)
			}
		})
	}
}

func TestHandleSpeedTestBidirectionalWithToken(t *testing.T) {
	const wantToken = "secret-vps-token"
	const payloadSize int64 = 512 * 1024

	var (
		gotDownAuth   string
		gotDownHeader string
		gotUpAuth     string
		gotUpBytes    atomic.Int64
	)
	chunk := bytes.Repeat([]byte("A"), 32*1024)

	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/download":
			gotDownAuth = r.Header.Get("Authorization")
			gotDownHeader = r.Header.Get("X-Speedtest-Token")
			size, _ := strconv.ParseInt(r.URL.Query().Get("bytes"), 10, 64)
			if size <= 0 {
				size = payloadSize
			}
			w.Header().Set("Content-Length", strconv.FormatInt(size, 10))
			w.WriteHeader(http.StatusOK)
			for remaining := size; remaining > 0; {
				n := min(int64(len(chunk)), remaining)
				_, _ = w.Write(chunk[:n])
				remaining -= n
			}
		case "/upload":
			gotUpAuth = r.Header.Get("Authorization")
			n, _ := io.Copy(io.Discard, r.Body)
			gotUpBytes.Store(n)
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"ok":true}`))
		default:
			http.NotFound(w, r)
		}
	})
	withProbeProxies(t, "relay-us-01")

	res := handleSpeedTest(&SpeedTestParams{
		TestID:        "test-bidi",
		ProxyName:     "relay-us-01",
		Url:           server.URL,
		Token:         wantToken,
		DownloadBytes: payloadSize,
		UploadBytes:   payloadSize,
		PhaseTimeout:  5000,
	})

	if res.Error != "" {
		t.Fatalf("top-level error = %q (%s)", res.Error, res.Message)
	}
	if res.DownloadError != "" {
		t.Fatalf("download error = %q (%s)", res.DownloadError, res.DownloadMessage)
	}
	if res.UploadError != "" {
		t.Fatalf("upload error = %q (%s)", res.UploadError, res.UploadMessage)
	}
	if res.DownloadBytes != payloadSize {
		t.Errorf("download bytes = %d, want %d", res.DownloadBytes, payloadSize)
	}
	if res.UploadBytes != payloadSize || gotUpBytes.Load() != payloadSize {
		t.Errorf("upload bytes = %d (server got %d), want %d", res.UploadBytes, gotUpBytes.Load(), payloadSize)
	}
	if res.DownloadBps <= 0 {
		t.Errorf("download bps = %v, want > 0", res.DownloadBps)
	}
	if res.UploadBps <= 0 {
		t.Errorf("upload bps = %v, want > 0", res.UploadBps)
	}
	if !slices.Equal(res.Chains, []string{"relay-us-01"}) {
		t.Errorf("chains = %v, want [relay-us-01]", res.Chains)
	}
	if gotDownAuth != "Bearer "+wantToken || gotDownHeader != wantToken || gotUpAuth != "Bearer "+wantToken {
		t.Errorf("auth headers mismatch: down=%q header=%q up=%q", gotDownAuth, gotDownHeader, gotUpAuth)
	}
}

func TestHandleSpeedTestAuthFailureSkipsUpload(t *testing.T) {
	var uploadHits atomic.Int32
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/upload" {
			uploadHits.Add(1)
		}
		w.WriteHeader(http.StatusUnauthorized)
	})
	withProbeProxies(t, "relay-auth")

	res := handleSpeedTest(&SpeedTestParams{
		ProxyName:     "relay-auth",
		Url:           server.URL,
		DownloadBytes: 64 * 1024,
		UploadBytes:   64 * 1024,
		PhaseTimeout:  4000,
	})

	if res.DownloadError != speedTestErrorAuthFailed {
		t.Fatalf("download error = %q, want %q", res.DownloadError, speedTestErrorAuthFailed)
	}
	if uploadHits.Load() != 0 {
		t.Fatalf("upload was called %d times after download auth failure, want 0", uploadHits.Load())
	}
}

func TestHandleSpeedTestUploadUnsupportedPreservesDownload(t *testing.T) {
	const size int64 = 128 * 1024
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/download" {
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write(bytes.Repeat([]byte("D"), int(size)))
			return
		}
		w.WriteHeader(http.StatusMethodNotAllowed)
	})
	withProbeProxies(t, "relay-dl-only")

	res := handleSpeedTest(&SpeedTestParams{
		ProxyName:     "relay-dl-only",
		Url:           server.URL,
		DownloadBytes: size,
		UploadBytes:   size,
		PhaseTimeout:  4000,
	})

	if res.DownloadError != "" || res.DownloadBps <= 0 {
		t.Fatalf("download failed: %+v", res)
	}
	if res.UploadError != speedTestErrorUnsupported {
		t.Fatalf("upload error = %q, want %q", res.UploadError, speedTestErrorUnsupported)
	}
}

func TestHandleSpeedTestCancellationAbortsInFlight(t *testing.T) {
	started := make(chan struct{})
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		flusher, _ := w.(http.Flusher)
		_, _ = w.Write(make([]byte, 8192))
		if flusher != nil {
			flusher.Flush()
		}
		select {
		case started <- struct{}{}:
		default:
		}
		<-r.Context().Done()
	})
	withProbeProxies(t, "relay-cancel")

	done := make(chan *SpeedTestResult, 1)
	go func() {
		done <- handleSpeedTest(&SpeedTestParams{
			TestID:        "cancel-me",
			ProxyName:     "relay-cancel",
			Url:           server.URL,
			DownloadBytes: 10 * 1024 * 1024,
			UploadBytes:   10 * 1024 * 1024,
			PhaseTimeout:  10000,
		})
	}()

	select {
	case <-started:
	case <-time.After(3 * time.Second):
		t.Fatal("download handler did not start in time")
	}

	if err := handleCancelSpeedTest(&CancelSpeedTestParams{TestID: "cancel-me"}); err != nil {
		t.Fatalf("cancel error = %v", err)
	}

	select {
	case res := <-done:
		if res.Error != speedTestErrorCancelled && res.DownloadError != speedTestErrorCancelled {
			t.Fatalf("expected cancelled result, got %+v", res)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("speedtest did not abort after cancel")
	}
}

type dialerAwareProxy struct {
	constant.Proxy
	dialerProxy string
}

func (p *dialerAwareProxy) ProxyInfo() constant.ProxyInfo {
	info := p.Proxy.ProxyInfo()
	info.DialerProxy = p.dialerProxy
	return info
}

func TestResolveSpeedTestLandingProxyAutoMatchesDialerProxy(t *testing.T) {
	direct := adapter.NewProxy(outbound.NewDirect())
	proxies := map[string]constant.Proxy{
		"机场节点01":  direct,
		"我的VPS":   &dialerAwareProxy{Proxy: direct, dialerProxy: "机场前置节点"},
		"其他落地VPS": &dialerAwareProxy{Proxy: direct, dialerProxy: "其他分组"},
	}

	got := resolveSpeedTestLandingProxy(proxies, "机场节点01", "机场前置节点", speedTestLandingAuto)
	if got != "我的VPS" {
		t.Fatalf("auto landing = %q, want %q", got, "我的VPS")
	}

	gotDirect := resolveSpeedTestLandingProxy(proxies, "机场节点01", "无关联分组", speedTestLandingAuto)
	if gotDirect != "" {
		t.Fatalf("unrelated group auto landing = %q, want empty", gotDirect)
	}

	gotDisabled := resolveSpeedTestLandingProxy(proxies, "机场节点01", "机场前置节点", "")
	if gotDisabled != "" {
		t.Fatalf("explicit direct mode = %q, want empty", gotDisabled)
	}

	gotExplicit := resolveSpeedTestLandingProxy(proxies, "机场节点01", "无关联分组", "其他落地VPS")
	if gotExplicit != "其他落地VPS" {
		t.Fatalf("explicit landing = %q, want %q", gotExplicit, "其他落地VPS")
	}
}

