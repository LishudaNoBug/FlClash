package core

import (
	"context"
	stdtls "crypto/tls"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"os"
	"slices"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

func probeServer(t *testing.T, handler http.HandlerFunc) *httptest.Server {
	t.Helper()
	server := httptest.NewServer(handler)
	t.Cleanup(server.Close)
	return server
}

func withProbeProxies(t *testing.T, names ...string) {
	t.Helper()
	proxies := make(map[string]constant.Proxy, len(names))
	for _, name := range names {
		proxies[name] = namedProxy(name)
	}
	tunnel.UpdateProxies(proxies, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
}

func TestRunProbePinsTheNamedProxy(t *testing.T) {
	var userAgent string
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		userAgent = r.UserAgent()
		w.WriteHeader(http.StatusForbidden)
		_, _ = w.Write([]byte("ip=203.0.113.7\nloc=US\n"))
	})
	withProbeProxies(t, "node-a")

	result := runProbe(context.Background(), probeRequest{
		url:       server.URL + "/trace",
		proxyName: "node-a",
		headers:   map[string]string{"User-Agent": "probe-test"},
		timeout:   2000 * time.Millisecond,
		maxBody:   1024,
	})

	if result == nil {
		t.Fatal("runProbe = nil, want a result")
	}
	if result.Error != "" {
		t.Fatalf("error = %q (%s), want none", result.Error, result.Message)
	}
	if result.StatusCode != http.StatusForbidden {
		t.Errorf("status = %d, want 403", result.StatusCode)
	}
	if result.Body != "ip=203.0.113.7\nloc=US\n" {
		t.Errorf("body = %q", result.Body)
	}
	if !slices.Equal(result.Chains, []string{"node-a"}) {
		t.Errorf("chains = %v, want [node-a]", result.Chains)
	}
	if result.Url != server.URL+"/trace" {
		t.Errorf("url = %q", result.Url)
	}
	if userAgent != "probe-test" {
		t.Errorf("user agent = %q, want the header the caller passed", userAgent)
	}
}

func TestRunProbeFollowsRedirectsAndCapsTheBody(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/" {
			http.Redirect(w, r, "/final", http.StatusFound)
			return
		}
		_, _ = w.Write([]byte(strings.Repeat("x", 100)))
	})
	withProbeProxies(t, "node-a")

	result := runProbe(context.Background(), probeRequest{url: server.URL, proxyName: "node-a", timeout: 2000 * time.Millisecond, maxBody: 8})

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want a success", result)
	}
	if result.StatusCode != http.StatusOK {
		t.Errorf("status = %d, want 200 after the redirect", result.StatusCode)
	}
	if result.Url != server.URL+"/final" {
		t.Errorf("url = %q, want the redirect target", result.Url)
	}
	if len(result.Body) != 8 {
		t.Errorf("body length = %d, want the cap", len(result.Body))
	}
}

func TestReadProbeBodyStopsOnceTheMarkerArrives(t *testing.T) {
	marker := "\"currentTerritory\":\"JP\""
	page := strings.Repeat("x", probeScanChunk-10) + marker + strings.Repeat("y", 4*probeScanChunk)
	var seen int

	body := readProbeBody(strings.NewReader(page), int64(len(page)), func(tail string) bool {
		seen++
		return strings.Contains(tail, marker)
	})

	if !strings.Contains(body, marker) {
		t.Fatalf("body lost the marker that straddled two chunks")
	}
	if len(body) >= len(page) || seen != 2 {
		t.Errorf("read %d of %d bytes in %d chunks, want it to stop at the marker", len(body), len(page), seen)
	}
}

func TestReadProbeBodyKeepsTheCapWithoutAMarker(t *testing.T) {
	page := strings.Repeat("x", 3*probeScanChunk)

	body := readProbeBody(strings.NewReader(page), probeScanChunk+5, func(string) bool { return false })

	if len(body) != probeScanChunk+5 {
		t.Errorf("body length = %d, want the cap", len(body))
	}
}

func TestRunProbeSkipsTheBodyWhenNotAsked(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	})
	withProbeProxies(t, "node-a")

	result := runProbe(context.Background(), probeRequest{url: server.URL, proxyName: "node-a", timeout: 2000 * time.Millisecond})

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want a success", result)
	}
	if result.StatusCode != http.StatusNoContent || result.Body != "" {
		t.Errorf("status = %d body = %q, want 204 with no body", result.StatusCode, result.Body)
	}
}

func TestRunProbeReportsATimeout(t *testing.T) {
	addr := blackHoleServer(t)
	withProbeProxies(t, "node-a")

	start := time.Now()
	result := runProbe(context.Background(), probeRequest{url: "http://" + addr.String(), proxyName: "node-a", timeout: 200 * time.Millisecond})

	if result == nil {
		t.Fatal("runProbe = nil, want a result")
	}
	if result.Error != probeErrorTimeout {
		t.Errorf("error = %q (%s), want timeout", result.Error, result.Message)
	}
	if elapsed := time.Since(start); elapsed > 2*time.Second {
		t.Errorf("took %s, want the caller's budget", elapsed)
	}
}

func TestRunProbeReportsARefusedConnection(t *testing.T) {
	server := probeServer(t, func(http.ResponseWriter, *http.Request) {})
	url := server.URL
	server.Close()
	withProbeProxies(t, "node-a")

	result := runProbe(context.Background(), probeRequest{url: url, proxyName: "node-a", timeout: 2000 * time.Millisecond})

	if result == nil || result.Error != probeErrorFailed {
		t.Fatalf("result = %+v, want a failed probe", result)
	}
	if result.StatusCode != 0 || result.Message == "" {
		t.Errorf("status = %d message = %q, want no status and a reason", result.StatusCode, result.Message)
	}
}

func TestRunProbeRejectsAnUnknownProxyWithoutWaitingForASlot(t *testing.T) {
	for i := 0; i < probeConcurrency; i++ {
		probeSlots <- struct{}{}
	}
	t.Cleanup(func() {
		for i := 0; i < probeConcurrency; i++ {
			<-probeSlots
		}
	})

	done := make(chan *ProbeResult, 1)
	go func() {
		done <- runProbe(context.Background(), probeRequest{url: "http://example.invalid", proxyName: "missing", timeout: 1 * time.Millisecond})
	}()

	select {
	case result := <-done:
		if result == nil || result.Error != probeErrorFailed {
			t.Errorf("result = %+v, want a failed probe", result)
		}
	case <-time.After(time.Second):
		t.Fatal("an unknown proxy queued behind a saturated probe semaphore")
	}
}

func TestRunProbeGivesUpQueueingOnTheDeadline(t *testing.T) {
	for i := 0; i < probeConcurrency; i++ {
		probeSlots <- struct{}{}
	}
	t.Cleanup(func() {
		for i := 0; i < probeConcurrency; i++ {
			<-probeSlots
		}
	})
	withProbeProxies(t, "node-a")

	if result := runProbe(context.Background(), probeRequest{url: "http://example.invalid", proxyName: "node-a", timeout: 50 * time.Millisecond}); result != nil {
		t.Errorf("result = %+v, want nil when no slot was granted", result)
	}
}

func TestRunProbeRoutesThroughTheTunnel(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("routed"))
	})
	withProbeProxies(t, "DIRECT")
	tunnel.OnRunning()
	t.Cleanup(tunnel.OnSuspend)

	result := runProbe(context.Background(), probeRequest{url: server.URL, timeout: 2000 * time.Millisecond, maxBody: 64})

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want a success", result)
	}
	if result.StatusCode != http.StatusOK || result.Body != "routed" {
		t.Errorf("status = %d body = %q", result.StatusCode, result.Body)
	}
	if !slices.Equal(result.Chains, []string{"DIRECT"}) {
		t.Errorf("chains = %v, want the outbound the tunnel picked", result.Chains)
	}
}

// earlyDataProxy stands in for vmess, vless, Shadowsocks and the others whose
// handshake carries the client's first bytes; the tunnel waits 200ms for them.
type earlyDataProxy struct {
	constant.Proxy
	handshake chan []byte
}

func (p *earlyDataProxy) DialContext(ctx context.Context, metadata *constant.Metadata) (constant.Conn, error) {
	conn, err := p.Proxy.DialContext(ctx, metadata)
	if err != nil {
		return nil, err
	}
	return &earlyDataConn{Conn: conn, handshake: p.handshake}, nil
}

type earlyDataConn struct {
	constant.Conn
	handshake chan []byte
	sent      atomic.Bool
}

func (c *earlyDataConn) NeedHandshake() bool {
	return !c.sent.Load()
}

func (c *earlyDataConn) Write(b []byte) (int, error) {
	if !c.sent.Swap(true) {
		c.handshake <- slices.Clone(b)
	}
	return c.Conn.Write(b)
}

func TestRunProbeSendsTheRequestWithTheHandshake(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("routed"))
	})
	handshake := make(chan []byte, 1)
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"DIRECT": &earlyDataProxy{Proxy: namedProxy("DIRECT"), handshake: handshake},
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	tunnel.OnRunning()
	t.Cleanup(tunnel.OnSuspend)

	result := runProbe(context.Background(), probeRequest{url: server.URL, timeout: 2000 * time.Millisecond, maxBody: 64})

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want a success", result)
	}
	if first := <-handshake; len(first) == 0 {
		t.Error("the handshake went out empty: the request waited on the route while the tunnel waited on the request")
	}
	if !slices.Equal(result.Chains, []string{"DIRECT"}) {
		t.Errorf("chains = %v, want the outbound the tunnel picked", result.Chains)
	}
}

func TestRunProbeWaitsOutASuspendedTunnel(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("resumed"))
	})
	withProbeProxies(t, "DIRECT")
	tunnel.OnSuspend()
	t.Cleanup(tunnel.OnSuspend)
	time.AfterFunc(150*time.Millisecond, tunnel.OnRunning)

	result := runProbe(context.Background(), probeRequest{url: server.URL, timeout: 2000 * time.Millisecond, maxBody: 64})

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want the answer once the tunnel runs again", result)
	}
	if result.Body != "resumed" {
		t.Errorf("body = %q", result.Body)
	}
}

func TestRunProbeTimesOutWhileTheTunnelStaysSuspended(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("unreachable"))
	})
	withProbeProxies(t, "DIRECT")
	tunnel.OnSuspend()

	result := runProbe(context.Background(), probeRequest{url: server.URL, timeout: 200 * time.Millisecond})

	if result == nil || result.Error != probeErrorTimeout {
		t.Fatalf("result = %+v, want a timeout", result)
	}
}

func TestHandleHttpProbeScanMarkerAndRedirects(t *testing.T) {
	marker := `,2,1,200,"USA"`
	payload := strings.Repeat("a", 80*1024) + marker + strings.Repeat("b", 120*1024)
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/" {
			http.Redirect(w, r, "/app", http.StatusFound)
			return
		}
		_, _ = w.Write([]byte(payload))
	})
	withProbeProxies(t, "node-a")

	followed := handleHttpProbe(&HttpProbeParams{
		ProxyName:  "node-a",
		Url:        server.URL + "/",
		Timeout:    2000,
		MaxBody:    524288,
		NoRedirect: false,
		ScanMarker: `,2,1,200,"`,
	})
	if followed.Error != "" {
		t.Fatalf("followed error = %q (%s)", followed.Error, followed.Message)
	}
	if followed.StatusCode != http.StatusOK {
		t.Errorf("followed status = %d, want 200", followed.StatusCode)
	}
	if followed.Url != server.URL+"/app" {
		t.Errorf("followed url = %q, want %q", followed.Url, server.URL+"/app")
	}
	if !strings.Contains(followed.Body, marker) {
		t.Errorf("followed body missing marker: %q", followed.Body)
	}
	if len(followed.Body) > 512 {
		t.Errorf("followed body len = %d, want trimmed snippet <= 512", len(followed.Body))
	}

	unfollowed := handleHttpProbe(&HttpProbeParams{
		ProxyName:  "node-a",
		Url:        server.URL + "/",
		Timeout:    2000,
		MaxBody:    2048,
		NoRedirect: true,
	})
	if unfollowed.StatusCode != http.StatusFound || unfollowed.Location != "/app" {
		t.Errorf("unfollowed = status %d location %q, want 302 /app", unfollowed.StatusCode, unfollowed.Location)
	}
}

func TestRunProbeDelayExcludesSlotQueueWait(t *testing.T) {
	server := probeServer(t, func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
	withProbeProxies(t, "node-a")

	for i := 0; i < probeConcurrency; i++ {
		probeSlots <- struct{}{}
	}
	released := false
	defer func() {
		if !released {
			for i := 0; i < probeConcurrency; i++ {
				<-probeSlots
			}
		}
	}()
	time.AfterFunc(180*time.Millisecond, func() {
		<-probeSlots
	})

	result := runProbe(context.Background(), probeRequest{
		url:       server.URL,
		proxyName: "node-a",
		timeout:   2000 * time.Millisecond,
	})
	for i := 0; i < probeConcurrency-1; i++ {
		<-probeSlots
	}
	released = true

	if result == nil || result.Error != "" {
		t.Fatalf("result = %+v, want success", result)
	}
	if result.Delay >= 150 {
		t.Errorf("delay = %dms, want < 150ms (slot wait must not be included)", result.Delay)
	}
}

func TestHandleHttpProbeUtlsNegotiatesHttp11OverH2CapableServer(t *testing.T) {
	var negotiated string
	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.TLS != nil {
			negotiated = r.TLS.NegotiatedProtocol
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ip=203.0.113.9\nloc=US\n"))
	}))
	server.EnableHTTP2 = true
	server.TLS = &stdtls.Config{
		NextProtos: []string{"h2", "http/1.1"},
	}
	server.StartTLS()
	t.Cleanup(server.Close)

	certPEM := pem.EncodeToMemory(&pem.Block{
		Type:  "CERTIFICATE",
		Bytes: server.Certificate().Raw,
	})
	if err := ca.AddCertificate(string(certPEM)); err != nil {
		t.Fatalf("ca.AddCertificate: %v", err)
	}
	t.Cleanup(ca.ResetCertificate)

	withProbeProxies(t, "node-a")

	res := handleHttpProbe(&HttpProbeParams{
		ProxyName: "node-a",
		Url:       server.URL + "/cdn-cgi/trace",
		Timeout:   3000,
		MaxBody:   2048,
		UseUtls:   true,
	})
	if res.Error != "" {
		t.Fatalf("utls probe error = %q (%s)", res.Error, res.Message)
	}
	if res.StatusCode != http.StatusOK {
		t.Errorf("status = %d, want 200", res.StatusCode)
	}
	if negotiated != "http/1.1" {
		t.Errorf("negotiated ALPN = %q, want http/1.1", negotiated)
	}
	if !strings.Contains(res.Body, "loc=US") {
		t.Errorf("body = %q, want loc=US", res.Body)
	}
}

func TestHandleHttpProbeUtlsLiveEndpoints(t *testing.T) {
	if os.Getenv("FLCLASH_LIVE_PROBE_TEST") != "1" {
		t.Skip("set FLCLASH_LIVE_PROBE_TEST=1 to run live HTTPS uTLS probe check")
	}
	withProbeProxies(t, "DIRECT")

	cf := handleHttpProbe(&HttpProbeParams{
		ProxyName: "DIRECT",
		Url:       "https://chatgpt.com/cdn-cgi/trace",
		Timeout:   8000,
		MaxBody:   4096,
		UseUtls:   true,
	})
	if cf.Error != "" || cf.StatusCode != http.StatusOK || !strings.Contains(cf.Body, "loc=") {
		t.Fatalf("chatgpt trace via uTLS failed: %+v", cf)
	}

	gm := handleHttpProbe(&HttpProbeParams{
		ProxyName:  "DIRECT",
		Url:        "https://gemini.google.com/",
		Timeout:    8000,
		MaxBody:    1572864,
		NoRedirect: false,
		UseUtls:    true,
		ScanMarker: `,2,1,200,"`,
	})
	if gm.Error != "" || gm.StatusCode == 0 || gm.Body == "" {
		t.Fatalf("gemini via uTLS failed: %+v", gm)
	}
	t.Logf("live uTLS chatgpt: status=%d delay=%dms len=%d; gemini: status=%d url=%s delay=%dms len=%d hasMarker=%v",
		cf.StatusCode, cf.Delay, len(cf.Body), gm.StatusCode, gm.Url, gm.Delay, len(gm.Body), strings.Contains(gm.Body, `,2,1,200,"`))
}

type slowDialProxy struct {
	constant.Proxy
	dialDelay time.Duration
	dials     *atomic.Int32
}

func (p *slowDialProxy) DialContext(ctx context.Context, metadata *constant.Metadata) (constant.Conn, error) {
	p.dials.Add(1)
	if p.dialDelay > 0 {
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(p.dialDelay):
		}
	}
	return p.Proxy.DialContext(ctx, metadata)
}

func withSlowDialProxy(t *testing.T, name string, dialDelay time.Duration) *atomic.Int32 {
	t.Helper()
	var dials atomic.Int32
	proxies := map[string]constant.Proxy{
		name: &slowDialProxy{
			Proxy:     namedProxy(name),
			dialDelay: dialDelay,
			dials:     &dials,
		},
	}
	tunnel.UpdateProxies(proxies, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	return &dials
}

func TestHandleHttpProbeWarmSamplesReusesConnectionAndExcludesColdDial(t *testing.T) {
	var hits atomic.Int32
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write([]byte(`{"error":"unauthenticated"}`))
	})
	dials := withSlowDialProxy(t, "node-a", 180*time.Millisecond)

	res := handleHttpProbe(&HttpProbeParams{
		ProxyName:   "node-a",
		Url:         server.URL + "/",
		Timeout:     2500,
		MaxBody:     2048,
		NoRedirect:  true,
		WarmSamples: 2,
	})
	if res.Error != "" {
		t.Fatalf("error = %q (%s), want none", res.Error, res.Message)
	}
	if res.StatusCode != http.StatusUnauthorized {
		t.Errorf("status = %d, want 401", res.StatusCode)
	}
	if got := hits.Load(); got != 3 {
		t.Errorf("server hits = %d, want 3 (1 initial + 2 warm)", got)
	}
	if got := dials.Load(); got != 1 {
		t.Errorf("dial count = %d, want 1 (connection must be reused)", got)
	}
	if res.Delay >= 140 {
		t.Errorf("delay = %dms, want < 140ms (cold 180ms dial must be excluded)", res.Delay)
	}
}

func TestHandleHttpProbeWarmSamplesSkipsBlockedStatusAndHandlesClose(t *testing.T) {
	var blockedHits atomic.Int32
	blockedServer := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		blockedHits.Add(1)
		w.WriteHeader(http.StatusForbidden)
		_, _ = w.Write([]byte("blocked"))
	})
	withProbeProxies(t, "node-a")

	blockedRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:   "node-a",
		Url:         blockedServer.URL + "/",
		Timeout:     2000,
		MaxBody:     2048,
		WarmSamples: 2,
	})
	if blockedRes.StatusCode != http.StatusForbidden {
		t.Errorf("status = %d, want 403", blockedRes.StatusCode)
	}
	if got := blockedHits.Load(); got != 1 {
		t.Errorf("blocked hits = %d, want 1 (must not send warm samples after 403)", got)
	}

	var closeHits atomic.Int32
	closeServer := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		closeHits.Add(1)
		w.Header().Set("Connection", "close")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})
	closeRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:   "node-a",
		Url:         closeServer.URL + "/",
		Timeout:     2000,
		MaxBody:     2048,
		WarmSamples: 1,
	})
	if closeRes.Error != "" || closeRes.StatusCode != http.StatusOK {
		t.Fatalf("closeRes = %+v, want 200 ok", closeRes)
	}
	if got := closeHits.Load(); got != 1 {
		t.Errorf("Connection: close hits = %d, want 1 (skip redundant cold redial)", got)
	}
}

func TestHandleHttpProbePreWarmUtlsReusesConnectionForScanPage(t *testing.T) {
	var headHits atomic.Int32
	var getHits atomic.Int32
	marker := `,2,1,200,"USA"`
	payload := strings.Repeat("a", 80*1024) + marker + strings.Repeat("b", 120*1024)

	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodHead {
			headHits.Add(1)
			w.Header().Set("Location", "/app")
			w.WriteHeader(http.StatusFound)
			return
		}
		getHits.Add(1)
		if r.URL.Path == "/" {
			http.Redirect(w, r, "/app", http.StatusFound)
			return
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(payload))
	}))
	server.EnableHTTP2 = true
	server.TLS = &stdtls.Config{
		NextProtos: []string{"h2", "http/1.1"},
	}
	server.StartTLS()
	t.Cleanup(server.Close)

	certPEM := pem.EncodeToMemory(&pem.Block{
		Type:  "CERTIFICATE",
		Bytes: server.Certificate().Raw,
	})
	if err := ca.AddCertificate(string(certPEM)); err != nil {
		t.Fatalf("ca.AddCertificate: %v", err)
	}
	t.Cleanup(ca.ResetCertificate)

	dials := withSlowDialProxy(t, "node-a", 180*time.Millisecond)

	res := handleHttpProbe(&HttpProbeParams{
		ProxyName:  "node-a",
		Url:        server.URL + "/",
		Timeout:    3000,
		MaxBody:    524288,
		NoRedirect: false,
		UseUtls:    true,
		ScanMarker: `,2,1,200,"`,
		PreWarm:    true,
	})
	if res.Error != "" {
		t.Fatalf("error = %q (%s), want none", res.Error, res.Message)
	}
	if res.StatusCode != http.StatusOK {
		t.Errorf("status = %d, want 200", res.StatusCode)
	}
	if !strings.Contains(res.Body, marker) {
		t.Errorf("body missing marker: %q", res.Body)
	}
	if got := headHits.Load(); got != 1 {
		t.Errorf("HEAD hits = %d, want 1", got)
	}
	if got := getHits.Load(); got != 2 {
		t.Errorf("GET hits = %d, want 2 (/ -> /app)", got)
	}
	if got := dials.Load(); got != 1 {
		t.Errorf("dial count = %d, want 1 (GET must reuse pre-warmed uTLS socket)", got)
	}
	if res.Delay >= 140 {
		t.Errorf("delay = %dms, want < 140ms (cold 180ms dial must be excluded)", res.Delay)
	}
}

func TestHandleHttpProbeReportsHandshakeTtfbSamplesHeadersAndHttp2(t *testing.T) {
	var hits atomic.Int32
	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		n := hits.Add(1)
		w.Header().Set("Cf-Mitigated", "challenge")
		w.Header().Set("Retry-After", "42")
		if n == 3 {
			// Simulate a transient 500 during warm sampling so loss is observable.
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	}))
	server.EnableHTTP2 = true
	server.TLS = &stdtls.Config{
		NextProtos: []string{"h2", "http/1.1"},
	}
	server.StartTLS()
	t.Cleanup(server.Close)

	certPEM := pem.EncodeToMemory(&pem.Block{
		Type:  "CERTIFICATE",
		Bytes: server.Certificate().Raw,
	})
	if err := ca.AddCertificate(string(certPEM)); err != nil {
		t.Fatalf("ca.AddCertificate: %v", err)
	}
	t.Cleanup(ca.ResetCertificate)

	withSlowDialProxy(t, "node-h2", 60*time.Millisecond)

	res := handleHttpProbe(&HttpProbeParams{
		ProxyName:       "node-h2",
		Url:             server.URL + "/models",
		Timeout:         3000,
		MaxBody:         256,
		WarmSamples:     3,
		WarmSampleGapMs: 10,
		PreferHTTP2:     true,
	})
	if res.Error != "" {
		t.Fatalf("error = %q (%s), want none", res.Error, res.Message)
	}
	if res.Protocol != "HTTP/2.0" {
		t.Errorf("protocol = %q, want HTTP/2.0", res.Protocol)
	}
	if res.HandshakeMs < 40 {
		t.Errorf("handshakeMs = %d, want >= 40ms (includes 60ms dial)", res.HandshakeMs)
	}
	if res.CfMitigated != "challenge" {
		t.Errorf("cfMitigated = %q, want challenge", res.CfMitigated)
	}
	if res.RetryAfter != "42" {
		t.Errorf("retryAfter = %q, want 42", res.RetryAfter)
	}
	if res.SampleAttempts != 2 || len(res.Samples) != 1 {
		t.Errorf("samples = %v (attempts=%d), want 1 success out of 2 attempts before 500 stop", res.Samples, res.SampleAttempts)
	}
}

func TestHandleHttpProbeCheckWebSocketUpgrade(t *testing.T) {
	var gotUpgrade, gotKey, gotVersion string
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		gotUpgrade = r.Header.Get("Upgrade")
		gotKey = r.Header.Get("Sec-WebSocket-Key")
		gotVersion = r.Header.Get("Sec-WebSocket-Version")
		if r.URL.Path == "/cf" {
			w.Header().Set("Cf-Mitigated", "challenge")
			w.WriteHeader(http.StatusForbidden)
			_, _ = w.Write([]byte("<html>Just a moment...</html>"))
			return
		}
		hj, ok := w.(http.Hijacker)
		if !ok {
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		conn, rw, err := hj.Hijack()
		if err != nil {
			return
		}
		defer func() { _ = conn.Close() }()
		_, _ = rw.WriteString("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
		_ = rw.Flush()
	})
	withProbeProxies(t, "node-ws")

	okRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:      "node-ws",
		Url:            server.URL + "/ws",
		Timeout:        2000,
		CheckWebSocket: true,
	})
	if okRes.Error != "" || okRes.StatusCode != http.StatusSwitchingProtocols {
		t.Fatalf("ws res = %+v, want 101 Switching Protocols", okRes)
	}
	if !strings.EqualFold(gotUpgrade, "websocket") || gotKey == "" || gotVersion != "13" {
		t.Errorf("ws headers = upgrade:%q key:%q ver:%q, want websocket/non-empty/13", gotUpgrade, gotKey, gotVersion)
	}

	cfRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:      "node-ws",
		Url:            server.URL + "/cf",
		Timeout:        2000,
		MaxBody:        1024,
		CheckWebSocket: true,
	})
	if cfRes.StatusCode != http.StatusForbidden || cfRes.CfMitigated != "challenge" {
		t.Errorf("cf ws res = status:%d cf:%q, want 403 challenge", cfRes.StatusCode, cfRes.CfMitigated)
	}
}
