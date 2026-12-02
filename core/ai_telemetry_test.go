package core

import (
	"context"
	"net"
	"runtime"
	"testing"
	"time"

	"github.com/gofrs/uuid/v5"
	"github.com/metacubex/mihomo/common/atomic"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

type fakeTracker struct {
	info *statistic.TrackerInfo
	conn any
}

func (f *fakeTracker) ID() string                 { return f.info.UUID.String() }
func (f *fakeTracker) Close() error               { return nil }
func (f *fakeTracker) Info() *statistic.TrackerInfo { return f.info }
func (f *fakeTracker) Chains() constant.Chain     { return f.info.Chain }
func (f *fakeTracker) ProviderChains() constant.Chain {
	return f.info.ProviderChain
}
func (f *fakeTracker) AppendToChains(constant.ProxyAdapter) {}
func (f *fakeTracker) RemoteDestination() string            { return "" }
func (f *fakeTracker) Upstream() any                        { return f.conn }

func TestClassifyAiTrackByGroupAndDomain(t *testing.T) {
	if got := classifyAiTrack([]string{"US-1", "AI-Antigravity"}, "example.com"); got != "antigravity" {
		t.Errorf("group classify = %q, want antigravity", got)
	}
	if got := classifyAiTrack([]string{"US-1", "Main"}, "generativelanguage.googleapis.com"); got != "gemini" {
		t.Errorf("host classify = %q, want gemini", got)
	}
	if got := classifyAiTrack([]string{"US-1", "Main"}, "chatgpt.com"); got != "openAi" {
		t.Errorf("host classify = %q, want openAi", got)
	}
	if got := classifyAiTrack([]string{"US-1", "Main"}, "example.org"); got != "" {
		t.Errorf("non-AI classify = %q, want empty", got)
	}
}

func TestAiTrafficMonitorTracksHealthyAbortedAndExpiry(t *testing.T) {
	mon := newAiTrafficMonitor()
	now := time.Date(2026, 11, 26, 10, 0, 0, 0, time.UTC)
	mon.now = func() time.Time { return now }

	healthy := &fakeTracker{
		info: &statistic.TrackerInfo{
			UUID:          uuid.Must(uuid.NewV4()),
			Metadata:      &constant.Metadata{NetWork: constant.TCP, Host: "api.openai.com"},
			Chain:         constant.Chain{"US-1", "AI-OpenAI"},
			UploadTotal:   atomic.NewInt64(1024),
			DownloadTotal: atomic.NewInt64(8192),
		},
	}
	aborted := &fakeTracker{
		info: &statistic.TrackerInfo{
			UUID:          uuid.Must(uuid.NewV4()),
			Metadata:      &constant.Metadata{NetWork: constant.TCP, Host: "api.openai.com"},
			Chain:         constant.Chain{"US-1", "AI-OpenAI"},
			UploadTotal:   atomic.NewInt64(512),
			DownloadTotal: atomic.NewInt64(0),
		},
	}

	mon.watch(healthy, "openAi", "US-1")
	mon.watch(aborted, "openAi", "US-1")

	// First sample keeps fresh entries open; second settles closed connections.
	mon.sample(func(string) bool { return false })
	now = now.Add(3 * time.Second)
	mon.sample(func(string) bool { return false })

	snap := mon.snapshot()
	if len(snap.Items) != 1 {
		t.Fatalf("items = %+v, want 1 item", snap.Items)
	}
	got := snap.Items[0]
	if got.Track != "openAi" || got.ProxyName != "US-1" {
		t.Errorf("track/proxy = %s/%s, want openAi/US-1", got.Track, got.ProxyName)
	}
	if got.HealthyConns != 1 || got.AbortedConns != 1 {
		t.Errorf("healthy/aborted = %d/%d, want 1/1", got.HealthyConns, got.AbortedConns)
	}

	// Stale windows expire automatically (fail-open).
	now = now.Add(aiTelemetryStaleThreshold + time.Minute)
	if stale := mon.snapshot(); len(stale.Items) != 0 {
		t.Errorf("stale snapshot = %+v, want empty", stale.Items)
	}
}

func TestReadTCPSocketStatsOnWindowsLoopback(t *testing.T) {
	if runtime.GOOS != "windows" {
		t.Skip("SIO_TCP_INFO is Windows-specific")
	}
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	t.Cleanup(func() { _ = ln.Close() })

	done := make(chan struct{})
	go func() {
		defer close(done)
		srv, acceptErr := ln.Accept()
		if acceptErr != nil {
			return
		}
		defer func() { _ = srv.Close() }()
		buf := make([]byte, 32*1024)
		for {
			if _, rErr := srv.Read(buf); rErr != nil {
				return
			}
		}
	}()

	rawConn, err := net.Dial("tcp4", ln.Addr().String())
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	t.Cleanup(func() { _ = rawConn.Close() })
	tcpConn := rawConn.(*net.TCPConn)

	payload := make([]byte, 24*1024)
	if _, err := tcpConn.Write(payload); err != nil {
		t.Fatalf("write: %v", err)
	}

	stats, ok := readTCPSocketStats(tcpConn)
	if !ok {
		t.Fatalf("readTCPSocketStats = false, want true on Windows TCP socket")
	}
	if stats.BytesOut < uint64(len(payload)) {
		t.Errorf("BytesOut = %d, want >= %d", stats.BytesOut, len(payload))
	}
}

func TestResolveAddressForIPVersion(t *testing.T) {
	gotV4, err := resolveAddressForIPVersion(context.Background(), "127.0.0.1:443", "ipv4")
	if err != nil || gotV4 != "127.0.0.1:443" {
		t.Errorf("ipv4 literal = %q (%v), want 127.0.0.1:443", gotV4, err)
	}
	if _, err := resolveAddressForIPVersion(context.Background(), "127.0.0.1:443", "ipv6"); err == nil {
		t.Errorf("ipv4 literal with ipv6 mode should fail")
	}
	gotV6, err := resolveAddressForIPVersion(context.Background(), "[::1]:443", "ipv6")
	if err != nil || gotV6 != "[::1]:443" {
		t.Errorf("ipv6 literal = %q (%v), want [::1]:443", gotV6, err)
	}
}
