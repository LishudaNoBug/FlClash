package core

import (
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/tunnel"
	D "github.com/miekg/dns"
)

func TestHandlePreviewProfileIsolatedFromActiveTunnel(t *testing.T) {
	t.Cleanup(handleClearPreview)
	withProbeProxies(t, "active-node")
	beforeActive := tunnel.AllProxies()
	beforeNames := slices.Clone(config.GetProxyNameList())

	yaml := `
proxies:
  - name: preview-us
    type: http
    server: 127.0.0.1
    port: 1
  - name: preview-jp
    type: socks5
    server: 127.0.0.1
    port: 2
proxy-groups:
  - name: Auto
    type: url-test
    proxies:
      - preview-us
      - preview-jp
  - name: Proxy
    type: select
    proxies:
      - Auto
      - preview-us
      - preview-jp
`
	data, err := handlePreviewProfile(&PreviewProfileParams{
		ProfileID: 42,
		Yaml:      yaml,
	})
	if err != nil {
		t.Fatalf("handlePreviewProfile failed: %v", err)
	}
	if !slices.Contains(data.All, "Proxy") || !slices.Contains(data.All, "Auto") {
		t.Fatalf("expected Proxy and Auto in data.All, got %v", data.All)
	}
	if _, ok := data.Proxies["preview-us"]; !ok {
		t.Fatalf("expected preview-us in data.Proxies")
	}

	afterActive := tunnel.AllProxies()
	if _, leaked := afterActive["preview-us"]; leaked {
		t.Fatalf("preview proxy leaked into active tunnel.AllProxies()")
	}
	if _, stillActive := afterActive["active-node"]; !stillActive {
		t.Fatalf("active-node disappeared from tunnel.AllProxies()")
	}
	if !slices.Equal(beforeNames, config.GetProxyNameList()) {
		t.Fatalf("global ProxyNameList mutated: before=%v after=%v", beforeNames, config.GetProxyNameList())
	}
	if len(beforeActive) != len(afterActive) {
		t.Fatalf("active proxies count changed: before=%d after=%d", len(beforeActive), len(afterActive))
	}

	if lookupProxyIn(42, "preview-us") == nil {
		t.Fatalf("lookupProxyIn(42, preview-us) returned nil")
	}
	if lookupProxyIn(99, "preview-us") != nil {
		t.Fatalf("lookupProxyIn(99, preview-us) should return nil for wrong profile ID")
	}
	if lookupProxyIn(0, "preview-us") != nil {
		t.Fatalf("lookupProxyIn(0, preview-us) should not return preview proxy")
	}

	handleClearPreview()
	if lookupProxyIn(42, "preview-us") != nil {
		t.Fatalf("lookupProxyIn should return nil after clearPreview")
	}
}

func TestHandlePreviewProfileWithBaseAndLiveProbe(t *testing.T) {
	t.Cleanup(handleClearPreview)
	withProbeProxies(t, "active-only")

	dir := t.TempDir()
	profilePath := filepath.Join(dir, "profile.yaml")
	content := `
proxies:
  - name: preview-node
    type: http
    server: 127.0.0.1
    port: 1
proxy-groups:
  - name: Main
    type: select
    proxies:
      - DIRECT
      - preview-node
`
	if err := os.WriteFile(profilePath, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}

	data, err := handlePreviewProfile(&PreviewProfileParams{
		ProfileID: 7,
		Base: &SetupBase{
			Path:    profilePath,
			Overlay: "mode: rule\n",
		},
	})
	if err != nil {
		t.Fatalf("handlePreviewProfile with Base failed: %v", err)
	}
	if !slices.Contains(data.All, "Main") {
		t.Fatalf("expected Main group in %v", data.All)
	}

	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/delay":
			w.WriteHeader(http.StatusNoContent)
		case "/ip":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"ip":"203.0.113.55","country":"US"}`))
		case "/search":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte("<html>ok</html>"))
		case "/youtube":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"INNERTUBE_CONTEXT_GL":"JP"}`))
		case "/gemini":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte("<html>ok</html>"))
		}
	})

	origSearch, origYt, origGemini := googleSearchProbeUrl, youtubeRegionProbeUrl, geminiProbeUrl
	googleSearchProbeUrl = server.URL + "/search"
	youtubeRegionProbeUrl = server.URL + "/youtube"
	geminiProbeUrl = server.URL + "/gemini"
	t.Cleanup(func() {
		googleSearchProbeUrl = origSearch
		youtubeRegionProbeUrl = origYt
		geminiProbeUrl = origGemini
	})

	delay := handleTestDelay(&TestDelayParams{
		ProxyName:        "DIRECT",
		TestUrl:          server.URL + "/delay",
		Timeout:          3000,
		PreviewProfileID: 7,
	})
	if delay == nil || delay.Value <= 0 {
		t.Fatalf("expected positive delay on preview DIRECT proxy, got %+v", delay)
	}

	ipRes := handleOutboundIp(&OutboundIpParams{
		ProxyName:        "DIRECT",
		Urls:             []string{server.URL + "/ip"},
		Timeout:          3000,
		PreviewProfileID: 7,
	})
	if ipRes == nil || ipRes.Error != "" || ipRes.Body == "" {
		t.Fatalf("expected outbound ip result on preview profile, got %+v", ipRes)
	}

	purityRes := handleGooglePurity(&GooglePurityParams{
		ProxyName:        "DIRECT",
		Timeout:          3000,
		PreviewProfileID: 7,
	})
	if !purityRes.Reachable || purityRes.GoogleRegion != "JP" {
		t.Fatalf("expected reachable JP purity on preview profile, got %+v", purityRes)
	}

	missingDelay := handleTestDelay(&TestDelayParams{
		ProxyName:        "active-only",
		TestUrl:          server.URL + "/delay",
		Timeout:          3000,
		PreviewProfileID: 7,
	})
	if missingDelay == nil || missingDelay.Value != delayFailed {
		t.Fatalf("expected delayFailed for proxy not in preview pool, got %+v", missingDelay)
	}
}

func startLocalConnectProxy(t *testing.T) (addr string, hits *atomic.Int32) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	hits = &atomic.Int32{}
	srv := &http.Server{
		Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			hits.Add(1)
			if r.Method == http.MethodConnect {
				destConn, dialErr := net.Dial("tcp", r.Host)
				if dialErr != nil {
					http.Error(w, dialErr.Error(), http.StatusBadGateway)
					return
				}
				hj, ok := w.(http.Hijacker)
				if !ok {
					_ = destConn.Close()
					http.Error(w, "hijack unsupported", http.StatusInternalServerError)
					return
				}
				clientConn, _, hjErr := hj.Hijack()
				if hjErr != nil {
					_ = destConn.Close()
					return
				}
				_, _ = clientConn.Write([]byte("HTTP/1.1 200 Connection Established\r\n\r\n"))
				go func() {
					defer destConn.Close()
					defer clientConn.Close()
					_, _ = io.Copy(destConn, clientConn)
				}()
				go func() {
					defer destConn.Close()
					defer clientConn.Close()
					_, _ = io.Copy(clientConn, destConn)
				}()
				return
			}
			// Plain HTTP proxy forwarding for http:// URLTest/probe requests.
			req, reqErr := http.NewRequestWithContext(r.Context(), r.Method, r.RequestURI, r.Body)
			if reqErr != nil {
				http.Error(w, reqErr.Error(), http.StatusBadRequest)
				return
			}
			req.Header = r.Header.Clone()
			resp, doErr := http.DefaultTransport.RoundTrip(req)
			if doErr != nil {
				http.Error(w, doErr.Error(), http.StatusBadGateway)
				return
			}
			defer resp.Body.Close()
			for k, vals := range resp.Header {
				for _, v := range vals {
					w.Header().Add(k, v)
				}
			}
			w.WriteHeader(resp.StatusCode)
			_, _ = io.Copy(w, resp.Body)
		}),
	}
	go func() { _ = srv.Serve(ln) }()
	t.Cleanup(func() { _ = srv.Close() })
	return ln.Addr().String(), hits
}

func startLocalDNSServer(t *testing.T, records map[string]string) (addr string, hits *atomic.Int32) {
	t.Helper()
	pc, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	hits = &atomic.Int32{}
	mux := D.NewServeMux()
	mux.HandleFunc(".", func(w D.ResponseWriter, r *D.Msg) {
		hits.Add(1)
		reply := new(D.Msg)
		reply.SetReply(r)
		for _, q := range r.Question {
			name := strings.ToLower(strings.TrimSuffix(q.Name, "."))
			if ipStr, ok := records[name]; ok && (q.Qtype == D.TypeA || q.Qtype == D.TypeANY) {
				if rr, rrErr := D.NewRR(fmt.Sprintf("%s 60 IN A %s", q.Name, ipStr)); rrErr == nil {
					reply.Answer = append(reply.Answer, rr)
				}
			}
		}
		_ = w.WriteMsg(reply)
	})
	srv := &D.Server{PacketConn: pc, Handler: mux}
	ready := make(chan struct{})
	srv.NotifyStartedFunc = func() { close(ready) }
	go func() { _ = srv.ActivateAndServe() }()
	<-ready
	t.Cleanup(func() { _ = srv.Shutdown() })
	return pc.LocalAddr().String(), hits
}

func TestHandlePreviewProfileIsolatesDialerProxyAndPrivateDNS(t *testing.T) {
	t.Cleanup(handleClearPreview)
	withProbeProxies(t, "active-only")

	beforeDefaultRes := resolver.DefaultResolver
	beforeProxyRes := resolver.ProxyServerHostResolver
	beforeDefaultHosts := resolver.DefaultHosts

	target := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	})
	relayAddr, relayHits := startLocalConnectProxy(t)
	exitAddr, exitHits := startLocalConnectProxy(t)
	_, relayPort, _ := net.SplitHostPort(relayAddr)
	_, exitPort, _ := net.SplitHostPort(exitAddr)

	dnsAddr, dnsHits := startLocalDNSServer(t, map[string]string{
		"relay.preview.invalid": "127.0.0.1",
	})

	yaml := fmt.Sprintf(`
dns:
  enable: true
  use-hosts: true
  default-nameserver:
    - %s
  proxy-server-nameserver:
    - %s
  nameserver:
    - %s
hosts:
  exit.preview.invalid: 127.0.0.1
proxies:
  - name: preview-relay
    type: http
    server: relay.preview.invalid
    port: %s
  - name: preview-hosts
    type: http
    server: exit.preview.invalid
    port: %s
  - name: preview-chained
    type: http
    server: 127.0.0.1
    port: %s
    dialer-proxy: preview-relay
proxy-groups:
  - name: Main
    type: select
    proxies:
      - preview-relay
      - preview-hosts
      - preview-chained
`, dnsAddr, dnsAddr, dnsAddr, relayPort, exitPort, exitPort)

	if _, err := handlePreviewProfile(&PreviewProfileParams{
		ProfileID: 88,
		Yaml:      yaml,
	}); err != nil {
		t.Fatalf("handlePreviewProfile failed: %v", err)
	}

	// Global resolvers and hosts must remain completely untouched.
	if resolver.DefaultResolver != beforeDefaultRes {
		t.Fatalf("global DefaultResolver was mutated by preview")
	}
	if resolver.ProxyServerHostResolver != beforeProxyRes {
		t.Fatalf("global ProxyServerHostResolver was mutated by preview")
	}
	if resolver.DefaultHosts != beforeDefaultHosts {
		t.Fatalf("global DefaultHosts was mutated by preview")
	}
	if _, leaked := tunnel.AllProxies()["preview-relay"]; leaked {
		t.Fatalf("preview-relay leaked into active tunnel")
	}

	// 1. Direct preview node resolves its server domain via preview's private DNS.
	relayRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:        "preview-relay",
		Url:              target.URL + "/ok",
		Timeout:          3000,
		PreviewProfileID: 88,
	})
	if relayRes.Error != "" || relayRes.StatusCode != http.StatusNoContent {
		t.Fatalf("expected preview-relay probe to succeed via private DNS, got %+v", relayRes)
	}
	if dnsHits.Load() == 0 {
		t.Fatalf("expected preview's private DNS server to be queried")
	}
	if relayHits.Load() == 0 {
		t.Fatalf("expected preview-relay proxy to handle traffic")
	}

	// 2. Preview node using profile-local hosts resolves without mutating DefaultHosts.
	hostsRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:        "preview-hosts",
		Url:              target.URL + "/hosts",
		Timeout:          3000,
		PreviewProfileID: 88,
	})
	if hostsRes.Error != "" || hostsRes.StatusCode != http.StatusNoContent {
		t.Fatalf("expected preview-hosts probe to succeed via private hosts, got %+v", hostsRes)
	}
	if exitHits.Load() == 0 {
		t.Fatalf("expected preview-hosts proxy to handle traffic")
	}

	// 3. Chained preview node resolves dialer-proxy inside preview pool (not active tunnel).
	beforeRelayHits := relayHits.Load()
	beforeExitHits := exitHits.Load()
	chainedRes := handleHttpProbe(&HttpProbeParams{
		ProxyName:        "preview-chained",
		Url:              target.URL + "/chained",
		Timeout:          3000,
		PreviewProfileID: 88,
	})
	if chainedRes.Error != "" || chainedRes.StatusCode != http.StatusNoContent {
		t.Fatalf("expected preview-chained probe to succeed via preview dialer-proxy, got %+v", chainedRes)
	}
	if relayHits.Load() <= beforeRelayHits {
		t.Fatalf("expected preview-chained to dial through preview-relay")
	}
	if exitHits.Load() <= beforeExitHits {
		t.Fatalf("expected preview-chained exit proxy to handle traffic")
	}
}
