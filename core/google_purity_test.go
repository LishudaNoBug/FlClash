package core

import (
	"net/http"
	"testing"
)

func TestHandleGooglePurityCleanUS(t *testing.T) {
	withProbeProxies(t, "node-a")
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/search":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte("<html>ok</html>"))
		case "/youtube":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"INNERTUBE_CONTEXT_GL":"US"}`))
		case "/gemini":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte("<html>Gemini</html>"))
		default:
			w.WriteHeader(http.StatusNotFound)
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

	res := handleGooglePurity(&GooglePurityParams{ProxyName: "node-a", Timeout: 4000})
	if !res.Reachable {
		t.Fatalf("expected Reachable=true, got %+v", res)
	}
	if res.SearchBlocked {
		t.Errorf("expected SearchBlocked=false, got true")
	}
	if res.YoutubeBotCheck {
		t.Errorf("expected YoutubeBotCheck=false, got true")
	}
	if res.GoogleRegion != "US" {
		t.Errorf("GoogleRegion = %q, want US", res.GoogleRegion)
	}
	if res.GeminiAvailable == nil || !*res.GeminiAvailable {
		t.Errorf("GeminiAvailable = %v, want true", res.GeminiAvailable)
	}
}

func TestHandleGooglePurityDetectsCaptchaAndRestrictedRegion(t *testing.T) {
	withProbeProxies(t, "node-b")
	server := probeServer(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/search":
			w.Header().Set("Location", "https://www.google.com/sorry/index?continue=x")
			w.WriteHeader(http.StatusFound)
		case "/youtube":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"INNERTUBE_CONTEXT_GL":"HK"} Sign in to confirm you're not a bot`))
		case "/gemini":
			w.Header().Set("Location", "https://gemini.google.com/faq")
			w.WriteHeader(http.StatusFound)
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

	res := handleGooglePurity(&GooglePurityParams{ProxyName: "node-b", Timeout: 4000})
	if !res.Reachable {
		t.Fatalf("expected Reachable=true")
	}
	if !res.SearchBlocked {
		t.Errorf("expected SearchBlocked=true")
	}
	if !res.YoutubeBotCheck {
		t.Errorf("expected YoutubeBotCheck=true")
	}
	if res.GoogleRegion != "HK" {
		t.Errorf("GoogleRegion = %q, want HK", res.GoogleRegion)
	}
	if res.GeminiAvailable == nil || *res.GeminiAvailable {
		t.Errorf("GeminiAvailable = %v, want false", res.GeminiAvailable)
	}
}
