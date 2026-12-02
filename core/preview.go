package core

import (
	"context"
	"errors"
	"fmt"
	"io"
	"maps"
	"net"
	"net/netip"
	"slices"
	"strings"
	"sync"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/common/orderedmap"
	"github.com/metacubex/mihomo/common/structure"
	"github.com/metacubex/mihomo/common/utils"
	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/component/trie"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	CProvider "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	D "github.com/miekg/dns"
)

const previewNameSuffix = "\x00preview"

// previewTunnel scopes dialer-proxy lookups to the preview pool so chained
// proxies never resolve against the active subscription's tunnel.
type previewTunnel struct {
	constant.Tunnel
	mu      sync.RWMutex
	proxies map[string]constant.Proxy
}

func (t *previewTunnel) Proxies() map[string]constant.Proxy {
	t.mu.RLock()
	defer t.mu.RUnlock()
	return t.proxies
}

func (t *previewTunnel) setProxies(proxies map[string]constant.Proxy) {
	t.mu.Lock()
	defer t.mu.Unlock()
	t.proxies = proxies
}

// previewResolver isolates proxy-server DNS and hosts resolution to a single
// preview pool without mutating Mihomo's global resolvers or hosts table.
type previewResolver struct {
	hosts    *resolver.Hosts
	upstream *dns.Resolver
	ipv6     bool
}

func (r *previewResolver) Invalid() bool {
	return r != nil
}

func (r *previewResolver) ClearCache() {
	if r != nil && r.upstream != nil {
		r.upstream.ClearCache()
	}
}

func (r *previewResolver) ResetConnection() {
	if r != nil && r.upstream != nil {
		r.upstream.ResetConnection()
	}
}

func (r *previewResolver) LookupIP(ctx context.Context, host string) ([]netip.Addr, error) {
	if r.hosts != nil {
		if node, ok := r.hosts.Search(host, false); ok {
			ips := node.IPs
			if !r.ipv6 {
				ips = utils.Filter(ips, func(ip netip.Addr) bool { return ip.Is4() })
			}
			if len(ips) > 0 {
				return ips, nil
			}
		}
	}
	if ip, err := netip.ParseAddr(host); err == nil {
		ip = ip.Unmap()
		if !r.ipv6 && !ip.Is4() {
			return nil, resolver.ErrIPv6Disabled
		}
		return []netip.Addr{ip}, nil
	}
	if r.upstream != nil && r.upstream.Invalid() {
		if !r.ipv6 {
			return r.upstream.LookupIPv4(ctx, host)
		}
		return r.upstream.LookupIP(ctx, host)
	}
	if !r.ipv6 {
		return resolver.SystemResolver.LookupIPv4(ctx, host)
	}
	return resolver.SystemResolver.LookupIP(ctx, host)
}

func (r *previewResolver) LookupIPv4(ctx context.Context, host string) ([]netip.Addr, error) {
	if r.hosts != nil {
		if node, ok := r.hosts.Search(host, false); ok {
			if addrs := utils.Filter(node.IPs, func(ip netip.Addr) bool { return ip.Is4() }); len(addrs) > 0 {
				return addrs, nil
			}
		}
	}
	if ip, err := netip.ParseAddr(host); err == nil {
		ip = ip.Unmap()
		if ip.Is4() {
			return []netip.Addr{ip}, nil
		}
		return []netip.Addr{}, resolver.ErrIPVersion
	}
	if r.upstream != nil && r.upstream.Invalid() {
		return r.upstream.LookupIPv4(ctx, host)
	}
	return resolver.SystemResolver.LookupIPv4(ctx, host)
}

func (r *previewResolver) LookupIPv6(ctx context.Context, host string) ([]netip.Addr, error) {
	if !r.ipv6 {
		return nil, resolver.ErrIPv6Disabled
	}
	if r.hosts != nil {
		if node, ok := r.hosts.Search(host, false); ok {
			if addrs := utils.Filter(node.IPs, func(ip netip.Addr) bool { return ip.Is6() }); len(addrs) > 0 {
				return addrs, nil
			}
		}
	}
	if ip, err := netip.ParseAddr(host); err == nil {
		ip = ip.Unmap()
		if ip.Is6() {
			return []netip.Addr{ip}, nil
		}
		return nil, resolver.ErrIPVersion
	}
	if r.upstream != nil && r.upstream.Invalid() {
		return r.upstream.LookupIPv6(ctx, host)
	}
	return resolver.SystemResolver.LookupIPv6(ctx, host)
}

func (r *previewResolver) ResolveECH(ctx context.Context, host string) ([]byte, error) {
	if r.upstream != nil && r.upstream.Invalid() {
		return r.upstream.ResolveECH(ctx, host)
	}
	return nil, errors.New("no ECH resolver available in preview")
}

func (r *previewResolver) ExchangeContext(ctx context.Context, m *D.Msg) (*D.Msg, error) {
	if r.upstream != nil && r.upstream.Invalid() {
		return r.upstream.ExchangeContext(ctx, m)
	}
	return resolver.SystemResolver.ExchangeContext(ctx, m)
}

type previewPool struct {
	profileID  int64
	proxies    map[string]constant.Proxy
	allProxies map[string]constant.Proxy
	providers  map[string]CProvider.ProxyProvider
	groupNames []string
	resolvers  *dns.Resolvers
}

func closePreviewProvider(pd CProvider.ProxyProvider) {
	if closer, ok := pd.(io.Closer); ok {
		_ = closer.Close()
	}
}

func (p *previewPool) close() {
	if p == nil {
		return
	}
	for _, pd := range p.providers {
		closePreviewProvider(pd)
	}
	for _, proxy := range p.proxies {
		_ = proxy.Close()
	}
	if p.resolvers != nil {
		p.resolvers.ResetConnection()
		p.resolvers.ClearCache()
	}
}

var (
	previewMu      sync.RWMutex
	currentPreview *previewPool
)

func lookupProxyIn(previewProfileID int64, name string) constant.Proxy {
	if previewProfileID <= 0 {
		return lookupProxy(name)
	}
	previewMu.RLock()
	pool := currentPreview
	previewMu.RUnlock()
	if pool == nil || pool.profileID != previewProfileID {
		return nil
	}
	return pool.allProxies[name]
}

func handleClearPreview() {
	previewMu.Lock()
	old := currentPreview
	currentPreview = nil
	previewMu.Unlock()
	if old != nil {
		old.close()
		scheduleLoadMemoryRelease()
	}
}

func handlePreviewProfile(params *PreviewProfileParams) (ProxiesData, error) {
	if params == nil || params.ProfileID <= 0 {
		return ProxiesData{}, fmt.Errorf("preview requires a positive profile-id")
	}
	raw, err := decodePreviewRawConfig(params)
	if err != nil {
		return ProxiesData{}, err
	}
	pool, err := buildPreviewPool(params.ProfileID, raw)
	if err != nil {
		return ProxiesData{}, err
	}

	previewMu.Lock()
	old := currentPreview
	currentPreview = pool
	previewMu.Unlock()
	if old != nil {
		old.close()
	}
	scheduleLoadMemoryRelease()

	return previewProxiesData(pool), nil
}

func decodePreviewRawConfig(params *PreviewProfileParams) (*config.RawConfig, error) {
	if params.Base != nil {
		document, err := mergeProfileBase(params.Base)
		if err != nil {
			return nil, err
		}
		raw := config.DefaultRawConfig()
		if err := document.Decode(raw); err != nil {
			return nil, err
		}
		return raw, nil
	}
	if strings.TrimSpace(params.Yaml) == "" {
		return nil, fmt.Errorf("preview requires either base or yaml")
	}
	return unmarshalRawConfig([]byte(params.Yaml))
}

func buildPreviewPool(profileID int64, raw *config.RawConfig) (*previewPool, error) {
	previewRes, previewResolvers := buildPreviewDNS(raw)
	pt := &previewTunnel{Tunnel: tunnel.Tunnel}
	directDialer := dialer.NewDialer(dialer.WithResolver(previewRes))

	proxies := map[string]constant.Proxy{
		"DIRECT": adapter.NewProxy(outbound.NewDirectWithOption(outbound.DirectOption{
			BasicOption: outbound.BasicOption{
				DialerForAPI: directDialer,
				TunnelForAPI: pt,
			},
		})),
		"REJECT":      adapter.NewProxy(outbound.NewReject()),
		"REJECT-DROP": adapter.NewProxy(outbound.NewRejectDrop()),
		"COMPATIBLE":  adapter.NewProxy(outbound.NewCompatible()),
		"PASS":        adapter.NewProxy(outbound.NewPass()),
		"PASS-RULE":   adapter.NewProxy(outbound.NewPassRule()),
	}
	providersMap := make(map[string]CProvider.ProxyProvider)
	cleanup := func() {
		for _, pd := range providersMap {
			closePreviewProvider(pd)
		}
		for _, proxy := range proxies {
			_ = proxy.Close()
		}
		if previewResolvers != nil {
			previewResolvers.ResetConnection()
			previewResolvers.ClearCache()
		}
	}

	basicDecoder := structure.NewDecoder(structure.Option{
		TagName:          "proxy",
		WeaklyTypedInput: true,
		KeyReplacer:      structure.DefaultKeyReplacer,
	})

	proxyList := []string{"DIRECT", "REJECT"}
	allProxyNames := make([]string, 0, len(raw.Proxy))
	for idx, mapping := range raw.Proxy {
		name, _ := mapping["name"].(string)
		parseMapping := mapping
		switch mapping["type"] {
		case "tailscale", "easytier":
			parseMapping = maps.Clone(mapping)
			parseMapping["name"] = name + previewNameSuffix
		}
		opts := []adapter.ProxyOption{adapter.WithTunnelForAPI(pt)}
		var basic outbound.BasicOption
		if decodeErr := basicDecoder.Decode(parseMapping, &basic); decodeErr == nil && basic.DialerProxy == "" {
			dialOpts := previewBasicDialOptions(basic)
			dialOpts = append(dialOpts, dialer.WithResolver(previewRes))
			opts = append(opts, adapter.WithDialerForAPI(dialer.NewDialer(dialOpts...)))
		}
		proxy, err := adapter.ParseProxy(parseMapping, opts...)
		if err != nil {
			cleanup()
			return nil, fmt.Errorf("proxy %d: %w", idx, err)
		}
		key := strings.TrimSuffix(proxy.Name(), previewNameSuffix)
		if _, exists := proxies[key]; exists {
			_ = proxy.Close()
			cleanup()
			return nil, fmt.Errorf("proxy %s is the duplicate name", key)
		}
		proxies[key] = proxy
		proxyList = append(proxyList, key)
		allProxyNames = append(allProxyNames, key)
	}

	groupsConfig := slices.Clone(raw.ProxyGroup)
	hasGlobal := false
	for idx, mapping := range groupsConfig {
		groupName, ok := mapping["name"].(string)
		if !ok || groupName == "" {
			cleanup()
			return nil, fmt.Errorf("proxy group %d: missing name", idx)
		}
		if groupName == globalProxyName {
			hasGlobal = true
		}
		proxyList = append(proxyList, groupName)
	}

	if err := sortPreviewGroups(groupsConfig); err != nil {
		cleanup()
		return nil, err
	}

	allProviderNames := make([]string, 0, len(raw.ProxyProvider))
	for name, mapping := range raw.ProxyProvider {
		if name == provider.ReservedName {
			cleanup()
			return nil, fmt.Errorf("can not defined a provider called `%s`", provider.ReservedName)
		}
		pd, err := provider.ParseProxyProvider(name, sanitizePreviewProvider(mapping), pt)
		if err != nil {
			cleanup()
			return nil, fmt.Errorf("parse proxy provider %s error: %w", name, err)
		}
		if err := pd.Initial(); err != nil {
			log.Warnln("[APP] preview initial proxy provider %s: %v", name, err)
		}
		providersMap[name] = pd
		allProviderNames = append(allProviderNames, name)
	}

	slices.Sort(allProxyNames)
	slices.Sort(allProviderNames)

	for idx, mapping := range groupsConfig {
		group, err := outboundgroup.ParseProxyGroup(
			mapping,
			proxies,
			providersMap,
			allProxyNames,
			allProviderNames,
		)
		if err != nil {
			cleanup()
			return nil, fmt.Errorf("proxy group[%d]: %w", idx, err)
		}
		groupName := group.Name()
		if _, exists := proxies[groupName]; exists {
			cleanup()
			return nil, fmt.Errorf("proxy group %s: the duplicate name", groupName)
		}
		proxies[groupName] = adapter.NewProxy(group)
	}

	var compatibleProxies []constant.Proxy
	for _, name := range proxyList {
		proxy := proxies[name]
		if proxy == nil || proxy.Type() == constant.Pass || proxy.Type() == constant.PassRule {
			continue
		}
		compatibleProxies = append(compatibleProxies, proxy)
	}
	hc := provider.NewHealthCheck(compatibleProxies, "", 5000, 0, true, nil)
	reservedProvider, _ := provider.NewCompatibleProvider(provider.ReservedName, compatibleProxies, hc)
	providersMap[provider.ReservedName] = reservedProvider

	if !hasGlobal {
		globalGroup, err := outboundgroup.NewSelector(
			outboundgroup.GroupCommonOption{Name: globalProxyName},
			outboundgroup.SelectorOption{},
			proxies["COMPATIBLE"],
			[]CProvider.ProxyProvider{reservedProvider},
		)
		if err != nil {
			cleanup()
			return nil, fmt.Errorf("new GLOBAL proxy group error: %w", err)
		}
		proxies[globalProxyName] = adapter.NewProxy(globalGroup)
	}

	allProxies := make(map[string]constant.Proxy, len(proxies))
	maps.Copy(allProxies, proxies)
	for _, pd := range providersMap {
		if pd.Name() == provider.ReservedName {
			continue
		}
		for _, proxy := range pd.Proxies() {
			key := strings.TrimSuffix(proxy.Name(), previewNameSuffix)
			if _, exists := allProxies[key]; !exists {
				allProxies[key] = proxy
			}
		}
	}
	pt.setProxies(allProxies)

	groupNames := proxyGroupNames(proxyList, func(name string) (constant.AdapterType, bool) {
		p, ok := allProxies[name]
		if !ok || p == nil {
			return 0, false
		}
		return p.Type(), true
	})

	return &previewPool{
		profileID:  profileID,
		proxies:    proxies,
		allProxies: allProxies,
		providers:  providersMap,
		groupNames: groupNames,
		resolvers:  previewResolvers,
	}, nil
}

func previewBasicDialOptions(basic outbound.BasicOption) []dialer.Option {
	var opts []dialer.Option
	if basic.Interface != "" {
		opts = append(opts, dialer.WithInterface(basic.Interface))
	}
	if basic.RoutingMark != 0 {
		opts = append(opts, dialer.WithRoutingMark(basic.RoutingMark))
	}
	switch basic.IPVersion {
	case constant.IPv4Only:
		opts = append(opts, dialer.WithOnlySingleStack(true))
	case constant.IPv6Only:
		opts = append(opts, dialer.WithOnlySingleStack(false))
	case constant.IPv4Prefer:
		opts = append(opts, dialer.WithPreferIPv4())
	case constant.IPv6Prefer:
		opts = append(opts, dialer.WithPreferIPv6())
	}
	if basic.TFO {
		opts = append(opts, dialer.WithTFO(true))
	}
	if basic.MPTCP {
		opts = append(opts, dialer.WithMPTCP(true))
	}
	return opts
}

func buildPreviewDNS(raw *config.RawConfig) (*previewResolver, *dns.Resolvers) {
	ipv6 := raw.IPv6 && (!raw.DNS.Enable || raw.DNS.IPv6)
	var hosts *resolver.Hosts
	if raw.DNS.UseHosts && len(raw.Hosts) > 0 {
		hosts = parsePreviewHosts(raw.Hosts)
	}
	if !raw.DNS.Enable {
		return &previewResolver{hosts: hosts, ipv6: ipv6}, nil
	}

	preferH3 := raw.DNS.PreferH3
	defaultNS := parsePreviewNameServers(raw.DNS.DefaultNameserver, preferH3)
	if len(defaultNS) == 0 {
		defaultNS = []dns.NameServer{{Net: "system"}}
	}
	mainNS := parsePreviewNameServers(raw.DNS.NameServer, preferH3)
	proxyNS := parsePreviewNameServers(raw.DNS.ProxyServerNameserver, preferH3)
	fallbackNS := parsePreviewNameServers(raw.DNS.Fallback, preferH3)
	if len(mainNS) == 0 && len(proxyNS) == 0 {
		return &previewResolver{hosts: hosts, ipv6: ipv6}, nil
	}

	rs := dns.NewResolver(dns.Config{
		Main:              mainNS,
		Fallback:          fallbackNS,
		Default:           defaultNS,
		ProxyServer:       proxyNS,
		Policy:            parsePreviewDNSPolicy(raw.DNS.NameServerPolicy, preferH3),
		ProxyServerPolicy: parsePreviewDNSPolicy(raw.DNS.ProxyServerNameserverPolicy, preferH3),
		IPv6:              ipv6,
		IPv6Timeout:       raw.DNS.IPv6Timeout,
		FallbackLazyQuery: raw.DNS.FallbackLazyQuery,
		CacheAlgorithm:    raw.DNS.CacheAlgorithm,
		CacheMaxSize:      raw.DNS.CacheMaxSize,
	})
	var upstream *dns.Resolver
	if rs.ProxyResolver.Invalid() {
		upstream = rs.ProxyResolver
	} else if rs.Resolver.Invalid() {
		upstream = rs.Resolver
	}
	return &previewResolver{
		hosts:    hosts,
		upstream: upstream,
		ipv6:     ipv6,
	}, &rs
}

func parsePreviewNameServers(servers []string, preferH3 bool) []dns.NameServer {
	if len(servers) == 0 || dns.ParseNameServer == nil {
		return nil
	}
	parsed, err := dns.ParseNameServer(servers)
	if err != nil {
		parsed = make([]dns.NameServer, 0, len(servers))
		for _, entry := range servers {
			one, oneErr := dns.ParseNameServer([]string{entry})
			if oneErr != nil {
				log.Warnln("[APP] preview skip dns nameserver %q: %v", entry, oneErr)
				continue
			}
			parsed = append(parsed, one...)
		}
	}
	result := make([]dns.NameServer, 0, len(parsed))
	for _, ns := range parsed {
		// Never route preview DNS queries through the active profile's proxy tunnel.
		ns.ProxyName = ""
		ns.PreferH3 = preferH3
		result = append(result, ns)
	}
	return result
}

func parsePreviewDNSPolicy(rawPolicy *orderedmap.OrderedMap[string, any], preferH3 bool) []dns.Policy {
	if rawPolicy == nil || rawPolicy.Len() == 0 {
		return nil
	}
	policies := make([]dns.Policy, 0, rawPolicy.Len())
	for pair := rawPolicy.Oldest(); pair != nil; pair = pair.Next() {
		domain, rawValue := pair.Key, pair.Value
		lower := strings.ToLower(strings.TrimSpace(domain))
		if strings.HasPrefix(lower, "rule-set:") || strings.HasPrefix(lower, "geosite:") {
			continue
		}
		servers, err := utils.ToStringSlice(rawValue)
		if err != nil || len(servers) == 0 {
			continue
		}
		parsed := parsePreviewNameServers(servers, preferH3)
		if len(parsed) == 0 {
			continue
		}
		for _, item := range strings.Split(domain, ",") {
			item = strings.TrimSpace(item)
			if item == "" {
				continue
			}
			policies = append(policies, dns.Policy{
				Domain:      item,
				NameServers: parsed,
			})
		}
	}
	return policies
}

func parsePreviewHosts(rawHosts map[string]any) *resolver.Hosts {
	tree := trie.New[resolver.HostValue]()
	if localhostVal, err := resolver.NewHostValueByIPs([]netip.Addr{netip.AddrFrom4([4]byte{127, 0, 0, 1})}); err == nil {
		_ = tree.Insert("localhost", localhostVal)
	}
	for domain, anyValue := range rawHosts {
		hosts, err := utils.ToStringSlice(anyValue)
		if err != nil || len(hosts) == 0 {
			continue
		}
		if len(hosts) == 1 && hosts[0] == "lan" {
			addrs, addrErr := net.InterfaceAddrs()
			if addrErr != nil {
				continue
			}
			hosts = make([]string, 0, len(addrs))
			for _, addr := range addrs {
				if ipnet, ok := addr.(*net.IPNet); ok && !ipnet.IP.IsLoopback() && !ipnet.IP.IsLinkLocalUnicast() {
					hosts = append(hosts, ipnet.IP.String())
				}
			}
		}
		value, err := resolver.NewHostValue(hosts)
		if err != nil {
			continue
		}
		if value.IsDomain {
			node := tree.Search(value.Domain)
			cyclic := false
			for node != nil && node.Data().IsDomain {
				if node.Data().Domain == domain {
					cyclic = true
					break
				}
				node = tree.Search(node.Data().Domain)
			}
			if cyclic {
				continue
			}
		}
		if err := tree.Insert(domain, value); err != nil {
			log.Warnln("[APP] preview skip hosts entry %q: %v", domain, err)
		}
	}
	tree.Optimize()
	hosts := resolver.NewHosts(tree)
	return &hosts
}

// Disable periodic refresh and background health checks on preview providers.
func sanitizePreviewProvider(mapping map[string]any) map[string]any {
	clone := maps.Clone(mapping)
	clone["interval"] = 0
	clone["health-check"] = map[string]any{
		"enable": false,
		"lazy":   true,
	}
	return clone
}

func sortPreviewGroups(groupsConfig []map[string]any) error {
	type graphNode struct {
		indegree int
		data     map[string]any
		option   *outboundgroup.GroupCommonOption
	}
	decoder := structure.NewDecoder(structure.Option{TagName: "group", WeaklyTypedInput: true})
	graph := make(map[string]*graphNode, len(groupsConfig))
	for _, mapping := range groupsConfig {
		option := &outboundgroup.GroupCommonOption{}
		if err := decoder.Decode(mapping, option); err != nil {
			return fmt.Errorf("ProxyGroup %s: %w", option.Name, err)
		}
		groupName := option.Name
		if node, ok := graph[groupName]; ok {
			if node.data != nil {
				return fmt.Errorf("ProxyGroup %s: duplicate group name", groupName)
			}
			node.data = mapping
			node.option = option
		} else {
			graph[groupName] = &graphNode{data: mapping, option: option}
		}
		for _, proxy := range option.Proxies {
			if node, ok := graph[proxy]; ok {
				node.indegree++
			} else {
				graph[proxy] = &graphNode{indegree: 1}
			}
		}
	}

	index := 0
	queue := make([]string, 0, len(graph))
	for name, node := range graph {
		if node.indegree == 0 {
			queue = append(queue, name)
		}
	}
	for ; len(queue) > 0; queue = queue[1:] {
		name := queue[0]
		node := graph[name]
		if node.option != nil {
			index++
			groupsConfig[len(groupsConfig)-index] = node.data
			for _, proxy := range node.option.Proxies {
				child := graph[proxy]
				child.indegree--
				if child.indegree == 0 {
					queue = append(queue, proxy)
				}
			}
		}
		delete(graph, name)
	}
	if len(graph) > 0 {
		return fmt.Errorf("ProxyGroup dependency loop detected")
	}
	return nil
}

func previewProxiesData(pool *previewPool) ProxiesData {
	views := make(map[string]any, len(pool.allProxies))
	for name, proxy := range pool.allProxies {
		view := proxyView(proxy)
		if node, ok := view.(nodeView); ok && strings.HasSuffix(node.Name, previewNameSuffix) {
			node.Name = name
			view = node
		}
		views[name] = view
	}
	return ProxiesData{All: pool.groupNames, Proxies: views}
}
