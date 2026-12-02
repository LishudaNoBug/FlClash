package core

import (
	"io"
	"net"
	"testing"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

func TestProxyOnlyTrafficLeavesOutADirectProxyOfAnyName(t *testing.T) {
	direct := outbound.NewDirectWithOption(outbound.DirectOption{Name: "直连"})
	reject := outbound.NewRejectWithOption(outbound.RejectOption{Name: "HK"})
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"直连": adapter.NewProxy(direct),
		"HK": adapter.NewProxy(reject),
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	for _, test := range []struct {
		outbound constant.ProxyAdapter
		proxied  int64
	}{
		{direct, 0},
		{reject, 5},
	} {
		statistic.DefaultManager.ResetStatistic()
		local, remote := net.Pipe()
		go func() { _, _ = io.Copy(io.Discard, remote) }()
		tracker := statistic.NewTCPTracker(
			outbound.NewConn(local, test.outbound),
			statistic.DefaultManager,
			&constant.Metadata{},
			nil,
			0,
			0,
			true,
		)

		if _, err := tracker.Write([]byte("hello")); err != nil {
			t.Fatalf("write through %s: %v", test.outbound.Name(), err)
		}
		_ = tracker.Close()
		_ = remote.Close()

		all, _ := statistic.DefaultManager.TotalTraffic(false)
		proxied, _ := statistic.DefaultManager.TotalTraffic(true)
		if all != 5 || proxied != test.proxied {
			t.Errorf("%s: total %d, proxied %d; want 5 and %d", test.outbound.Name(), all, proxied, test.proxied)
		}
	}
	statistic.DefaultManager.ResetStatistic()
}

type resettableOutbound struct {
	constant.ProxyAdapter
	resets int
}

func (o *resettableOutbound) ResetNetwork() { o.resets++ }

func TestResetNetworkResetsOutboundsThatShareAConnection(t *testing.T) {
	shared := &resettableOutbound{ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "WG"})}
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"WG":     adapter.NewProxy(shared),
		"DIRECT": adapter.NewProxy(outbound.NewDirect()),
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	handleResetNetwork()

	if shared.resets != 1 {
		t.Fatalf("ResetNetwork ran %d times, want 1", shared.resets)
	}
}

func TestResetNetworkResetsEveryProvidersNodeOfOneName(t *testing.T) {
	first := &resettableOutbound{ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "WG"})}
	second := &resettableOutbound{ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "WG"})}
	providerOf := func(name string, outbound *resettableOutbound) cp.ProxyProvider {
		proxies := []constant.Proxy{adapter.NewProxy(outbound)}
		pd, err := provider.NewCompatibleProvider(name, proxies, provider.NewHealthCheck(proxies, "", 0, 0, true, nil))
		if err != nil {
			t.Fatal(err)
		}
		return pd
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{}, map[string]cp.ProxyProvider{
		"A": providerOf("A", first),
		"B": providerOf("B", second),
	})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	handleResetNetwork()

	if first.resets != 1 || second.resets != 1 {
		t.Fatalf("ResetNetwork ran %d and %d times, want 1 each", first.resets, second.resets)
	}
}

type dialerOutbound struct {
	constant.ProxyAdapter
	dialerProxy  string
	providerName string
	resets       int
}

func (o *dialerOutbound) ProxyInfo() constant.ProxyInfo {
	info := o.ProxyAdapter.ProxyInfo()
	info.DialerProxy = o.dialerProxy
	info.ProviderName = o.providerName
	return info
}

func (o *dialerOutbound) ResetNetwork() { o.resets++ }

func trackChain(t *testing.T, leaf constant.ProxyAdapter, groups ...constant.ProxyAdapter) statistic.Tracker {
	t.Helper()
	local, remote := net.Pipe()
	conn := outbound.NewConn(local, leaf)
	for _, group := range groups {
		conn.AppendToChains(group)
	}
	tracker := statistic.NewTCPTracker(
		conn,
		statistic.DefaultManager,
		&constant.Metadata{},
		nil,
		0,
		0,
		true,
	)
	t.Cleanup(func() {
		_ = tracker.Close()
		_ = remote.Close()
	})
	return tracker
}

func isTracked(tracker statistic.Tracker) bool {
	return statistic.DefaultManager.Get(tracker.ID()) != nil
}

func TestCloseGroupConnectionsPreservesDirectAndUnrelatedGroups(t *testing.T) {
	direct := outbound.NewDirect()
	hk := outbound.NewRejectWithOption(outbound.RejectOption{Name: "HK-1"})
	us := outbound.NewRejectWithOption(outbound.RejectOption{Name: "US-1"})
	airportFront := selectorOver(t, "AirportFront", adapter.NewProxy(hk))
	domestic := selectorOver(t, "Domestic", adapter.NewProxy(direct), airportFront)
	otherGroup := selectorOver(t, "OtherGroup", adapter.NewProxy(us))
	outerProxy := selectorOver(t, "Proxy", airportFront, adapter.NewProxy(direct))

	tunnel.UpdateProxies(map[string]constant.Proxy{
		"DIRECT":       adapter.NewProxy(direct),
		"HK-1":         adapter.NewProxy(hk),
		"US-1":         adapter.NewProxy(us),
		"AirportFront": airportFront,
		"Domestic":     domestic,
		"OtherGroup":   otherGroup,
		"Proxy":        outerProxy,
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	directConn := trackChain(t, direct)
	domesticDirectConn := trackChain(t, direct, domestic.Adapter())
	unrelatedConn := trackChain(t, us, otherGroup.Adapter())
	frontConn := trackChain(t, hk, airportFront.Adapter())
	nestedConn := trackChain(t, hk, airportFront.Adapter(), outerProxy.Adapter())

	if err := handleCloseGroupConnections(NameParams{Name: "AirportFront"}); err != nil {
		t.Fatalf("handleCloseGroupConnections: %v", err)
	}

	if isTracked(frontConn) || isTracked(nestedConn) {
		t.Fatalf("switched group connections survived: direct=%v nested=%v", isTracked(frontConn), isTracked(nestedConn))
	}
	if !isTracked(directConn) {
		t.Error("DIRECT connection was closed when switching AirportFront")
	}
	if !isTracked(domesticDirectConn) {
		t.Error("Domestic->DIRECT connection was closed when switching AirportFront")
	}
	if !isTracked(unrelatedConn) {
		t.Error("unrelated group connection was closed when switching AirportFront")
	}
}

func TestCloseGroupConnectionsClosesDialerProxyDependentsAndResetsSharedOutbounds(t *testing.T) {
	direct := outbound.NewDirect()
	hk := outbound.NewRejectWithOption(outbound.RejectOption{Name: "HK-1"})
	jp := outbound.NewRejectWithOption(outbound.RejectOption{Name: "JP-1"})
	airportFront := selectorOver(t, "AirportFront", adapter.NewProxy(hk))
	backupFront := selectorOver(t, "BackupFront", adapter.NewProxy(jp))
	activeWrapper := selectorOver(t, "ActiveWrapper", airportFront, backupFront)
	inactiveWrapper := selectorOver(t, "InactiveWrapper", backupFront, airportFront)

	directLanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "DirectLanding"}),
		dialerProxy:  "AirportFront",
	}
	multiHopLanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "MultiHopLanding"}),
		dialerProxy:  "DirectLanding",
	}
	wrappedLanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "WrappedLanding"}),
		dialerProxy:  "ActiveWrapper",
	}
	unrelatedLanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "UnrelatedLanding"}),
		dialerProxy:  "InactiveWrapper",
	}
	cyclicA := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "CyclicA"}),
		dialerProxy:  "CyclicB",
	}
	cyclicB := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "CyclicB"}),
		dialerProxy:  "CyclicA",
	}
	aiGroup := selectorOver(
		t,
		"AI",
		adapter.NewProxy(directLanding),
		adapter.NewProxy(multiHopLanding),
		adapter.NewProxy(wrappedLanding),
		adapter.NewProxy(unrelatedLanding),
		adapter.NewProxy(cyclicA),
	)

	tunnel.UpdateProxies(map[string]constant.Proxy{
		"DIRECT":           adapter.NewProxy(direct),
		"AirportFront":     airportFront,
		"BackupFront":      backupFront,
		"ActiveWrapper":    activeWrapper,
		"InactiveWrapper":  inactiveWrapper,
		"DirectLanding":    adapter.NewProxy(directLanding),
		"MultiHopLanding":  adapter.NewProxy(multiHopLanding),
		"WrappedLanding":   adapter.NewProxy(wrappedLanding),
		"UnrelatedLanding": adapter.NewProxy(unrelatedLanding),
		"CyclicA":          adapter.NewProxy(cyclicA),
		"CyclicB":          adapter.NewProxy(cyclicB),
		"AI":               aiGroup,
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	directConn := trackChain(t, direct)
	innerFrontConn := trackChain(t, hk, airportFront.Adapter())
	directLandingConn := trackChain(t, directLanding, aiGroup.Adapter())
	multiHopConn := trackChain(t, multiHopLanding, aiGroup.Adapter())
	wrappedConn := trackChain(t, wrappedLanding, aiGroup.Adapter())
	unrelatedConn := trackChain(t, unrelatedLanding, aiGroup.Adapter())
	cyclicConn := trackChain(t, cyclicA, aiGroup.Adapter())

	if err := handleCloseGroupConnections(NameParams{Name: "AirportFront"}); err != nil {
		t.Fatalf("handleCloseGroupConnections: %v", err)
	}

	if isTracked(innerFrontConn) {
		t.Error("inner dialer connection through AirportFront stayed open")
	}
	if isTracked(directLandingConn) {
		t.Error("direct dialer-proxy outer connection stayed open")
	}
	if isTracked(multiHopConn) {
		t.Error("multi-hop dialer-proxy outer connection stayed open")
	}
	if isTracked(wrappedConn) {
		t.Error("selector-wrapped dialer-proxy outer connection stayed open")
	}
	if !isTracked(unrelatedConn) {
		t.Error("landing node whose dialer selector points elsewhere was closed")
	}
	if !isTracked(cyclicConn) {
		t.Error("unrelated cyclic dialer-proxy connection was closed")
	}
	if !isTracked(directConn) {
		t.Error("DIRECT connection was closed")
	}
	if directLanding.resets != 1 || multiHopLanding.resets != 1 || wrappedLanding.resets != 1 {
		t.Errorf(
			"affected dialer outbounds reset counts = (%d, %d, %d), want (1, 1, 1)",
			directLanding.resets,
			multiHopLanding.resets,
			wrappedLanding.resets,
		)
	}
	if unrelatedLanding.resets != 0 || cyclicA.resets != 0 || cyclicB.resets != 0 {
		t.Errorf(
			"unrelated outbounds reset counts = (%d, %d, %d), want (0, 0, 0)",
			unrelatedLanding.resets,
			cyclicA.resets,
			cyclicB.resets,
		)
	}
}

func TestCloseGroupConnectionsDistinguishesProviderNodesByProviderName(t *testing.T) {
	hk := outbound.NewRejectWithOption(outbound.RejectOption{Name: "HK-1"})
	airportFront := selectorOver(t, "AirportFront", adapter.NewProxy(hk))

	providerALanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "Landing-US"}),
		dialerProxy:  "AirportFront",
		providerName: "ProviderA",
	}
	providerBLanding := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "Landing-US"}),
		providerName: "ProviderB",
	}
	providerOf := func(name string, node constant.ProxyAdapter) cp.ProxyProvider {
		proxies := []constant.Proxy{adapter.NewProxy(node)}
		pd, err := provider.NewCompatibleProvider(name, proxies, provider.NewHealthCheck(proxies, "", 0, 0, true, nil))
		if err != nil {
			t.Fatal(err)
		}
		return pd
	}
	tunnel.UpdateProxies(
		map[string]constant.Proxy{"AirportFront": airportFront},
		map[string]cp.ProxyProvider{
			"ProviderA": providerOf("ProviderA", providerALanding),
			"ProviderB": providerOf("ProviderB", providerBLanding),
		},
	)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	connA := trackChain(t, providerALanding)
	connB := trackChain(t, providerBLanding)

	if err := handleCloseGroupConnections(NameParams{Name: "AirportFront"}); err != nil {
		t.Fatalf("handleCloseGroupConnections: %v", err)
	}

	if isTracked(connA) {
		t.Error("ProviderA node backed by AirportFront stayed open")
	}
	if !isTracked(connB) {
		t.Error("ProviderB node with the same name but no dialer-proxy was closed")
	}
}

func TestCloseGroupConnectionsHandlesURLTestDialerWrapper(t *testing.T) {
	direct := outbound.NewDirect()
	hk := outbound.NewRejectWithOption(outbound.RejectOption{Name: "HK-1"})
	airportFront := selectorOver(t, "AirportFront", adapter.NewProxy(hk))
	members := []constant.Proxy{adapter.NewProxy(direct), airportFront}
	pd, err := provider.NewCompatibleProvider(
		"auto-front-provider",
		members,
		provider.NewHealthCheck(members, "", 0, 0, true, nil),
	)
	if err != nil {
		t.Fatalf("NewCompatibleProvider: %v", err)
	}
	autoGroup, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "AutoFront"},
		outboundgroup.URLTestOption{},
		adapter.NewProxy(direct),
		[]cp.ProxyProvider{pd},
	)
	if err != nil {
		t.Fatalf("NewURLTest: %v", err)
	}
	autoProxy := adapter.NewProxy(autoGroup)
	landing := &dialerOutbound{
		ProxyAdapter: outbound.NewRejectWithOption(outbound.RejectOption{Name: "LandingViaAuto"}),
		dialerProxy:  "AutoFront",
	}

	tunnel.UpdateProxies(map[string]constant.Proxy{
		"DIRECT":         adapter.NewProxy(direct),
		"AirportFront":   airportFront,
		"AutoFront":      autoProxy,
		"LandingViaAuto": adapter.NewProxy(landing),
	}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	autoDirectConn := trackChain(t, direct, autoProxy.Adapter())
	landingConn := trackChain(t, landing)

	if err := handleCloseGroupConnections(NameParams{Name: "AirportFront"}); err != nil {
		t.Fatalf("handleCloseGroupConnections: %v", err)
	}

	if isTracked(landingConn) {
		t.Error("landing node dialing through AutoFront stayed open")
	}
	if !isTracked(autoDirectConn) {
		t.Error("AutoFront->DIRECT connection was closed when switching AirportFront")
	}
}
