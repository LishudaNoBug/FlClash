package core

import (
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"io"
	"maps"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/metacubex/http"
	"github.com/metacubex/http/httptrace"
	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/component/proxydialer"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

const (
	defaultSpeedTestURL                = "https://speed.cloudflare.com/__down"
	speedTestLandingAuto               = "__auto__"
	speedTestChainNameSuffix           = "\x00speedtest"
	speedTestDefaultBytes        int64 = 10 * 1024 * 1024
	speedTestMaxBytes            int64 = 100 * 1024 * 1024
	speedTestDefaultPhaseTimeout       = 12 * time.Second
	speedTestMinPhaseTimeout           = 3 * time.Second
	speedTestMaxPhaseTimeout           = 60 * time.Second
	speedTestHeaderTimeoutCap          = 6 * time.Second
	speedTestChunkSize                 = 64 * 1024
	speedTestSampleInterval            = 100 * time.Millisecond
	speedTestMinPartialDownBytes int64 = 64 * 1024
	speedTestMinPartialUpBytes   int64 = 256 * 1024
	speedTestMinPartialDownTime        = 500 * time.Millisecond
	speedTestMinPartialUpTime          = 1500 * time.Millisecond

	speedTestErrorCancelled   = "cancelled"
	speedTestErrorAuthFailed  = "auth_failed"
	speedTestErrorUnsupported = "unsupported"
)

var (
	speedTestCancels   sync.Map // map[string]context.CancelFunc
	speedTestSeq       atomic.Uint64
	speedTestRandOnce  sync.Once
	speedTestRandBlock []byte
)

func speedTestNoiseChunk() []byte {
	speedTestRandOnce.Do(func() {
		buf := make([]byte, speedTestChunkSize)
		if _, err := rand.Read(buf); err != nil {
			for i := range buf {
				buf[i] = byte((i*31 + 17) & 0xff)
			}
		}
		speedTestRandBlock = buf
	})
	return speedTestRandBlock
}

type SpeedTestParams struct {
	TestID           string `json:"test-id,omitempty"`
	ProxyName        string `json:"proxy-name"`
	GroupName        string `json:"group-name,omitempty"`
	LandingProxyName string `json:"landing-proxy-name,omitempty"`
	PreviewProfileID int64  `json:"preview-profile-id,omitempty"`
	Url              string `json:"url"`
	Token            string `json:"token,omitempty"`
	DownloadBytes    int64  `json:"download-bytes"`
	UploadBytes      int64  `json:"upload-bytes"`
	PhaseTimeout     int64  `json:"phase-timeout"`
	SkipCertVerify   bool   `json:"skip-cert-verify,omitempty"`
}

type CancelSpeedTestParams struct {
	TestID string `json:"test-id,omitempty"`
}

type SpeedTestResult struct {
	ProxyName        string   `json:"proxy-name"`
	LandingProxyName string   `json:"landing-proxy-name,omitempty"`
	Url              string   `json:"url"`
	DownloadBps      float64  `json:"download-bps"`
	DownloadBytes    int64    `json:"download-bytes"`
	DownloadMs       int64    `json:"download-ms"`
	DownloadPartial  bool     `json:"download-partial,omitempty"`
	DownloadError    string   `json:"download-error,omitempty"`
	DownloadMessage  string   `json:"download-message,omitempty"`
	UploadBps        float64  `json:"upload-bps"`
	UploadBytes      int64    `json:"upload-bytes"`
	UploadMs         int64    `json:"upload-ms"`
	UploadPartial    bool     `json:"upload-partial,omitempty"`
	UploadError      string   `json:"upload-error,omitempty"`
	UploadMessage    string   `json:"upload-message,omitempty"`
	TtfbMs           int64    `json:"ttfb-ms,omitempty"`
	Chains           []string `json:"chains"`
	Error            string   `json:"error,omitempty"`
	Message          string   `json:"message,omitempty"`
}

type speedCheckpoint struct {
	elapsed time.Duration
	bytes   int64
}

func computeSteadySpeed(checkpoints []speedCheckpoint, totalBytes int64, totalDur time.Duration) (float64, int64) {
	if totalBytes <= 0 {
		return 0, 0
	}
	if totalDur <= 0 {
		totalDur = time.Millisecond
	}
	if totalDur >= 1200*time.Millisecond && len(checkpoints) >= 2 {
		warmupTarget := min(500*time.Millisecond, totalDur/5)
		for _, cp := range checkpoints {
			if cp.elapsed < warmupTarget {
				continue
			}
			steadyBytes := totalBytes - cp.bytes
			steadyDur := totalDur - cp.elapsed
			if steadyBytes >= totalBytes/2 && steadyDur >= 300*time.Millisecond {
				return float64(steadyBytes) / steadyDur.Seconds(), max(int64(1), steadyDur.Milliseconds())
			}
			break
		}
	}
	return float64(totalBytes) / totalDur.Seconds(), max(int64(1), totalDur.Milliseconds())
}

// computeUploadPartialSpeed discards the first second of writes so local TCP
// send-buffer fill does not inflate slow-link upload estimates.
func computeUploadPartialSpeed(checkpoints []speedCheckpoint, totalBytes int64, totalDur time.Duration) (float64, int64) {
	if totalBytes <= 0 || totalDur < speedTestMinPartialUpTime {
		return 0, 0
	}
	const bufferWarmup = 1000 * time.Millisecond
	for _, cp := range checkpoints {
		if cp.elapsed < bufferWarmup {
			continue
		}
		steadyBytes := totalBytes - cp.bytes
		steadyDur := totalDur - cp.elapsed
		if steadyBytes > 0 && steadyDur >= 400*time.Millisecond {
			return float64(steadyBytes) / steadyDur.Seconds(), max(int64(1), steadyDur.Milliseconds())
		}
		break
	}
	return float64(totalBytes) / totalDur.Seconds(), max(int64(1), totalDur.Milliseconds())
}

func resolveSpeedTestEndpoints(rawURL string, downloadBytes int64) (downloadURL string, uploadURL string, err error) {
	trimmed := strings.TrimSpace(rawURL)
	if trimmed == "" {
		return "", "", errors.New("missing speedtest url")
	}
	parsed, err := url.Parse(trimmed)
	if err != nil {
		return "", "", fmt.Errorf("invalid speedtest url: %w", err)
	}
	scheme := strings.ToLower(parsed.Scheme)
	if (scheme != "http" && scheme != "https") || parsed.Host == "" {
		return "", "", errors.New("speedtest url must use http or https with a valid host")
	}

	cleanPath := strings.TrimRight(parsed.Path, "/")
	if strings.HasSuffix(cleanPath, "/__down") {
		basePath := strings.TrimSuffix(cleanPath, "/__down")
		downCopy := *parsed
		downCopy.Path = basePath + "/__down"
		if downloadBytes > 0 {
			q := downCopy.Query()
			q.Set("bytes", strconv.FormatInt(downloadBytes, 10))
			downCopy.RawQuery = q.Encode()
		}
		upCopy := *parsed
		upCopy.Path = basePath + "/__up"
		upCopy.RawQuery = ""
		return downCopy.String(), upCopy.String(), nil
	}

	if parsed.RawQuery != "" && !strings.HasSuffix(cleanPath, "/download") && !strings.HasSuffix(cleanPath, "/upload") {
		upCopy := *parsed
		upCopy.Path = cleanPath + "/upload"
		upCopy.RawQuery = ""
		return parsed.String(), upCopy.String(), nil
	}

	basePath := cleanPath
	basePath = strings.TrimSuffix(basePath, "/download")
	basePath = strings.TrimSuffix(basePath, "/upload")

	downCopy := *parsed
	downCopy.Path = basePath + "/download"
	downCopy.RawQuery = ""
	if downloadBytes > 0 {
		q := url.Values{}
		q.Set("bytes", strconv.FormatInt(downloadBytes, 10))
		downCopy.RawQuery = q.Encode()
	}

	upCopy := *parsed
	upCopy.Path = basePath + "/upload"
	upCopy.RawQuery = ""

	return downCopy.String(), upCopy.String(), nil
}

func clampSpeedTestBytes(n int64) int64 {
	if n <= 0 {
		return 0
	}
	if n > speedTestMaxBytes {
		return speedTestMaxBytes
	}
	return n
}

func clampSpeedTestPhaseTimeout(ms int64) time.Duration {
	if ms <= 0 {
		return speedTestDefaultPhaseTimeout
	}
	d := time.Duration(ms) * time.Millisecond
	if d < speedTestMinPhaseTimeout {
		return speedTestMinPhaseTimeout
	}
	if d > speedTestMaxPhaseTimeout {
		return speedTestMaxPhaseTimeout
	}
	return d
}

func applySpeedTestHeaders(header http.Header, token string) {
	header.Set("User-Agent", browserUserAgent)
	header.Set("Cache-Control", "no-store")
	header.Set("Accept-Encoding", "identity")
	if t := strings.TrimSpace(token); t != "" {
		header.Set("Authorization", "Bearer "+t)
		header.Set("X-Speedtest-Token", t)
	}
}

func allProxiesIn(previewProfileID int64) map[string]constant.Proxy {
	if previewProfileID <= 0 {
		return tunnel.AllProxies()
	}
	previewMu.RLock()
	pool := currentPreview
	previewMu.RUnlock()
	if pool == nil || pool.profileID != previewProfileID {
		return nil
	}
	return pool.allProxies
}

func unwrapLeafProxyName(proxies map[string]constant.Proxy, name string) string {
	current := strings.TrimSpace(name)
	for range 8 {
		if current == "" {
			return ""
		}
		p, ok := proxies[current]
		if !ok || p == nil {
			return current
		}
		if !isProxyGroupType(p.Type()) {
			return current
		}
		group, ok := adapterAs[outboundgroup.ProxyGroup](p)
		if !ok {
			return ""
		}
		next := strings.TrimSpace(group.Now())
		if next == "" || next == current {
			return ""
		}
		current = next
	}
	return current
}

func resolveSpeedTestLandingProxy(
	proxies map[string]constant.Proxy,
	proxyName string,
	groupName string,
	landingParam string,
) string {
	trimmed := strings.TrimSpace(landingParam)
	if trimmed == "" || len(proxies) == 0 {
		return ""
	}
	if trimmed != speedTestLandingAuto {
		leaf := unwrapLeafProxyName(proxies, trimmed)
		if leaf == "" || leaf == proxyName {
			return ""
		}
		return leaf
	}
	// Auto mode: find landing proxies whose dialer-proxy points to the tested
	// relay group (e.g. a personal VPS node chained behind an airport group).
	if strings.TrimSpace(groupName) == "" {
		return ""
	}
	var candidates []string
	for name, proxy := range proxies {
		if proxy == nil || name == proxyName || isProxyGroupType(proxy.Type()) {
			continue
		}
		dp := strings.TrimSpace(proxy.ProxyInfo().DialerProxy)
		if dp == groupName || (proxyName != "" && dp == proxyName) {
			candidates = append(candidates, name)
		}
	}
	if len(candidates) == 0 {
		return ""
	}
	slices.Sort(candidates)
	if len(candidates) == 1 {
		return candidates[0]
	}
	// Prefer a landing VPS node that is currently selected in any active group.
	selectedSet := make(map[string]struct{})
	for _, proxy := range proxies {
		if proxy == nil || !isProxyGroupType(proxy.Type()) {
			continue
		}
		if group, ok := adapterAs[outboundgroup.ProxyGroup](proxy); ok {
			if now := strings.TrimSpace(group.Now()); now != "" {
				selectedSet[now] = struct{}{}
			}
		}
	}
	for _, name := range candidates {
		if _, active := selectedSet[name]; active {
			return name
		}
	}
	return candidates[0]
}

func buildChainedSpeedTestProxy(frontHop constant.Proxy, landingName string) (constant.Proxy, error) {
	mapping, err := handleGetProxyDefinition(NameParams{Name: landingName})
	if err != nil {
		return nil, err
	}
	if mapping == nil {
		return nil, fmt.Errorf("landing proxy %q definition not found", landingName)
	}
	cloned := maps.Clone(mapping)
	delete(cloned, "dialer-proxy")
	switch cloned["type"] {
	case "tailscale", "easytier":
		cloned["name"] = landingName + speedTestChainNameSuffix
	}
	return adapter.ParseProxy(cloned, adapter.WithDialerForAPI(proxydialer.New(frontHop, false)))
}

type speedUploadReader struct {
	remaining   int64
	noise       []byte
	offset      int
	mu          sync.Mutex
	startedAt   time.Time
	totalSent   int64
	lastSample  time.Time
	checkpoints []speedCheckpoint
}

func newSpeedUploadReader(size int64) *speedUploadReader {
	return &speedUploadReader{
		remaining: size,
		noise:     speedTestNoiseChunk(),
	}
}

func (r *speedUploadReader) Read(p []byte) (int, error) {
	if r.remaining <= 0 {
		return 0, io.EOF
	}
	want := len(p)
	if int64(want) > r.remaining {
		want = int(r.remaining)
	}
	written := 0
	for written < want {
		avail := len(r.noise) - r.offset
		chunk := min(want-written, avail)
		copy(p[written:written+chunk], r.noise[r.offset:r.offset+chunk])
		written += chunk
		r.offset += chunk
		if r.offset >= len(r.noise) {
			r.offset = 0
		}
	}
	r.remaining -= int64(written)

	now := time.Now()
	r.mu.Lock()
	if r.startedAt.IsZero() {
		r.startedAt = now
		r.lastSample = now
	}
	r.totalSent += int64(written)
	if now.Sub(r.lastSample) >= speedTestSampleInterval {
		r.checkpoints = append(r.checkpoints, speedCheckpoint{
			elapsed: now.Sub(r.startedAt),
			bytes:   r.totalSent,
		})
		r.lastSample = now
	}
	r.mu.Unlock()
	return written, nil
}

func (r *speedUploadReader) snapshot() (startedAt time.Time, totalSent int64, checkpoints []speedCheckpoint) {
	r.mu.Lock()
	defer r.mu.Unlock()
	cp := make([]speedCheckpoint, len(r.checkpoints))
	copy(cp, r.checkpoints)
	return r.startedAt, r.totalSent, cp
}

func handleCancelSpeedTest(params *CancelSpeedTestParams) error {
	targetID := ""
	if params != nil {
		targetID = strings.TrimSpace(params.TestID)
	}
	if targetID != "" {
		if cancel, ok := speedTestCancels.LoadAndDelete(targetID); ok {
			cancel.(context.CancelFunc)()
		}
		return nil
	}
	speedTestCancels.Range(func(key, value any) bool {
		if _, loaded := speedTestCancels.LoadAndDelete(key); loaded {
			value.(context.CancelFunc)()
		}
		return true
	})
	return nil
}

func handleSpeedTest(params *SpeedTestParams) *SpeedTestResult {
	if params == nil {
		return &SpeedTestResult{
			Chains:  []string{},
			Error:   probeErrorFailed,
			Message: "missing speedtest params",
		}
	}
	rawURL := strings.TrimSpace(params.Url)
	if rawURL == "" {
		rawURL = defaultSpeedTestURL
	}
	result := &SpeedTestResult{
		ProxyName: params.ProxyName,
		Url:       rawURL,
		Chains:    []string{},
	}

	downloadBytes := clampSpeedTestBytes(params.DownloadBytes)
	uploadBytes := clampSpeedTestBytes(params.UploadBytes)
	if downloadBytes == 0 && uploadBytes == 0 {
		downloadBytes = speedTestDefaultBytes
		uploadBytes = speedTestDefaultBytes
	}

	downloadURL, uploadURL, err := resolveSpeedTestEndpoints(rawURL, downloadBytes)
	if err != nil {
		result.Error = probeErrorFailed
		result.Message = err.Error()
		return result
	}

	dialer := &probeDialer{}
	var (
		chainedProxy     constant.Proxy
		resolvedLanding  string
	)
	if params.ProxyName != "" {
		frontHop := lookupProxyIn(params.PreviewProfileID, params.ProxyName)
		if frontHop == nil {
			result.Error = probeErrorFailed
			result.Message = fmt.Sprintf("proxy %q is not part of the applied config", params.ProxyName)
			return result
		}
		dialer.proxy = frontHop

		if params.PreviewProfileID <= 0 {
			landingName := resolveSpeedTestLandingProxy(
				allProxiesIn(params.PreviewProfileID),
				params.ProxyName,
				params.GroupName,
				params.LandingProxyName,
			)
			if landingName != "" {
				chained, chainErr := buildChainedSpeedTestProxy(frontHop, landingName)
				if chainErr != nil {
					if strings.TrimSpace(params.LandingProxyName) != speedTestLandingAuto {
						result.Error = probeErrorFailed
						result.Message = chainErr.Error()
						return result
					}
					logError("speedtest auto-chain via %q skipped: %v", landingName, chainErr)
				} else {
					chainedProxy = chained
					resolvedLanding = landingName
					dialer.proxy = chainedProxy
					result.LandingProxyName = landingName
				}
			}
		}
	}
	if chainedProxy != nil {
		defer func() { _ = chainedProxy.Close() }()
	}

	tlsConfig, err := ca.GetTLSConfig(ca.Option{})
	if err != nil {
		result.Error = probeErrorFailed
		result.Message = err.Error()
		return result
	}
	if params.SkipCertVerify {
		tlsConfig = tlsConfig.Clone()
		tlsConfig.InsecureSkipVerify = true
	}

	phaseTimeout := clampSpeedTestPhaseTimeout(params.PhaseTimeout)
	headerTimeout := min(speedTestHeaderTimeoutCap, phaseTimeout)

	testID := strings.TrimSpace(params.TestID)
	if testID == "" {
		testID = fmt.Sprintf("speedtest-%d", speedTestSeq.Add(1))
	}
	parentCtx, cancel := context.WithCancel(context.Background())
	speedTestCancels.Store(testID, cancel)
	defer func() {
		speedTestCancels.Delete(testID)
		cancel()
	}()

	transport := &http.Transport{
		DialContext:           dialer.dial,
		TLSClientConfig:       tlsConfig,
		DisableCompression:    true,
		ForceAttemptHTTP2:     false,
		MaxIdleConns:          2,
		MaxIdleConnsPerHost:   2,
		IdleConnTimeout:       30 * time.Second,
		TLSHandshakeTimeout:   headerTimeout,
		ResponseHeaderTimeout: headerTimeout,
	}
	defer transport.CloseIdleConnections()

	client := &http.Client{
		Transport: transport,
	}

	if downloadBytes > 0 {
		runSpeedDownload(parentCtx, client, downloadURL, params.Token, downloadBytes, phaseTimeout, result)
	}

	if uploadBytes > 0 && parentCtx.Err() == nil && result.DownloadError != speedTestErrorAuthFailed {
		runSpeedUpload(parentCtx, client, uploadURL, params.Token, uploadBytes, phaseTimeout, result)
	}

	if resolvedLanding != "" {
		result.Chains = []string{params.ProxyName, resolvedLanding}
	} else if route := dialer.route(); route != nil && len(route.chains) > 0 {
		result.Chains = route.chains
	} else if params.ProxyName != "" {
		result.Chains = []string{params.ProxyName}
	}

	if parentCtx.Err() != nil && result.DownloadBps <= 0 && result.UploadBps <= 0 {
		result.Error = speedTestErrorCancelled
		result.Message = "speedtest cancelled"
	}

	return result
}

func runSpeedDownload(
	parent context.Context,
	client *http.Client,
	targetURL string,
	token string,
	maxBytes int64,
	phaseTimeout time.Duration,
	result *SpeedTestResult,
) {
	ctx, cancel := context.WithTimeout(parent, phaseTimeout)
	defer cancel()

	var (
		reqStart    = time.Now()
		firstByteAt time.Time
		traceMu     sync.Mutex
	)
	trace := &httptrace.ClientTrace{
		GotFirstResponseByte: func() {
			traceMu.Lock()
			if firstByteAt.IsZero() {
				firstByteAt = time.Now()
			}
			traceMu.Unlock()
		},
	}

	req, err := http.NewRequestWithContext(httptrace.WithClientTrace(ctx, trace), http.MethodGet, targetURL, nil)
	if err != nil {
		result.DownloadError = probeErrorFailed
		result.DownloadMessage = err.Error()
		return
	}
	applySpeedTestHeaders(req.Header, token)

	resp, err := client.Do(req)
	if err != nil {
		if parent.Err() != nil {
			result.DownloadError = speedTestErrorCancelled
			result.DownloadMessage = "cancelled"
			return
		}
		result.DownloadError = probeErrorKind(err)
		result.DownloadMessage = err.Error()
		return
	}
	defer resp.Body.Close()

	traceMu.Lock()
	ttfbAt := firstByteAt
	traceMu.Unlock()
	if !ttfbAt.IsZero() {
		result.TtfbMs = max(int64(1), ttfbAt.Sub(reqStart).Milliseconds())
	} else {
		result.TtfbMs = max(int64(1), time.Since(reqStart).Milliseconds())
	}

	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		result.DownloadError = speedTestErrorAuthFailed
		result.DownloadMessage = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		result.DownloadError = probeErrorFailed
		result.DownloadMessage = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return
	}

	buf := make([]byte, speedTestChunkSize)
	var (
		totalRead    int64
		bodyStartAt  time.Time
		lastSampleAt time.Time
		checkpoints  []speedCheckpoint
		readErr      error
	)

	for totalRead < maxBytes {
		want := len(buf)
		if remaining := maxBytes - totalRead; remaining < int64(want) {
			want = int(remaining)
		}
		n, err := resp.Body.Read(buf[:want])
		if n > 0 {
			now := time.Now()
			if bodyStartAt.IsZero() {
				bodyStartAt = now
				lastSampleAt = now
			}
			totalRead += int64(n)
			if now.Sub(lastSampleAt) >= speedTestSampleInterval {
				checkpoints = append(checkpoints, speedCheckpoint{
					elapsed: now.Sub(bodyStartAt),
					bytes:   totalRead,
				})
				lastSampleAt = now
			}
		}
		if err != nil {
			if !errors.Is(err, io.EOF) {
				readErr = err
			}
			break
		}
	}

	// Drain trailing EOF briefly when server sent exact byte count so keep-alive
	// can reuse the same TCP/TLS connection for the upload phase.
	if readErr == nil && totalRead == maxBytes {
		var probe [1]byte
		_, _ = resp.Body.Read(probe[:])
	}

	result.DownloadBytes = totalRead
	if bodyStartAt.IsZero() {
		bodyStartAt = reqStart
	}
	totalDur := time.Since(bodyStartAt)

	if readErr != nil {
		if parent.Err() != nil {
			result.DownloadError = speedTestErrorCancelled
			result.DownloadMessage = "cancelled"
			return
		}
		if ctx.Err() != nil && totalRead >= speedTestMinPartialDownBytes && totalDur >= speedTestMinPartialDownTime {
			bps, measuredMs := computeSteadySpeed(checkpoints, totalRead, totalDur)
			result.DownloadBps = bps
			result.DownloadMs = measuredMs
			result.DownloadPartial = true
			return
		}
		result.DownloadError = probeErrorKind(readErr)
		result.DownloadMessage = readErr.Error()
		return
	}

	if totalRead <= 0 {
		result.DownloadError = probeErrorFailed
		result.DownloadMessage = "empty download response"
		return
	}

	bps, measuredMs := computeSteadySpeed(checkpoints, totalRead, totalDur)
	result.DownloadBps = bps
	result.DownloadMs = measuredMs
}

func runSpeedUpload(
	parent context.Context,
	client *http.Client,
	targetURL string,
	token string,
	uploadBytes int64,
	phaseTimeout time.Duration,
	result *SpeedTestResult,
) {
	ctx, cancel := context.WithTimeout(parent, phaseTimeout)
	defer cancel()

	reader := newSpeedUploadReader(uploadBytes)
	var (
		wroteHeadersAt time.Time
		firstRespAt    time.Time
		traceMu        sync.Mutex
	)
	trace := &httptrace.ClientTrace{
		WroteHeaders: func() {
			traceMu.Lock()
			if wroteHeadersAt.IsZero() {
				wroteHeadersAt = time.Now()
			}
			traceMu.Unlock()
		},
		GotFirstResponseByte: func() {
			traceMu.Lock()
			if firstRespAt.IsZero() {
				firstRespAt = time.Now()
			}
			traceMu.Unlock()
		},
	}

	req, err := http.NewRequestWithContext(httptrace.WithClientTrace(ctx, trace), http.MethodPost, targetURL, reader)
	if err != nil {
		result.UploadError = probeErrorFailed
		result.UploadMessage = err.Error()
		return
	}
	req.ContentLength = uploadBytes
	req.Header.Set("Content-Type", "application/octet-stream")
	applySpeedTestHeaders(req.Header, token)

	resp, err := client.Do(req)
	doneAt := time.Now()
	startedAt, totalSent, checkpoints := reader.snapshot()

	traceMu.Lock()
	headersAt := wroteHeadersAt
	respAt := firstRespAt
	traceMu.Unlock()

	if startedAt.IsZero() {
		startedAt = headersAt
	}
	if respAt.IsZero() {
		respAt = doneAt
	}

	if err != nil {
		result.UploadBytes = totalSent
		if parent.Err() != nil {
			result.UploadError = speedTestErrorCancelled
			result.UploadMessage = "cancelled"
			return
		}
		if ctx.Err() != nil && !startedAt.IsZero() && totalSent >= speedTestMinPartialUpBytes {
			totalDur := doneAt.Sub(startedAt)
			if bps, measuredMs := computeUploadPartialSpeed(checkpoints, totalSent, totalDur); bps > 0 {
				result.UploadBps = bps
				result.UploadMs = measuredMs
				result.UploadPartial = true
				return
			}
		}
		result.UploadError = probeErrorKind(err)
		result.UploadMessage = err.Error()
		return
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))

	result.UploadBytes = totalSent
	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		result.UploadError = speedTestErrorAuthFailed
		result.UploadMessage = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return
	}
	if resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusMethodNotAllowed {
		result.UploadError = speedTestErrorUnsupported
		result.UploadMessage = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		result.UploadError = probeErrorFailed
		result.UploadMessage = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return
	}

	if startedAt.IsZero() || totalSent <= 0 {
		result.UploadError = probeErrorFailed
		result.UploadMessage = "upload sent zero bytes"
		return
	}

	// End-to-end duration until server responds 2xx guarantees the remote VPS
	// received the full payload, avoiding local TCP send-buffer inflation.
	totalDur := respAt.Sub(startedAt)
	if totalDur <= 0 {
		totalDur = time.Millisecond
	}
	result.UploadBps = float64(totalSent) / totalDur.Seconds()
	result.UploadMs = max(int64(1), totalDur.Milliseconds())
}
