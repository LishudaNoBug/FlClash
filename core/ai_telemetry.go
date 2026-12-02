package core

import (
	"net"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

const (
	aiTelemetrySampleInterval  = 2 * time.Second
	aiTelemetryBucketCount     = 5
	aiTelemetryStaleThreshold  = 10 * time.Minute
	aiTelemetryHealthyMinBytes = 2048
	aiTelemetryAbortMinUpload  = 256
	aiTelemetryAbortMaxAge     = 15 * time.Second
	aiTelemetryRetransMinBytes = 16 * 1024
)

type AiNodeLiveStats struct {
	Track           string `json:"track"`
	ProxyName       string `json:"proxy-name"`
	HealthyConns    int    `json:"healthy-conns"`
	AbortedConns    int    `json:"aborted-conns"`
	ActiveConns     int    `json:"active-conns"`
	RetransPct      int    `json:"retrans-pct,omitempty"`
	HasRetrans      bool   `json:"has-retrans,omitempty"`
	TcpRttMs        int64  `json:"tcp-rtt-ms,omitempty"`
	TimeoutEpisodes int    `json:"timeout-episodes,omitempty"`
	LastSeenMs      int64  `json:"last-seen-ms"`
}

type AiTelemetrySnapshot struct {
	Items []AiNodeLiveStats `json:"items"`
}

type aiTelemetryBucket struct {
	healthyConns    int
	abortedConns    int
	bytesOut        uint64
	bytesRetrans    uint64
	timeoutEpisodes int
	rttSumMs        int64
	rttSamples      int
}

func (b *aiTelemetryBucket) reset() {
	*b = aiTelemetryBucket{}
}

type aiNodeWindow struct {
	track       string
	proxyName   string
	buckets     [aiTelemetryBucketCount]aiTelemetryBucket
	epochMinute int64
	cursor      int
	lastSeen    time.Time
}

func newAiNodeWindow(track, proxyName string, now time.Time) *aiNodeWindow {
	return &aiNodeWindow{
		track:       track,
		proxyName:   proxyName,
		epochMinute: now.Unix() / 60,
		lastSeen:    now,
	}
}

func (w *aiNodeWindow) advance(now time.Time) {
	minute := now.Unix() / 60
	delta := minute - w.epochMinute
	if delta <= 0 {
		return
	}
	if delta >= aiTelemetryBucketCount {
		for i := range w.buckets {
			w.buckets[i].reset()
		}
		w.cursor = 0
	} else {
		for i := int64(0); i < delta; i++ {
			w.cursor = (w.cursor + 1) % aiTelemetryBucketCount
			w.buckets[w.cursor].reset()
		}
	}
	w.epochMinute = minute
}

func (w *aiNodeWindow) current(now time.Time) *aiTelemetryBucket {
	w.advance(now)
	w.lastSeen = now
	return &w.buckets[w.cursor]
}

type watchedAiConn struct {
	tracker         statistic.Tracker
	tcpConn         *net.TCPConn
	track           string
	proxyName       string
	startedAt       time.Time
	fresh           bool
	hasPrevTCP      bool
	prevBytesOut    uint64
	prevBytesRetran uint64
	prevTimeouts    uint32
}

type aiTrafficMonitor struct {
	mu      sync.Mutex
	active  map[string]*watchedAiConn
	windows map[string]*aiNodeWindow
	running bool
	now     func() time.Time
}

var currentAiMonitor = newAiTrafficMonitor()

func newAiTrafficMonitor() *aiTrafficMonitor {
	return &aiTrafficMonitor{
		active:  map[string]*watchedAiConn{},
		windows: map[string]*aiNodeWindow{},
		now:     time.Now,
	}
}

func classifyAiTrack(chains []string, host string) string {
	for _, item := range chains {
		switch item {
		case "AI-Antigravity":
			return "antigravity"
		case "AI-Gemini":
			return "gemini"
		case "AI-OpenAI":
			return "openAi"
		}
	}
	lower := strings.ToLower(strings.TrimSpace(host))
	if lower == "" {
		return ""
	}
	switch {
	case hasDomainSuffix(lower, "antigravity.google") ||
		hasDomainSuffix(lower, "antigravity-pa.googleapis.com") ||
		hasDomainSuffix(lower, "cloudcode-pa.googleapis.com") ||
		hasDomainSuffix(lower, "daily-cloudcode-pa.googleapis.com") ||
		hasDomainSuffix(lower, "autopush-cloudcode-pa.googleapis.com") ||
		hasDomainSuffix(lower, "cloudaicompanion.googleapis.com") ||
		hasDomainSuffix(lower, "aisandbox-pa.googleapis.com"):
		return "antigravity"
	case hasDomainSuffix(lower, "generativelanguage.googleapis.com") ||
		hasDomainSuffix(lower, "gemini.google.com") ||
		hasDomainSuffix(lower, "aistudio.google.com") ||
		hasDomainSuffix(lower, "makersuite.google.com") ||
		hasDomainSuffix(lower, "alkalimakersuite-pa.clients6.google.com"):
		return "gemini"
	case hasDomainSuffix(lower, "openai.com") ||
		hasDomainSuffix(lower, "chatgpt.com") ||
		hasDomainSuffix(lower, "sora.com"):
		return "openAi"
	default:
		return ""
	}
}

func hasDomainSuffix(host, suffix string) bool {
	return host == suffix || strings.HasSuffix(host, "."+suffix)
}

func leafProxyFromChains(chains []string) string {
	if len(chains) == 0 {
		return ""
	}
	leaf := strings.TrimSpace(chains[0])
	switch strings.ToUpper(leaf) {
	case "", "DIRECT", "REJECT", "REJECT-DROP", "PASS", "PASS-RULE", "COMPATIBLE":
		return ""
	default:
		return leaf
	}
}

// unwrapTCPConn walks Mihomo's connection wrappers to the underlying OS TCP
// socket when available (for SIO_TCP_INFO retransmission sampling on Windows).
func unwrapTCPConn(conn any) *net.TCPConn {
	type upstreamer interface{ Upstream() any }
	type netConner interface{ NetConn() net.Conn }

	cur := conn
	for i := 0; i < 16 && cur != nil; i++ {
		if tc, ok := cur.(*net.TCPConn); ok {
			return tc
		}
		if up, ok := cur.(upstreamer); ok {
			next := up.Upstream()
			if next == cur {
				break
			}
			cur = next
			continue
		}
		if nc, ok := cur.(netConner); ok {
			next := nc.NetConn()
			if next == cur {
				break
			}
			cur = next
			continue
		}
		break
	}
	return nil
}

func observeAiTraffic(tracker statistic.Tracker) {
	if tracker == nil {
		return
	}
	info := tracker.Info()
	if info == nil || info.Metadata == nil {
		return
	}
	// Never let synthetic internal probes pollute real-traffic passive health.
	if info.Metadata.Type == constant.INNER || info.Metadata.NetWork != constant.TCP {
		return
	}
	track := classifyAiTrack(info.Chain, info.Metadata.Host)
	if track == "" {
		return
	}
	proxyName := leafProxyFromChains(info.Chain)
	if proxyName == "" {
		return
	}
	if currentAiMonitor.watch(tracker, track, proxyName) {
		safeGo("aiTelemetryLoop", runAiTelemetryLoop)
	}
}

func (m *aiTrafficMonitor) watch(tracker statistic.Tracker, track, proxyName string) (start bool) {
	now := m.now()
	tcpConn := unwrapTCPConn(tracker)
	item := &watchedAiConn{
		tracker:   tracker,
		tcpConn:   tcpConn,
		track:     track,
		proxyName: proxyName,
		startedAt: now,
		fresh:     true,
	}
	if tcpConn != nil {
		if stats, ok := readTCPSocketStats(tcpConn); ok {
			item.hasPrevTCP = true
			item.prevBytesOut = stats.BytesOut
			item.prevBytesRetran = stats.BytesRetrans
			item.prevTimeouts = stats.TimeoutEpisodes
		}
	}

	m.mu.Lock()
	defer m.mu.Unlock()
	m.active[tracker.ID()] = item
	start = !m.running
	m.running = true
	return start
}

func (m *aiTrafficMonitor) windowLocked(track, proxyName string, now time.Time) *aiNodeWindow {
	key := track + "\x00" + proxyName
	win := m.windows[key]
	if win == nil {
		win = newAiNodeWindow(track, proxyName, now)
		m.windows[key] = win
	}
	return win
}

func (m *aiTrafficMonitor) sample(isOpen func(id string) bool) (keepRunning bool) {
	now := m.now()
	m.mu.Lock()
	defer m.mu.Unlock()

	for id, item := range m.active {
		open := item.fresh || isOpen(id)
		item.fresh = false

		if item.tcpConn != nil {
			if stats, ok := readTCPSocketStats(item.tcpConn); ok {
				if item.hasPrevTCP {
					if stats.BytesOut > item.prevBytesOut {
						deltaOut := stats.BytesOut - item.prevBytesOut
						var deltaRetrans uint64
						if stats.BytesRetrans > item.prevBytesRetran {
							deltaRetrans = stats.BytesRetrans - item.prevBytesRetran
						}
						bucket := m.windowLocked(item.track, item.proxyName, now).current(now)
						bucket.bytesOut += deltaOut
						bucket.bytesRetrans += deltaRetrans
						if stats.TimeoutEpisodes > item.prevTimeouts {
							bucket.timeoutEpisodes += int(stats.TimeoutEpisodes - item.prevTimeouts)
						}
						if stats.RttUs > 0 {
							bucket.rttSumMs += max(int64(1), int64(stats.RttUs)/1000)
							bucket.rttSamples++
						}
					}
				}
				item.hasPrevTCP = true
				item.prevBytesOut = stats.BytesOut
				item.prevBytesRetran = stats.BytesRetrans
				item.prevTimeouts = stats.TimeoutEpisodes
			}
		}

		if !open {
			info := item.tracker.Info()
			up := info.UploadTotal.Load()
			down := info.DownloadTotal.Load()
			age := now.Sub(item.startedAt)
			if down >= aiTelemetryHealthyMinBytes {
				bucket := m.windowLocked(item.track, item.proxyName, now).current(now)
				bucket.healthyConns++
			} else if up >= aiTelemetryAbortMinUpload && down == 0 && age <= aiTelemetryAbortMaxAge {
				bucket := m.windowLocked(item.track, item.proxyName, now).current(now)
				bucket.abortedConns++
			}
			delete(m.active, id)
		}
	}

	m.running = len(m.active) > 0
	return m.running
}

func (m *aiTrafficMonitor) snapshot() *AiTelemetrySnapshot {
	now := m.now()
	m.mu.Lock()
	defer m.mu.Unlock()

	activeCounts := map[string]int{}
	for _, item := range m.active {
		key := item.track + "\x00" + item.proxyName
		activeCounts[key]++
	}

	items := make([]AiNodeLiveStats, 0, len(m.windows))
	for key, win := range m.windows {
		if now.Sub(win.lastSeen) > aiTelemetryStaleThreshold && activeCounts[key] == 0 {
			delete(m.windows, key)
			continue
		}
		win.advance(now)
		var (
			healthy  int
			aborted  int
			bytesOut uint64
			retrans  uint64
			timeouts int
			rttSum   int64
			rttCount int
		)
		for _, b := range win.buckets {
			healthy += b.healthyConns
			aborted += b.abortedConns
			bytesOut += b.bytesOut
			retrans += b.bytesRetrans
			timeouts += b.timeoutEpisodes
			rttSum += b.rttSumMs
			rttCount += b.rttSamples
		}
		active := activeCounts[key]
		if healthy == 0 && aborted == 0 && active == 0 && bytesOut == 0 && timeouts == 0 {
			continue
		}
		stat := AiNodeLiveStats{
			Track:           win.track,
			ProxyName:       win.proxyName,
			HealthyConns:    healthy,
			AbortedConns:    aborted,
			ActiveConns:     active,
			TimeoutEpisodes: timeouts,
			LastSeenMs:      win.lastSeen.UnixMilli(),
		}
		if bytesOut >= aiTelemetryRetransMinBytes {
			stat.HasRetrans = true
			pct := int((retrans * 100) / bytesOut)
			if pct > 100 {
				pct = 100
			}
			stat.RetransPct = pct
		}
		if rttCount > 0 {
			stat.TcpRttMs = rttSum / int64(rttCount)
		}
		items = append(items, stat)
	}
	return &AiTelemetrySnapshot{Items: items}
}

func runAiTelemetryLoop() {
	ticker := time.NewTicker(aiTelemetrySampleInterval)
	defer ticker.Stop()
	for range ticker.C {
		keep := currentAiMonitor.sample(func(id string) bool {
			return statistic.DefaultManager.Get(id) != nil
		})
		if !keep {
			return
		}
	}
}

func handleGetAiTelemetry() *AiTelemetrySnapshot {
	return currentAiMonitor.snapshot()
}
