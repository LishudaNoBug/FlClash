package core

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"go.yaml.in/yaml/v3"
)

const baseProfile = `x-defaults: &socks {type: socks5, server: 127.0.0.1, port: 1080}
mixed-port: 7000
dns:
  enable: true
  nameserver: [223.5.5.5]
proxies:
  - {<<: *socks, name: a}
  - name: b
    type: vless
    server: 127.0.0.1
    port: 443
    uuid: 2a70e3a9-b4ce-4f20-908d-e99950a0a611
    network: tcp
    tls: true
    reality-opts: {public-key: SbVKOEMjK0sIlbwg4akyBg5mL5KZwwB-ed4eEE7YnRc, short-id: 0123}
proxy-groups:
  - {name: g, type: select, proxies: [a, b]}
sub-rules:
  sub: ["MATCH,g"]
rules:
  - DOMAIN-SUFFIX,example.com,g
  - match,DIRECT
  - MATCH,g
`

func writeBaseProfile(t *testing.T, profile string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "profile.yaml")
	if err := os.WriteFile(path, []byte(profile), 0o600); err != nil {
		t.Fatalf("write profile: %v", err)
	}
	return path
}

// The overlay is the host's patch of what getProfileBase returned.
func overlayOf(t *testing.T, base *ProfileBase, rules []string, patch map[string]any) string {
	t.Helper()
	data, err := json.Marshal(base.Config)
	if err != nil {
		t.Fatalf("marshal base: %v", err)
	}
	var overlay map[string]any
	if err := json.Unmarshal(data, &overlay); err != nil {
		t.Fatalf("unmarshal base: %v", err)
	}
	delete(overlay, "rule")
	overlay["rules"] = rules
	for key, value := range patch {
		overlay[key] = value
	}
	data, err = json.Marshal(overlay)
	if err != nil {
		t.Fatalf("marshal overlay: %v", err)
	}
	return string(data)
}

func ruleStrings(cfg *config.Config) []string {
	rules := make([]string, 0, len(cfg.Rules))
	for _, rule := range cfg.Rules {
		rules = append(rules, rule.RuleType().String()+","+rule.Payload()+","+rule.Adapter())
	}
	return rules
}

func TestHandleGetProfileBaseLeavesTheBulkSectionsInTheCore(t *testing.T) {
	path := writeBaseProfile(t, baseProfile)

	base, err := handleGetProfileBase(PathParams{Path: path})

	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	raw := base.Config
	if raw.Proxy != nil || raw.ProxyGroup != nil || raw.Rule != nil || raw.SubRules != nil {
		t.Errorf("config kept a bulk section: %+v", raw)
	}
	if raw.MixedPort != 7000 || !raw.DNS.Enable {
		t.Errorf("config dropped a section the host patches: mixed-port %d, dns %t", raw.MixedPort, raw.DNS.Enable)
	}
	if base.Proxies != 2 || base.ProxyGroups != 1 || base.Rules != 3 {
		t.Errorf("counts = %d/%d/%d, want 2/1/3", base.Proxies, base.ProxyGroups, base.Rules)
	}
	if want := []string{"match,DIRECT", "MATCH,g"}; !reflect.DeepEqual(base.MatchRules, want) {
		t.Errorf("match rules = %v, want %v", base.MatchRules, want)
	}
	digest := sha256.Sum256([]byte(baseProfile))
	if base.Digest != hex.EncodeToString(digest[:]) {
		t.Errorf("digest = %s, want the sha256 of the file", base.Digest)
	}
}

func TestHandleGetProfileOutboundsListsOnlyNamesAndTypes(t *testing.T) {
	path := writeBaseProfile(t, baseProfile)

	outbounds, err := handleGetProfileOutbounds(PathParams{Path: path})

	if err != nil {
		t.Fatalf("handleGetProfileOutbounds = %v", err)
	}
	want := &ProfileOutbounds{
		Proxies:     []ProfileOutbound{{Name: "a", Type: "socks5"}, {Name: "b", Type: "vless"}},
		ProxyGroups: []ProfileOutbound{{Name: "g", Type: "select"}},
	}
	if !reflect.DeepEqual(outbounds, want) {
		t.Errorf("outbounds = %+v, want %+v", outbounds, want)
	}
}

func TestHandleBuildProfileWritesTheMergedConfigWhereTheHostReadsSpills(t *testing.T) {
	withSpillHome(t, responseSpillThreshold)
	path := writeBaseProfile(t, baseProfile)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	overlay := overlayOf(t, base, []string{"DOMAIN,added.test,DIRECT"}, nil)

	built, err := handleBuildProfile(&SetupBase{Path: path, Overlay: overlay})

	if err != nil {
		t.Fatalf("handleBuildProfile = %v", err)
	}
	if filepath.Dir(built) != spilledResponseDir() {
		t.Errorf("built %s, want it in %s", built, spilledResponseDir())
	}
	cfg, err := loadConfig(built)
	if err != nil {
		t.Fatalf("loadConfig(built) = %v", err)
	}
	if got := ruleStrings(cfg); len(got) != 4 || got[0] != "Domain,added.test,DIRECT" {
		t.Errorf("rules = %v, want the added rule before the profile's three", got)
	}
}

func TestLoadConfigWithBasePutsTheAddedRulesFirstAndTheOverlayOverTheRest(t *testing.T) {
	path := writeBaseProfile(t, baseProfile)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	overlay := overlayOf(t, base, []string{"DOMAIN,added.test,DIRECT"}, map[string]any{
		"mixed-port": 7890,
		"dns":        map[string]any{"enable": true, "nameserver": []string{"1.1.1.1"}},
	})
	configPath := filepath.Join(t.TempDir(), "config.yaml")

	cfg, err := loadConfigWithBase(&SetupBase{Path: path, Overlay: overlay}, configPath)

	if err != nil {
		t.Fatalf("loadConfigWithBase = %v", err)
	}
	want := []string{
		"Domain,added.test,DIRECT",
		"DomainSuffix,example.com,g",
		"Match,,DIRECT",
		"Match,,g",
	}
	if got := ruleStrings(cfg); !reflect.DeepEqual(got, want) {
		t.Errorf("rules = %v, want %v", got, want)
	}
	if cfg.General.MixedPort != 7890 {
		t.Errorf("mixed-port = %d, want the overlay's", cfg.General.MixedPort)
	}
	if len(cfg.DNS.NameServer) != 1 || !strings.Contains(cfg.DNS.NameServer[0].Addr, "1.1.1.1") {
		t.Errorf("nameservers = %+v, want only the overlay's", cfg.DNS.NameServer)
	}
	for _, name := range []string{"a", "b", "g"} {
		if cfg.Proxies[name] == nil {
			t.Errorf("proxy %s is missing", name)
		}
	}
	if len(cfg.SubRules["sub"]) != 1 {
		t.Errorf("sub-rules = %v, want the profile's", cfg.SubRules)
	}
}

// The Android service and mihomo's controller reload config.yaml without the
// profile, and the anchor it was written with sits in a section the overlay drops.
func TestLoadConfigWithBaseWritesAConfigThatLoadsAlone(t *testing.T) {
	path := writeBaseProfile(t, baseProfile)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	configPath := filepath.Join(t.TempDir(), "config.yaml")
	cfg, err := loadConfigWithBase(
		&SetupBase{Path: path, Overlay: overlayOf(t, base, []string{"DOMAIN,added.test,DIRECT"}, nil)},
		configPath,
	)
	if err != nil {
		t.Fatalf("loadConfigWithBase = %v", err)
	}

	reloaded, err := loadConfig(configPath)

	if err != nil {
		t.Fatalf("loadConfig(config.yaml) = %v", err)
	}
	if got, want := ruleStrings(reloaded), ruleStrings(cfg); !reflect.DeepEqual(got, want) {
		t.Errorf("reloaded rules = %v, want %v", got, want)
	}
	if len(reloaded.Proxies) != len(cfg.Proxies) {
		t.Errorf("reloaded %d proxies, want %d", len(reloaded.Proxies), len(cfg.Proxies))
	}
	raw, err := readRawConfig(configPath)
	if err != nil {
		t.Fatalf("readRawConfig(config.yaml) = %v", err)
	}
	for _, proxy := range raw.Proxy {
		if proxy["name"] != "b" {
			continue
		}
		if got := proxy["reality-opts"].(map[string]any)["short-id"]; got != "0123" {
			t.Errorf("short-id = %#v, want the literal 0123", got)
		}
	}
}

func TestLoadConfigWithBaseKeepsAnEmptyProfileOnTheDefaults(t *testing.T) {
	path := writeBaseProfile(t, "")

	cfg, err := loadConfigWithBase(
		&SetupBase{Path: path, Overlay: `{"rules": ["MATCH,DIRECT"]}`},
		filepath.Join(t.TempDir(), "config.yaml"),
	)

	if err != nil {
		t.Fatalf("loadConfigWithBase = %v", err)
	}
	if got := ruleStrings(cfg); !reflect.DeepEqual(got, []string{"Match,,DIRECT"}) {
		t.Errorf("rules = %v, want the added rule alone", got)
	}
}

func TestLoadConfigWithBaseRejectsAProfileThatIsNotAMapping(t *testing.T) {
	path := writeBaseProfile(t, "- a\n- b\n")
	configPath := filepath.Join(t.TempDir(), "config.yaml")

	if _, err := loadConfigWithBase(&SetupBase{Path: path, Overlay: "{}"}, configPath); err == nil {
		t.Fatal("loadConfigWithBase accepted a list as a config")
	}
	if _, err := os.Stat(configPath); !os.IsNotExist(err) {
		t.Errorf("stat config.yaml = %v, want the failed apply to leave it alone", err)
	}
}

func TestLoadSetupConfigReadsConfigYamlWithoutABase(t *testing.T) {
	home := t.TempDir()
	previous := constant.Path.HomeDir()
	constant.SetHomeDir(home)
	t.Cleanup(func() { constant.SetHomeDir(previous) })
	profile := "rules:\n  - MATCH,REJECT\n"
	if err := os.WriteFile(filepath.Join(home, "config.yaml"), []byte(profile), 0o600); err != nil {
		t.Fatalf("write config: %v", err)
	}

	cfg, err := loadSetupConfig(&SetupParams{})

	if err != nil {
		t.Fatalf("loadSetupConfig = %v", err)
	}
	if got := ruleStrings(cfg); !reflect.DeepEqual(got, []string{"Match,,REJECT"}) {
		t.Errorf("rules = %v, want config.yaml's", got)
	}
}

func TestHandleGetProxyDefinitionReadsTheRunningConfig(t *testing.T) {
	home := t.TempDir()
	previous := constant.Path.HomeDir()
	constant.SetHomeDir(home)
	t.Cleanup(func() { constant.SetHomeDir(previous) })
	if err := os.WriteFile(filepath.Join(home, "config.yaml"), []byte(baseProfile), 0o600); err != nil {
		t.Fatalf("write config: %v", err)
	}

	merged, err := handleGetProxyDefinition(NameParams{Name: "a"})
	if err != nil {
		t.Fatalf("handleGetProxyDefinition(a) = %v", err)
	}
	reality, err := handleGetProxyDefinition(NameParams{Name: "b"})
	if err != nil {
		t.Fatalf("handleGetProxyDefinition(b) = %v", err)
	}
	group, err := handleGetProxyDefinition(NameParams{Name: "g"})
	if err != nil {
		t.Fatalf("handleGetProxyDefinition(g) = %v", err)
	}

	want := map[string]any{"name": "a", "type": "socks5", "server": "127.0.0.1", "port": 1080}
	if !reflect.DeepEqual(merged, want) {
		t.Errorf("definition of a = %v, want %v", merged, want)
	}
	if opts, _ := reality["reality-opts"].(map[string]any); opts["short-id"] != "0123" {
		t.Errorf("reality-opts of b = %v, want short-id kept as the string 0123", reality["reality-opts"])
	}
	if group != nil {
		t.Errorf("definition of group g = %v, want none", group)
	}
}

func TestHandleGetProxyDefinitionReadsAProviderProxyAsItsProviderBuildsIt(t *testing.T) {
	home := t.TempDir()
	previous := constant.Path.HomeDir()
	constant.SetHomeDir(home)
	t.Cleanup(func() { constant.SetHomeDir(previous) })
	const subscription = `proxies:
  - {name: a, type: socks5, server: 127.0.0.1, port: 1080}
  - {name: b, type: socks5, server: 127.0.0.2, port: 1080}
`
	const running = `proxy-providers:
  sub:
    type: file
    path: ./sub.yaml
    exclude-filter: ^a$
    override: {additional-prefix: "S-", udp: false}
  inline:
    type: inline
    payload:
      - {name: c, type: socks5, server: 127.0.0.3, port: 1080}
`
	for path, content := range map[string]string{"sub.yaml": subscription, "config.yaml": running} {
		if err := os.WriteFile(filepath.Join(home, path), []byte(content), 0o600); err != nil {
			t.Fatalf("write %s: %v", path, err)
		}
	}
	raw, err := readRawConfig(runningConfigPath())
	if err != nil {
		t.Fatalf("read running config: %v", err)
	}
	providers := map[string]cp.ProxyProvider{}
	for name, mapping := range raw.ProxyProvider {
		pd, err := provider.ParseProxyProvider(name, mapping, nil)
		if err != nil {
			t.Fatalf("parse provider %s: %v", name, err)
		}
		if err := pd.Initial(); err != nil {
			t.Fatalf("load provider %s: %v", name, err)
		}
		t.Cleanup(func() { _ = pd.(interface{ Close() error }).Close() })
		providers[name] = pd
	}
	withTunnelProviders(t, providers, nil)

	for name, want := range map[string]map[string]any{
		"S-b": {"name": "S-b", "type": "socks5", "server": "127.0.0.2", "port": 1080, "udp": false},
		"c":   {"name": "c", "type": "socks5", "server": "127.0.0.3", "port": 1080},
		"a":   nil,
	} {
		got, err := handleGetProxyDefinition(NameParams{Name: name})
		if err != nil {
			t.Fatalf("handleGetProxyDefinition(%s) = %v", name, err)
		}
		if want == nil && got != nil || want != nil && !reflect.DeepEqual(got, want) {
			t.Errorf("definition of %s = %v, want %v", name, got, want)
		}
	}
}

func TestEncodeConfigMappingKeepsEveryKeyAfterAnOpenEndedScalar(t *testing.T) {
	rules := make([]string, encodeSliceLength*2+1)
	for i := range rules {
		rules[i] = fmt.Sprintf("DOMAIN,%d.test,DIRECT", i)
	}
	var mapping yaml.Node
	if err := mapping.Encode(map[string]any{"rules": rules}); err != nil {
		t.Fatalf("encode rules: %v", err)
	}
	note := []*yaml.Node{
		{Kind: yaml.ScalarNode, Tag: "!!str", Value: "a-note"},
		{Kind: yaml.ScalarNode, Tag: "!!str", Value: "kept\n\n", Style: yaml.LiteralStyle},
	}
	mapping.Content = append(note, mapping.Content...)
	var out bytes.Buffer

	if err := encodeConfigMapping(&out, &mapping); err != nil {
		t.Fatalf("encodeConfigMapping = %v", err)
	}

	var decoded struct {
		Note  string   `yaml:"a-note"`
		Rules []string `yaml:"rules"`
	}
	if err := yaml.Unmarshal(out.Bytes(), &decoded); err != nil {
		t.Fatalf("decode = %v", err)
	}
	if decoded.Note != "kept\n\n" {
		t.Errorf("note = %q, want its trailing lines kept", decoded.Note)
	}
	if !reflect.DeepEqual(decoded.Rules, rules) {
		t.Errorf("decoded %d rules, want all %d in order", len(decoded.Rules), len(rules))
	}
}

func yamlSeqNode(t *testing.T, raw string) *yaml.Node {
	t.Helper()
	var doc yaml.Node
	if err := yaml.Unmarshal([]byte(raw), &doc); err != nil {
		t.Fatalf("unmarshal yaml: %v", err)
	}
	if len(doc.Content) == 0 {
		return nil
	}
	return doc.Content[0]
}

func decodeGroupMaps(t *testing.T, node *yaml.Node) []map[string]any {
	t.Helper()
	if node == nil {
		return nil
	}
	var out []map[string]any
	if err := node.Decode(&out); err != nil {
		t.Fatalf("decode groups: %v", err)
	}
	return out
}

func TestPrependProxyGroupsExtractsPrimaryFallbackAndPreservesOriginalGroups(t *testing.T) {
	added := yamlSeqNode(t, `
- name: AI-Antigravity
  type: select
  include-all: true
  proxies: [DIRECT]
- name: AI-Gemini
  type: select
  include-all: true
  proxies: [DIRECT]
- name: AI-OpenAI
  type: select
  include-all: true
  proxies: [DIRECT]
`)
	profile := yamlSeqNode(t, `
- name: GLOBAL
  type: select
  proxies: [MainProxy]
- name: HiddenGroup
  type: select
  hidden: true
  proxies: [a]
- name: Auto
  type: url-test
  proxies: [a, b]
- name: MainProxy
  type: select
  proxies: [Auto, a, b]
`)

	merged, err := prependProxyGroups(added, profile)
	if err != nil {
		t.Fatalf("prependProxyGroups = %v", err)
	}

	groups := decodeGroupMaps(t, merged)
	if len(groups) != 7 {
		t.Fatalf("len(groups) = %d, want 7: %+v", len(groups), groups)
	}
	wantOrder := []string{"AI-Antigravity", "AI-Gemini", "AI-OpenAI", "GLOBAL", "HiddenGroup", "Auto", "MainProxy"}
	for i, wantName := range wantOrder {
		if groups[i]["name"] != wantName {
			t.Errorf("groups[%d].name = %v, want %s", i, groups[i]["name"], wantName)
		}
	}
	for i := 0; i < 3; i++ {
		wantProxies := []any{"MainProxy", "DIRECT"}
		if !reflect.DeepEqual(groups[i]["proxies"], wantProxies) {
			t.Errorf("groups[%d].proxies = %#v, want %#v", i, groups[i]["proxies"], wantProxies)
		}
		if groups[i]["include-all"] != true {
			t.Errorf("groups[%d].include-all = %#v, want true", i, groups[i]["include-all"])
		}
	}
}

func TestPrependProxyGroupsDeduplicatesByNameAndKeepsOriginalGroup(t *testing.T) {
	added := yamlSeqNode(t, `
- name: AI-Antigravity
  type: select
  include-all: true
  proxies: [DIRECT]
- name: AI-Gemini
  type: select
  include-all: true
  proxies: [DIRECT]
- name: AI-OpenAI
  type: select
  include-all: true
  proxies: [DIRECT]
`)
	profile := yamlSeqNode(t, `
- name: AI-Antigravity
  type: select
  proxies: [a]
- name: AutoBest
  type: url-test
  proxies: [a, b]
`)

	merged, err := prependProxyGroups(added, profile)
	if err != nil {
		t.Fatalf("prependProxyGroups = %v", err)
	}

	groups := decodeGroupMaps(t, merged)
	if len(groups) != 4 {
		t.Fatalf("len(groups) = %d, want 4: %+v", len(groups), groups)
	}
	wantOrder := []string{"AI-Gemini", "AI-OpenAI", "AI-Antigravity", "AutoBest"}
	for i, wantName := range wantOrder {
		if groups[i]["name"] != wantName {
			t.Errorf("groups[%d].name = %v, want %s", i, groups[i]["name"], wantName)
		}
	}
	// AI-Gemini and AI-OpenAI fall back to url-test group AutoBest (skipping
	// AI-Antigravity), while the profile's existing AI-Antigravity stays untouched.
	for i := 0; i < 2; i++ {
		if !reflect.DeepEqual(groups[i]["proxies"], []any{"AutoBest", "DIRECT"}) {
			t.Errorf("groups[%d] proxies = %#v, want [AutoBest DIRECT]", i, groups[i]["proxies"])
		}
	}
	if !reflect.DeepEqual(groups[2]["proxies"], []any{"a"}) {
		t.Errorf("existing AI-Antigravity proxies = %#v, want [a]", groups[2]["proxies"])
	}
}

func TestPrependProxyGroupsFallsBackToDirectWhenProfileHasNoGroups(t *testing.T) {
	added := yamlSeqNode(t, `
- name: AI-Antigravity
  type: select
  include-all: true
- name: AI-Gemini
  type: select
  include-all: true
  proxies: [DIRECT]
- name: AI-OpenAI
  type: select
  include-all: true
  proxies: [DIRECT]
`)

	merged, err := prependProxyGroups(added, nil)
	if err != nil {
		t.Fatalf("prependProxyGroups = %v", err)
	}

	groups := decodeGroupMaps(t, merged)
	if len(groups) != 3 {
		t.Fatalf("len(groups) = %d, want 3", len(groups))
	}
	for i := range groups {
		if !reflect.DeepEqual(groups[i]["proxies"], []any{"DIRECT"}) {
			t.Errorf("groups[%d].proxies = %#v, want [DIRECT]", i, groups[i]["proxies"])
		}
	}
}

func TestLoadConfigWithBaseInjectsAiDualTrackGroupsAndQuicRules(t *testing.T) {
	const profileWithProviders = `mixed-port: 7000
proxies:
  - {name: top-us, type: socks5, server: 127.0.0.1, port: 1080}
proxy-providers:
  inline-sub:
    type: inline
    payload:
      - {name: provider-jp, type: socks5, server: 127.0.0.2, port: 1080}
proxy-groups:
  - {name: Main, type: select, proxies: [top-us], use: [inline-sub]}
rules:
  - DOMAIN-SUFFIX,example.com,Main
  - MATCH,Main
`
	path := writeBaseProfile(t, profileWithProviders)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	aiRules := []string{
		"AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,googleapis.com)),REJECT",
		"AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,google.com)),REJECT",
		"AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,antigravity.google)),REJECT",
		"AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,chatgpt.com)),REJECT",
		"AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,openai.com)),REJECT",
		"DOMAIN-SUFFIX,antigravity.google,AI-Antigravity",
		"DOMAIN-SUFFIX,cloudcode-pa.googleapis.com,AI-Antigravity",
		"DOMAIN-SUFFIX,daily-cloudcode-pa.googleapis.com,AI-Antigravity",
		"DOMAIN-SUFFIX,aisandbox-pa.googleapis.com,AI-Antigravity",
		"AND,((PROCESS-NAME,Antigravity.exe),(DOMAIN-SUFFIX,oauth2.googleapis.com)),AI-Antigravity",
		"AND,((PROCESS-NAME,Antigravity.exe),(DOMAIN-SUFFIX,accounts.google.com)),AI-Antigravity",
		"AND,((PROCESS-NAME,language_server_windows_x64.exe),(DOMAIN-SUFFIX,oauth2.googleapis.com)),AI-Antigravity",
		"AND,((PROCESS-NAME,language_server_windows_x64.exe),(DOMAIN-SUFFIX,accounts.google.com)),AI-Antigravity",
		"DOMAIN-SUFFIX,generativelanguage.googleapis.com,AI-Gemini",
		"DOMAIN-SUFFIX,alkalimakersuite-pa.clients6.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,makersuite.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,aistudio.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,gemini.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,bard.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,deepmind.google,AI-Gemini",
		"DOMAIN-SUFFIX,notebooklm.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,jules.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,oauth2.googleapis.com,AI-Gemini",
		"DOMAIN-SUFFIX,accounts.google.com,AI-Gemini",
		"DOMAIN-SUFFIX,openai.com,AI-OpenAI",
		"DOMAIN-SUFFIX,chatgpt.com,AI-OpenAI",
		"DOMAIN-SUFFIX,oaistatic.com,AI-OpenAI",
		"DOMAIN-SUFFIX,oaiusercontent.com,AI-OpenAI",
		"DOMAIN-SUFFIX,sora.com,AI-OpenAI",
	}
	overlay := overlayOf(t, base, aiRules, map[string]any{
		"proxy-groups": []map[string]any{
			{"name": "AI-Antigravity", "type": "select", "include-all": true, "proxies": []string{"DIRECT"}},
			{"name": "AI-Gemini", "type": "select", "include-all": true, "proxies": []string{"DIRECT"}},
			{"name": "AI-OpenAI", "type": "select", "include-all": true, "proxies": []string{"DIRECT"}},
		},
	})
	configPath := filepath.Join(t.TempDir(), "config.yaml")

	cfg, err := loadConfigWithBase(&SetupBase{Path: path, Overlay: overlay}, configPath)
	if err != nil {
		t.Fatalf("loadConfigWithBase = %v", err)
	}

	gotRules := ruleStrings(cfg)
	if len(gotRules) != len(aiRules)+2 {
		t.Fatalf("len(rules) = %d, want %d: %v", len(gotRules), len(aiRules)+2, gotRules)
	}
	if !strings.HasPrefix(gotRules[0], "AND,") || !strings.HasSuffix(gotRules[0], ",REJECT") {
		t.Errorf("first rule = %q, want QUIC UDP 443 REJECT", gotRules[0])
	}
	if gotRules[5] != "DomainSuffix,antigravity.google,AI-Antigravity" {
		t.Errorf("rule[5] = %q, want antigravity.google -> AI-Antigravity", gotRules[5])
	}
	if gotRules[13] != "DomainSuffix,generativelanguage.googleapis.com,AI-Gemini" {
		t.Errorf("rule[13] = %q, want generativelanguage.googleapis.com -> AI-Gemini", gotRules[13])
	}
	if gotRules[24] != "DomainSuffix,openai.com,AI-OpenAI" {
		t.Errorf("rule[24] = %q, want openai.com -> AI-OpenAI", gotRules[24])
	}
	if gotRules[len(gotRules)-1] != "Match,,Main" {
		t.Errorf("last rule = %q, want Match,,Main", gotRules[len(gotRules)-1])
	}

	for _, pd := range cfg.Providers {
		if err := pd.Initial(); err != nil {
			t.Fatalf("provider %s Initial = %v", pd.Name(), err)
		}
		if closer, ok := pd.(interface{ Close() error }); ok {
			t.Cleanup(func() { _ = closer.Close() })
		}
	}

	for _, name := range []string{"AI-Antigravity", "AI-Gemini", "AI-OpenAI"} {
		groupProxy := cfg.Proxies[name]
		if groupProxy == nil {
			t.Fatalf("missing injected group %s", name)
		}
		if groupProxy.Type() != constant.Selector {
			t.Errorf("%s type = %v, want Selector", name, groupProxy.Type())
		}
		// Cold-start default selection must seamlessly follow Main.
		if got := groupProxy.Unwrap(nil, false).Name(); got != "Main" {
			t.Errorf("%s cold-start selection = %q, want Main", name, got)
		}
		selector, ok := adapterAs[*outboundgroup.Selector](groupProxy)
		if !ok {
			t.Fatalf("%s is not a Selector", name)
		}
		if selector.Now() != "Main" {
			t.Errorf("%s Now() = %q, want Main", name, selector.Now())
		}
		members := map[string]bool{}
		var memberNames []string
		for _, member := range selector.GetProxies(false) {
			members[member.Name()] = true
			memberNames = append(memberNames, member.Name())
		}
		for _, wantMember := range []string{"Main", "DIRECT", "top-us", "provider-jp"} {
			if !members[wantMember] {
				t.Errorf("%s missing expected member %q (all=%v)", name, wantMember, memberNames)
			}
		}
	}
}

func TestLoadConfigWithBasePreservesRejectFallbackForAiGroups(t *testing.T) {
	const profile = `mixed-port: 7000
proxies:
  - {name: top-us, type: socks5, server: 127.0.0.1, port: 1080}
proxy-groups:
  - {name: Main, type: select, proxies: [top-us]}
rules:
  - MATCH,Main
`
	path := writeBaseProfile(t, profile)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatalf("handleGetProfileBase = %v", err)
	}
	overlay := overlayOf(t, base, []string{"DOMAIN-SUFFIX,openai.com,AI-OpenAI"}, map[string]any{
		"proxy-groups": []map[string]any{
			{"name": "AI-OpenAI", "type": "select", "include-all": true, "proxies": []string{"REJECT"}},
		},
	})
	configPath := filepath.Join(t.TempDir(), "config.yaml")

	cfg, err := loadConfigWithBase(&SetupBase{Path: path, Overlay: overlay}, configPath)
	if err != nil {
		t.Fatalf("loadConfigWithBase = %v", err)
	}
	groupProxy := cfg.Proxies["AI-OpenAI"]
	selector, ok := adapterAs[*outboundgroup.Selector](groupProxy)
	if !ok {
		t.Fatalf("AI-OpenAI is not a Selector")
	}
	if selector.Now() != "Main" {
		t.Errorf("AI-OpenAI cold-start Now() = %q, want Main", selector.Now())
	}
	members := map[string]bool{}
	for _, member := range selector.GetProxies(false) {
		members[member.Name()] = true
	}
	if !members["Main"] || !members["REJECT"] || !members["top-us"] {
		t.Errorf("AI-OpenAI members = %v, want Main, REJECT, top-us", members)
	}
	if members["DIRECT"] {
		t.Errorf("AI-OpenAI must not include DIRECT fallback to avoid IP leak")
	}
}
