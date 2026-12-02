package core

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"github.com/metacubex/http"
	"github.com/metacubex/http/httptrace"
	mtls "github.com/metacubex/tls"
	"io"
	"net"
	"net/netip"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	N "github.com/metacubex/mihomo/common/net"
	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/component/resolver"
	tlsC "github.com/metacubex/mihomo/component/tls"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

const (
	probeConcurrency    = 24
	defaultProbeTimeout = 10 * time.Second
	probeErrorTimeout   = "timeout"
	probeErrorFailed    = "failed"

	probeTunnelPoll = 50 * time.Millisecond

	probeScanChunk   = 32 * 1024
	probeScanOverlap = 256

	httpProbeDefaultMaxBody     = 8 * 1024
	httpProbeMaxBodyCap         = 64 * 1024
	httpProbeScanMaxBodyCap     = 2 * 1024 * 1024
	httpProbeScanSnippetRadius  = 128
	httpProbeScanTailMargin     = 16
	httpProbeMaxWarmSamples     = 5
	httpProbeMaxWarmSampleGapMs = 1500
	httpProbeWarmDrainCap       = 64 * 1024
	httpProbeMaxWarmBudget      = 10000 * time.Millisecond
	httpProbeMaxTlsHandshake    = 4000 * time.Millisecond
)

var (
	probeSlots = make(slots, probeConcurrency)

	pendingProbeRoutes sync.Map
)

type probeRoute struct {
	chains []string
}

// probeDialer opens one connection per dial, either pinned to a proxy or
// routed through the tunnel like any inbound connection, and keeps the route
// of the most recent one, which after redirects is the one that produced the
// final response.
type probeDialer struct {
	proxy     constant.Proxy
	ipVersion string

	mu    sync.Mutex
	last  *routedConn
	dials []*routedConn
}

func resolveAddressForIPVersion(ctx context.Context, address, ipVersion string) (string, error) {
	mode := strings.ToLower(strings.TrimSpace(ipVersion))
	if mode != "ipv4" && mode != "ipv6" {
		return address, nil
	}
	host, port, err := net.SplitHostPort(address)
	if err != nil {
		return "", err
	}
	if addr, parseErr := netip.ParseAddr(host); parseErr == nil {
		addr = addr.Unmap()
		if (mode == "ipv4" && addr.Is4()) || (mode == "ipv6" && addr.Is6()) {
			return net.JoinHostPort(addr.String(), port), nil
		}
		return "", fmt.Errorf("address %s does not match requested %s", host, mode)
	}
	var resolved netip.Addr
	if mode == "ipv4" {
		if ip, rErr := resolver.ResolveIPv4(ctx, host); rErr == nil && ip.Is4() {
			resolved = ip.Unmap()
		} else if ips, sErr := net.DefaultResolver.LookupNetIP(ctx, "ip4", host); sErr == nil && len(ips) > 0 {
			resolved = ips[0].Unmap()
		} else if sErr != nil {
			return "", sErr
		} else {
			return "", rErr
		}
	} else {
		// Query AAAA even if Mihomo's global DisableIPv6 flag is set: the remote
		// proxy exit may still have IPv6 connectivity and trigger STACK_SPLIT.
		if resolver.DefaultResolver != nil && resolver.DefaultResolver.Invalid() {
			if ips, rErr := resolver.DefaultResolver.LookupIPv6(ctx, host); rErr == nil && len(ips) > 0 {
				resolved = ips[0].Unmap()
			}
		}
		if !resolved.IsValid() {
			if ips, sErr := net.DefaultResolver.LookupNetIP(ctx, "ip6", host); sErr == nil && len(ips) > 0 {
				resolved = ips[0].Unmap()
			} else if sErr != nil {
				return "", sErr
			} else {
				return "", resolver.ErrIPNotFound
			}
		}
	}
	return net.JoinHostPort(resolved.String(), port), nil
}

func probeMetadata(address string) (*constant.Metadata, error) {
	metadata := &constant.Metadata{
		NetWork: constant.TCP,
		Type:    constant.INNER,
		DNSMode: constant.DNSNormal,
		Process: constant.MihomoName,
	}
	if err := metadata.SetRemoteAddress(address); err != nil {
		return nil, err
	}
	return metadata, nil
}

func (d *probeDialer) dial(ctx context.Context, _ string, address string) (net.Conn, error) {
	dialAddr, err := resolveAddressForIPVersion(ctx, address, d.ipVersion)
	if err != nil {
		return nil, err
	}
	metadata, err := probeMetadata(dialAddr)
	if err != nil {
		return nil, err
	}
	attempt := d.track(address)
	if d.proxy != nil {
		conn, err := d.proxy.DialContext(ctx, metadata)
		if err != nil {
			return nil, err
		}
		attempt.settle(&probeRoute{chains: conn.Chains()})
		d.remember(attempt)
		return conn, nil
	}
	if err := awaitTunnel(ctx); err != nil {
		return nil, err
	}
	local, remote := N.Pipe()
	attempt.Conn = local
	attempt.metadata = metadata
	pendingProbeRoutes.Store(metadata, attempt)
	go tunnel.Tunnel.HandleTCPConn(remote, metadata)
	d.remember(attempt)
	return attempt, nil
}

// Applying a config suspends the tunnel before the route epoch moves, so a
// connection refused in that window would come back as a failure the host
// still takes for the current route.
func awaitTunnel(ctx context.Context) error {
	for tunnel.Status() == tunnel.Suspend {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(probeTunnelPoll):
		}
	}
	return nil
}

func (d *probeDialer) track(address string) *routedConn {
	attempt := &routedConn{address: address}
	d.mu.Lock()
	defer d.mu.Unlock()
	d.dials = append(d.dials, attempt)
	return attempt
}

func (d *probeDialer) remember(conn *routedConn) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.last = conn
}

func (d *probeDialer) dialCount() int {
	d.mu.Lock()
	defer d.mu.Unlock()
	return len(d.dials)
}

// A connection that never reached the tracker, a failed one, is matched
// again for where it would have left.
func (d *probeDialer) hits(proxyName string) []RouteHit {
	d.mu.Lock()
	dials := slices.Clone(d.dials)
	d.mu.Unlock()
	var hits []RouteHit
	for _, dial := range dials {
		hit := RouteHit{Host: dial.address, Proxy: proxyName}
		if route := dial.resolve(); route != nil {
			hit.Exit = exitOfChains(route.chains)
		} else {
			hit.Exit = resolveExit(dial.address, proxyName)
		}
		hits = withHit(hits, hit)
	}
	return hits
}

func withHit(hits []RouteHit, hit RouteHit) []RouteHit {
	for index := range hits {
		if hits[index].Host == hit.Host && hits[index].Proxy == hit.Proxy {
			hits[index] = hit
			return hits
		}
	}
	return append(hits, hit)
}

// hitRecorder gathers the hits of every request one answer is made from.
type hitRecorder struct {
	mu   sync.Mutex
	hits []RouteHit
}

func (r *hitRecorder) add(hits []RouteHit) {
	if r == nil {
		return
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, hit := range hits {
		r.hits = withHit(r.hits, hit)
	}
}

func (r *hitRecorder) list() []RouteHit {
	r.mu.Lock()
	defer r.mu.Unlock()
	return slices.Clone(r.hits)
}

func (d *probeDialer) route() *probeRoute {
	d.mu.Lock()
	last := d.last
	d.mu.Unlock()
	if last == nil {
		return nil
	}
	return last.resolve()
}

// The tunnel registers the tracker, which settles the route, before it relays
// the first byte back, so the request never has to wait for the route.
type routedConn struct {
	net.Conn
	metadata *constant.Metadata
	address  string

	mu    sync.Mutex
	route *probeRoute
}

func (c *routedConn) Close() error {
	pendingProbeRoutes.CompareAndDelete(c.metadata, c)
	return c.Conn.Close()
}

func (c *routedConn) resolve() *probeRoute {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.route
}

func (c *routedConn) settle(route *probeRoute) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.route = route
}

func notifyProbeRoute(tracker statistic.Tracker) {
	info := tracker.Info()
	pending, ok := pendingProbeRoutes.LoadAndDelete(info.Metadata)
	if !ok {
		return
	}
	pending.(*routedConn).settle(&probeRoute{chains: append([]string(nil), info.Chain...)})
}

func probeErrorKind(err error) string {
	var netErr net.Error
	if errors.Is(err, context.DeadlineExceeded) || (errors.As(err, &netErr) && netErr.Timeout()) {
		return probeErrorTimeout
	}
	return probeErrorFailed
}

type probeRequest struct {
	method           string
	url              string
	proxyName        string
	previewProfileID int64
	headers          map[string]string
	body             []byte
	timeout          time.Duration
	maxBody          int64

	// A followed redirect loses the Location that Netflix names its region in.
	noRedirect bool

	// useUtls impersonates Chrome's TLS ClientHello while forcing ALPN to
	// http/1.1 so http.Transport never negotiates h2 over a non-h2 dialer.
	useUtls bool

	// until sees the latest chunk and probeScanOverlap bytes before it.
	until func(tail string) bool

	// warmSamples sends follow-up GET requests over the kept-alive connection
	// after a small-body probe succeeds so Delay excludes cold handshake cost.
	warmSamples int

	// warmSampleGap sleeps briefly between warm samples so jitter/loss reflect
	// real variance instead of a microsecond burst.
	warmSampleGap time.Duration

	// preWarm sends a single HEAD before GET on the same transport so large
	// streamed pages can still exclude cold TCP/TLS handshake cost without
	// downloading the body twice.
	preWarm bool

	// disableKeepAlives forces a fresh cold connection for true handshake measurement.
	disableKeepAlives bool

	// preferHTTP2 lets standard TLS negotiate HTTP/2 (h2) and reports Protocol.
	preferHTTP2 bool

	// checkWebSocket sends an RFC 6455 Upgrade handshake over HTTP/1.1.
	checkWebSocket bool

	// ipVersion ("ipv4" | "ipv6") resolves the target hostname to a literal IP
	// of that family before dialing the proxy while preserving TLS SNI & Host.
	ipVersion string

	recorder *hitRecorder
}

type HttpProbeParams struct {
	ProxyName         string            `json:"proxy-name"`
	Url               string            `json:"url"`
	Method            string            `json:"method,omitempty"`
	Headers           map[string]string `json:"headers,omitempty"`
	Timeout           int64             `json:"timeout"`
	MaxBody           int64             `json:"max-body,omitempty"`
	NoRedirect        bool              `json:"no-redirect,omitempty"`
	UseUtls           bool              `json:"use-utls,omitempty"`
	ScanMarker        string            `json:"scan-marker,omitempty"`
	PreviewProfileID  int64             `json:"preview-profile-id,omitempty"`
	WarmSamples       int               `json:"warm-samples,omitempty"`
	WarmSampleGapMs   int               `json:"warm-sample-gap-ms,omitempty"`
	PreWarm           bool              `json:"pre-warm,omitempty"`
	DisableKeepAlives bool              `json:"disable-keep-alives,omitempty"`
	PreferHTTP2       bool              `json:"prefer-http2,omitempty"`
	CheckWebSocket    bool              `json:"check-websocket,omitempty"`
	IPVersion         string            `json:"ip-version,omitempty"`
}

type HttpProbeResult struct {
	StatusCode     int      `json:"status-code,omitempty"`
	Delay          int64    `json:"delay,omitempty"`
	HandshakeMs    int64    `json:"handshake-ms,omitempty"`
	TtfbMs         int64    `json:"ttfb-ms,omitempty"`
	Samples        []int64  `json:"samples,omitempty"`
	SampleAttempts int      `json:"sample-attempts,omitempty"`
	ReusedSamples  int      `json:"reused-samples,omitempty"`
	Protocol       string   `json:"protocol,omitempty"`
	CfMitigated    string   `json:"cf-mitigated,omitempty"`
	RetryAfter     string   `json:"retry-after,omitempty"`
	Location       string   `json:"location,omitempty"`
	Body           string   `json:"body,omitempty"`
	Url            string   `json:"url,omitempty"`
	Chains         []string `json:"chains,omitempty"`
	Error          string   `json:"error,omitempty"`
	Message        string   `json:"message,omitempty"`
	CoreEpoch      uint64   `json:"core-epoch,omitempty"`
	RouteVersion   uint64   `json:"route-version,omitempty"`
}

func handleHttpProbe(params *HttpProbeParams) *HttpProbeResult {
	if params == nil || strings.TrimSpace(params.Url) == "" {
		return &HttpProbeResult{Error: probeErrorFailed, Message: "missing url", Chains: []string{}}
	}
	timeout := timeoutFromMillis(params.Timeout, defaultProbeTimeout)
	headers := make(map[string]string, len(params.Headers)+2)
	headers["User-Agent"] = browserUserAgent
	headers["Accept-Language"] = "en-US,en;q=0.9"
	for k, v := range params.Headers {
		headers[k] = v
	}

	maxBody := params.MaxBody
	if params.ScanMarker != "" {
		if maxBody <= 0 {
			maxBody = 512 * 1024
		}
		if maxBody > httpProbeScanMaxBodyCap {
			maxBody = httpProbeScanMaxBodyCap
		}
	} else if maxBody > httpProbeMaxBodyCap {
		maxBody = httpProbeMaxBodyCap
	}

	var until func(string) bool
	marker := params.ScanMarker
	if marker != "" {
		until = func(tail string) bool {
			idx := strings.Index(tail, marker)
			return idx >= 0 && idx+len(marker)+httpProbeScanTailMargin <= len(tail)
		}
	}

	warmSamples := params.WarmSamples
	if warmSamples < 0 {
		warmSamples = 0
	} else if warmSamples > httpProbeMaxWarmSamples {
		warmSamples = httpProbeMaxWarmSamples
	}
	warmSampleGapMs := params.WarmSampleGapMs
	if warmSampleGapMs < 0 {
		warmSampleGapMs = 0
	} else if warmSampleGapMs > httpProbeMaxWarmSampleGapMs {
		warmSampleGapMs = httpProbeMaxWarmSampleGapMs
	}

	res := runProbe(context.Background(), probeRequest{
		method:            params.Method,
		url:               params.Url,
		proxyName:         params.ProxyName,
		previewProfileID:  params.PreviewProfileID,
		headers:           headers,
		timeout:           timeout,
		maxBody:           maxBody,
		noRedirect:        params.NoRedirect,
		useUtls:           params.UseUtls,
		until:             until,
		warmSamples:       warmSamples,
		warmSampleGap:     time.Duration(warmSampleGapMs) * time.Millisecond,
		preWarm:           params.PreWarm,
		disableKeepAlives: params.DisableKeepAlives,
		preferHTTP2:       params.PreferHTTP2,
		checkWebSocket:    params.CheckWebSocket,
		ipVersion:         params.IPVersion,
	})
	if res == nil {
		epoch, version := routeStamp()
		return &HttpProbeResult{
			Url:          params.Url,
			Chains:       []string{},
			Error:        probeErrorTimeout,
			Message:      "probe slot timeout",
			CoreEpoch:    epoch,
			RouteVersion: version,
		}
	}

	location := ""
	cfMitigated := ""
	retryAfter := ""
	if res.header != nil {
		location = res.header.Get("Location")
		cfMitigated = res.header.Get("Cf-Mitigated")
		retryAfter = res.header.Get("Retry-After")
	}
	body := res.Body
	if marker != "" {
		body = trimScanBody(body, marker)
	}
	return &HttpProbeResult{
		StatusCode:     res.StatusCode,
		Delay:          res.Delay,
		HandshakeMs:    res.HandshakeMs,
		TtfbMs:         res.TtfbMs,
		Samples:        res.Samples,
		SampleAttempts: res.SampleAttempts,
		ReusedSamples:  res.ReusedSamples,
		Protocol:       res.Protocol,
		CfMitigated:    cfMitigated,
		RetryAfter:     retryAfter,
		Location:       location,
		Body:           body,
		Url:            res.Url,
		Chains:         res.Chains,
		Error:          res.Error,
		Message:        res.Message,
		CoreEpoch:      res.CoreEpoch,
		RouteVersion:   res.RouteVersion,
	}
}

func trimScanBody(body, marker string) string {
	if body == "" {
		return ""
	}
	if idx := strings.Index(body, marker); idx >= 0 {
		start := max(0, idx-httpProbeScanSnippetRadius)
		end := min(len(body), idx+len(marker)+httpProbeScanSnippetRadius)
		return body[start:end]
	}
	if len(body) > httpProbeDefaultMaxBody {
		return body[:httpProbeDefaultMaxBody]
	}
	return body
}

type ProbeResult struct {
	StatusCode     int
	Delay          int64
	HandshakeMs    int64
	TtfbMs         int64
	Samples        []int64
	SampleAttempts int
	ReusedSamples  int
	Protocol       string
	Body           string
	Url            string
	Chains         []string
	Error          string
	Message        string
	CoreEpoch      uint64
	RouteVersion   uint64

	header    http.Header
	lowerBody string
	hits      []RouteHit
}

type probeTiming struct {
	mu              sync.Mutex
	getConnAt       time.Time
	gotConnAt       time.Time
	tlsDoneAt       time.Time
	wroteHeadersAt  time.Time
	firstByteAt     time.Time
	reused          bool
	utlsHandshakeMs int64
}

func (t *probeTiming) handshakeMs() int64 {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.reused {
		return 0
	}
	if t.utlsHandshakeMs > 0 {
		return t.utlsHandshakeMs
	}
	if t.getConnAt.IsZero() {
		return 0
	}
	end := t.gotConnAt
	if !t.tlsDoneAt.IsZero() && (end.IsZero() || t.tlsDoneAt.After(end)) {
		end = t.tlsDoneAt
	}
	if end.IsZero() || end.Before(t.getConnAt) {
		return 0
	}
	return end.Sub(t.getConnAt).Milliseconds()
}

func (t *probeTiming) ttfbMs(fallback int64) int64 {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.firstByteAt.IsZero() {
		return fallback
	}
	if !t.wroteHeadersAt.IsZero() && !t.firstByteAt.Before(t.wroteHeadersAt) {
		return max(int64(1), t.firstByteAt.Sub(t.wroteHeadersAt).Milliseconds())
	}
	if !t.gotConnAt.IsZero() && !t.firstByteAt.Before(t.gotConnAt) {
		return max(int64(1), t.firstByteAt.Sub(t.gotConnAt).Milliseconds())
	}
	return fallback
}

func randomWebSocketKey() string {
	var nonce [16]byte
	_, _ = rand.Read(nonce[:])
	return base64.StdEncoding.EncodeToString(nonce[:])
}

// runProbe returns nil when the request never got a slot before its deadline.
func runProbe(parent context.Context, req probeRequest) *ProbeResult {
	result := &ProbeResult{Url: req.url, Chains: []string{}}
	result.CoreEpoch, result.RouteVersion = routeStamp()
	fail := func(err error) *ProbeResult {
		result.Error = probeErrorKind(err)
		result.Message = err.Error()
		return result
	}

	dialer := &probeDialer{ipVersion: req.ipVersion}
	if req.proxyName != "" {
		dialer.proxy = lookupProxyIn(req.previewProfileID, req.proxyName)
		if dialer.proxy == nil {
			if req.previewProfileID <= 0 {
				result.hits = []RouteHit{{Proxy: req.proxyName}}
				req.recorder.add(result.hits)
			}
			return fail(fmt.Errorf("proxy %q is not part of the applied config", req.proxyName))
		}
	}
	if req.previewProfileID <= 0 {
		defer func() {
			result.hits = dialer.hits(req.proxyName)
			req.recorder.add(result.hits)
		}()
	}
	tlsConfig, err := ca.GetTLSConfig(ca.Option{})
	if err != nil {
		return fail(err)
	}

	timeout := req.timeout
	if timeout <= 0 {
		timeout = defaultProbeTimeout
	}
	if !probeSlots.acquireWithin(parent, timeout) {
		return nil
	}
	defer probeSlots.release()

	ctx, cancel := context.WithTimeout(parent, timeout)
	defer cancel()

	var body io.Reader
	if len(req.body) > 0 && !req.checkWebSocket {
		body = bytes.NewReader(req.body)
	}
	method := req.method
	if req.checkWebSocket || method == "" {
		method = http.MethodGet
	}

	timing := &probeTiming{}
	var traceEnabled atomic.Bool
	traceEnabled.Store(true)
	trace := &httptrace.ClientTrace{
		GetConn: func(string) {
			if !traceEnabled.Load() {
				return
			}
			timing.mu.Lock()
			if timing.getConnAt.IsZero() {
				timing.getConnAt = time.Now()
			}
			timing.mu.Unlock()
		},
		GotConn: func(info httptrace.GotConnInfo) {
			if !traceEnabled.Load() {
				return
			}
			timing.mu.Lock()
			if timing.gotConnAt.IsZero() {
				timing.gotConnAt = time.Now()
				timing.reused = info.Reused
			}
			timing.mu.Unlock()
		},
		TLSHandshakeDone: func(_ mtls.ConnectionState, hsErr error) {
			if !traceEnabled.Load() || hsErr != nil {
				return
			}
			timing.mu.Lock()
			if timing.tlsDoneAt.IsZero() {
				timing.tlsDoneAt = time.Now()
			}
			timing.mu.Unlock()
		},
		WroteHeaders: func() {
			if !traceEnabled.Load() {
				return
			}
			timing.mu.Lock()
			if timing.wroteHeadersAt.IsZero() {
				timing.wroteHeadersAt = time.Now()
			}
			timing.mu.Unlock()
		},
		GotFirstResponseByte: func() {
			if !traceEnabled.Load() {
				return
			}
			timing.mu.Lock()
			if timing.firstByteAt.IsZero() {
				timing.firstByteAt = time.Now()
			}
			timing.mu.Unlock()
		},
	}

	request, err := http.NewRequestWithContext(httptrace.WithClientTrace(ctx, trace), method, req.url, body)
	if err != nil {
		return fail(err)
	}
	for name, value := range req.headers {
		request.Header.Set(name, value)
	}
	if req.checkWebSocket {
		request.Header.Set("Connection", "Upgrade")
		request.Header.Set("Upgrade", "websocket")
		request.Header.Set("Sec-WebSocket-Version", "13")
		request.Header.Set("Sec-WebSocket-Key", randomWebSocketKey())
	}

	tlsTimeout := min(timeout, httpProbeMaxTlsHandshake)
	transport := &http.Transport{
		DialContext:         dialer.dial,
		TLSClientConfig:     tlsConfig,
		TLSHandshakeTimeout: tlsTimeout,
		DisableKeepAlives:   req.disableKeepAlives || req.checkWebSocket,
		ForceAttemptHTTP2:   req.preferHTTP2 && !req.useUtls && !req.checkWebSocket,
		MaxIdleConns:        2,
		MaxIdleConnsPerHost: 2,
		IdleConnTimeout:     timeout,
	}
	if req.useUtls {
		transport.ForceAttemptHTTP2 = false
		transport.DialTLSContext = func(ctx context.Context, network, addr string) (net.Conn, error) {
			dialStart := time.Now()
			rawConn, dialErr := dialer.dial(ctx, network, addr)
			if dialErr != nil {
				return nil, dialErr
			}
			host, _, splitErr := net.SplitHostPort(addr)
			if splitErr != nil {
				host = addr
			}
			uConfig := tlsC.UConfig(tlsConfig.Clone())
			uConfig.ServerName = host
			fp, ok := tlsC.GetFingerprint("chrome")
			if !ok {
				_ = rawConn.Close()
				return nil, errors.New("chrome utls fingerprint unavailable")
			}
			uConn := tlsC.UClient(rawConn, uConfig, fp)
			if hsErr := tlsC.BuildWebsocketHandshakeState(uConn); hsErr != nil {
				_ = rawConn.Close()
				return nil, hsErr
			}
			hsCtx, hsCancel := context.WithTimeout(ctx, tlsTimeout)
			hsErr := uConn.HandshakeContext(hsCtx)
			hsCancel()
			if hsErr != nil {
				_ = rawConn.Close()
				return nil, hsErr
			}
			if traceEnabled.Load() {
				elapsed := time.Since(dialStart).Milliseconds()
				timing.mu.Lock()
				if timing.utlsHandshakeMs == 0 {
					timing.utlsHandshakeMs = max(int64(1), elapsed)
				}
				timing.mu.Unlock()
			}
			return uConn, nil
		}
	}
	defer transport.CloseIdleConnections()
	client := &http.Client{Transport: transport}
	if req.noRedirect || req.checkWebSocket {
		client.CheckRedirect = func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		}
	}

	if req.preWarm && !req.disableKeepAlives && !req.checkWebSocket && method == http.MethodGet && len(req.body) == 0 {
		traceEnabled.Store(false)
		preWarmConnection(ctx, transport, req.url, req.headers)
		traceEnabled.Store(true)
		if ctx.Err() != nil {
			return fail(ctx.Err())
		}
	}

	start := time.Now()
	response, err := client.Do(request)
	traceEnabled.Store(false)
	if err != nil {
		return fail(err)
	}
	coldDelay := time.Since(start).Milliseconds()
	result.Delay = coldDelay
	result.HandshakeMs = timing.handshakeMs()
	result.TtfbMs = timing.ttfbMs(coldDelay)
	result.Protocol = response.Proto
	result.StatusCode = response.StatusCode
	result.header = response.Header
	result.Url = response.Request.URL.String()
	result.Samples = []int64{coldDelay}
	result.SampleAttempts = 1
	if route := dialer.route(); route != nil {
		result.Chains = route.chains
	}
	if req.maxBody > 0 && response.StatusCode != http.StatusSwitchingProtocols {
		result.Body = readProbeBody(response.Body, req.maxBody, req.until)
	}
	wantWarmFollowup := req.warmSamples > 0 &&
		!req.preWarm &&
		!req.disableKeepAlives &&
		!req.checkWebSocket &&
		req.until == nil &&
		len(req.body) == 0 &&
		(method == http.MethodGet || method == http.MethodHead) &&
		shouldWarmProbeStatus(response.StatusCode) &&
		!response.Close
	canReuse := false
	if wantWarmFollowup {
		canReuse = drainForReuse(response.Body, httpProbeWarmDrainCap)
	}
	_ = response.Body.Close()

	if wantWarmFollowup && canReuse {
		warmSamples := min(req.warmSamples, httpProbeMaxWarmSamples)
		warmBudget := min(timeout, httpProbeMaxWarmBudget)
		reused, redialed, attempts := collectWarmSamples(
			parent,
			client,
			dialer,
			method,
			result.Url,
			req.headers,
			warmSamples,
			warmBudget,
			req.warmSampleGap,
		)
		if len(reused) > 0 {
			result.Delay = medianInt64(reused)
			result.Samples = reused
			result.SampleAttempts = attempts
			result.ReusedSamples = len(reused)
		} else if len(redialed) > 0 {
			result.Delay = min(coldDelay, medianInt64(redialed))
			result.Samples = redialed
			result.SampleAttempts = attempts
		} else if attempts > 0 {
			result.SampleAttempts = 1 + attempts
		}
	}
	return result
}

func shouldWarmProbeStatus(statusCode int) bool {
	return statusCode > 0 &&
		statusCode != http.StatusForbidden &&
		statusCode != http.StatusTooManyRequests &&
		statusCode < http.StatusInternalServerError
}

// drainForReuse reads any remaining bytes up to limit so Go's http.Transport
// can return the underlying connection to its keep-alive idle pool.
func drainForReuse(body io.Reader, limit int64) bool {
	_, err := io.CopyN(io.Discard, body, limit+1)
	return errors.Is(err, io.EOF)
}

func preWarmConnection(
	ctx context.Context,
	transport *http.Transport,
	targetUrl string,
	headers map[string]string,
) {
	warmReq, err := http.NewRequestWithContext(ctx, http.MethodHead, targetUrl, nil)
	if err != nil {
		return
	}
	for name, value := range headers {
		warmReq.Header.Set(name, value)
	}
	warmClient := &http.Client{
		Transport: transport,
		CheckRedirect: func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
	resp, err := warmClient.Do(warmReq)
	if err != nil {
		return
	}
	_ = drainForReuse(resp.Body, httpProbeWarmDrainCap)
	_ = resp.Body.Close()
}

func collectWarmSamples(
	parent context.Context,
	client *http.Client,
	dialer *probeDialer,
	method string,
	targetUrl string,
	headers map[string]string,
	count int,
	perSampleTimeout time.Duration,
	sampleGap time.Duration,
) (reused []int64, redialed []int64, attempts int) {
	for i := 0; i < count; i++ {
		if parent.Err() != nil {
			break
		}
		if i > 0 && sampleGap > 0 {
			timer := time.NewTimer(sampleGap)
			select {
			case <-parent.Done():
				timer.Stop()
				return reused, redialed, attempts
			case <-timer.C:
			}
		}
		attempts++
		sampleCtx, cancel := context.WithTimeout(parent, perSampleTimeout)
		warmReq, err := http.NewRequestWithContext(sampleCtx, method, targetUrl, nil)
		if err != nil {
			cancel()
			continue
		}
		for name, value := range headers {
			warmReq.Header.Set(name, value)
		}
		dialsBefore := dialer.dialCount()
		warmStart := time.Now()
		resp, err := client.Do(warmReq)
		if err != nil {
			cancel()
			continue
		}
		delayMs := time.Since(warmStart).Milliseconds()
		reusedConn := dialer.dialCount() == dialsBefore
		drained := drainForReuse(resp.Body, httpProbeWarmDrainCap)
		_ = resp.Body.Close()
		cancel()

		if !shouldWarmProbeStatus(resp.StatusCode) {
			break
		}
		if reusedConn {
			reused = append(reused, delayMs)
		} else {
			redialed = append(redialed, delayMs)
		}
		if resp.Close || !drained {
			break
		}
	}
	return reused, redialed, attempts
}

func medianInt64(values []int64) int64 {
	if len(values) == 0 {
		return 0
	}
	sorted := slices.Clone(values)
	slices.Sort(sorted)
	mid := len(sorted) / 2
	if len(sorted)%2 == 1 {
		return sorted[mid]
	}
	return (sorted[mid-1] + sorted[mid]) / 2
}

func readProbeBody(body io.Reader, maxBody int64, until func(string) bool) string {
	limited := io.LimitReader(body, maxBody)
	if until == nil {
		payload, _ := io.ReadAll(limited)
		return string(payload)
	}
	var buffer bytes.Buffer
	chunk := make([]byte, probeScanChunk)
	for {
		n, err := limited.Read(chunk)
		if n > 0 {
			start := max(0, buffer.Len()-probeScanOverlap)
			buffer.Write(chunk[:n])
			if until(string(buffer.Bytes()[start:])) {
				break
			}
		}
		if err != nil {
			break
		}
	}
	return buffer.String()
}
