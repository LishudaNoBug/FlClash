package core

import (
	"slices"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

func handleGetTraffic(params TrafficParams) Traffic {
	up, down := statistic.DefaultManager.NowTraffic(params.OnlyProxy)
	return Traffic{Up: up, Down: down}
}

func handleGetTotalTraffic(params TrafficParams) Traffic {
	up, down := statistic.DefaultManager.TotalTraffic(params.OnlyProxy)
	return Traffic{Up: up, Down: down}
}

func handleResetTraffic() {
	statistic.DefaultManager.ResetStatistic()
}

func handleGetConnections() *statistic.Snapshot {
	return statistic.DefaultManager.Snapshot()
}

func handleGetConnectionCount() int {
	count := 0
	statistic.DefaultManager.Range(func(statistic.Tracker) bool {
		count++
		return true
	})
	return count
}

func handleCloseConnections() {
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		_ = c.Close()
		return true
	})
}

type proxyKey struct {
	name     string
	provider string
}

// Switching a group closes only the connections whose chain crossed that group
// or left through a proxy whose dialer-proxy chain reaches it, leaving DIRECT
// and unrelated groups intact.
func handleCloseGroupConnections(params NameParams) error {
	groupName := params.Name
	if groupName == "" {
		return nil
	}
	affectedLeaves, toReset := affectedDialerDependents(groupName)
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		if trackerUsesGroup(c, groupName, affectedLeaves) {
			_ = c.Close()
		}
		return true
	})
	for _, outbound := range toReset {
		outbound.ResetNetwork()
	}
	resolver.ResetConnection()
	return nil
}

func affectedDialerDependents(groupName string) (map[proxyKey]struct{}, []networkResetter) {
	selectMu.Lock()
	defer selectMu.Unlock()

	proxies := tunnel.AllProxies()
	providers := tunnel.ProvidersSnapshot()

	rev := make(map[string][]string)
	for name, proxy := range proxies {
		if proxy == nil {
			continue
		}
		if group, ok := adapterAs[outboundgroup.ProxyGroup](proxy); ok {
			if proxy.Type() == constant.Selector {
				if now := group.Now(); now != "" {
					rev[now] = append(rev[now], name)
				}
			} else {
				for _, member := range group.Proxies() {
					if member != nil {
						rev[member.Name()] = append(rev[member.Name()], name)
					}
				}
			}
		}
		if dialer := proxy.ProxyInfo().DialerProxy; dialer != "" {
			rev[dialer] = append(rev[dialer], name)
		}
	}

	reaches := map[string]bool{groupName: true}
	queue := []string{groupName}
	for len(queue) > 0 {
		current := queue[0]
		queue = queue[1:]
		for _, parent := range rev[current] {
			if !reaches[parent] {
				reaches[parent] = true
				queue = append(queue, parent)
			}
		}
	}

	leaves := make(map[proxyKey]struct{})
	seenReset := make(map[networkResetter]struct{})
	var toReset []networkResetter
	visit := func(proxy constant.Proxy) {
		if proxy == nil {
			return
		}
		info := proxy.ProxyInfo()
		if info.DialerProxy == "" || !reaches[info.DialerProxy] {
			return
		}
		leaves[proxyKey{name: proxy.Name(), provider: info.ProviderName}] = struct{}{}
		if outbound, ok := proxy.Adapter().(networkResetter); ok {
			if _, done := seenReset[outbound]; !done {
				seenReset[outbound] = struct{}{}
				toReset = append(toReset, outbound)
			}
		}
	}
	for _, proxy := range proxies {
		visit(proxy)
	}
	for _, pd := range providers {
		for _, proxy := range pd.Proxies() {
			visit(proxy)
		}
	}
	return leaves, toReset
}

func trackerUsesGroup(
	tracker statistic.Tracker,
	groupName string,
	affectedLeaves map[proxyKey]struct{},
) bool {
	info := tracker.Info()
	if info == nil || len(info.Chain) == 0 {
		return false
	}
	if slices.Contains(info.Chain, groupName) {
		return true
	}
	if len(affectedLeaves) == 0 {
		return false
	}
	providerName := ""
	if len(info.ProviderChain) > 0 {
		providerName = info.ProviderChain[0]
	}
	_, affected := affectedLeaves[proxyKey{name: info.Chain[0], provider: providerName}]
	return affected
}

func handleResetConnections() {
	resolver.ResetConnection()
}

// A network change clears rather than waits out the TTLs: mihomo serves an
// expired entry once more before it refreshes it.
func handleClearDnsCache() {
	configMu.Lock()
	defer configMu.Unlock()
	dns.ClearAll()
}

// handleNetworkChanged is how the desktop host reports a new network, which
// Android's NetworkObserver reports through handleResetNetwork. The epoch
// moves so the probes left on the old network, which hang or were just
// closed, give up their slots and their answers.
func handleNetworkChanged() {
	handleClearDnsCache()
	bumpRouteEpoch()
}

// A connection that went out over a network the device has left hangs until
// TCP gives up on it, and so do the DNS clients' pooled connections and the
// socket or QUIC connection a WireGuard, Hysteria2 or TUIC outbound shares.
func handleResetNetwork() {
	handleCloseConnections()
	resetOutbounds()
	handleNetworkChanged()
}

type networkResetter interface{ ResetNetwork() }

// AllProxies keeps one proxy per name; providers may each hold one by that name.
func resetOutbounds() {
	reset := make(map[networkResetter]struct{})
	visit := func(proxy constant.Proxy) {
		outbound, ok := proxy.Adapter().(networkResetter)
		if !ok {
			return
		}
		if _, done := reset[outbound]; done {
			return
		}
		reset[outbound] = struct{}{}
		outbound.ResetNetwork()
	}
	for _, proxy := range tunnel.AllProxies() {
		visit(proxy)
	}
	for _, provider := range tunnel.ProvidersSnapshot() {
		for _, proxy := range provider.Proxies() {
			visit(proxy)
		}
	}
}

// A connection that is already gone is closed as far as the host is concerned.
func handleCloseConnection(params IDParams) error {
	if c := statistic.DefaultManager.Get(params.ID); c != nil {
		_ = c.Close()
	}
	return nil
}
