package core

import (
	"context"
	"regexp"
	"slices"
	"strings"
	"sync"

	"github.com/metacubex/http"
)

const (
	googleSearchMaxBody = 4096
	googleYoutubeMax    = 192 * 1024
	googleGeminiMaxBody = 8192
)

var (
	googleSearchProbeUrl  = "https://www.google.com/search?q=test"
	youtubeRegionProbeUrl = "https://www.youtube.com/"
	geminiProbeUrl        = "https://gemini.google.com/"

	youtubeInnerTubeGLPattern = regexp.MustCompile(`"INNERTUBE_CONTEXT_GL"\s*:\s*"([A-Za-z]{2})"`)
	googleRestrictedRegions   = []string{"CN", "HK", "MO", "RU", "BY", "CU", "IR", "KP", "SY"}
)

type GooglePurityParams struct {
	ProxyName        string `json:"proxy-name"`
	Timeout          int64  `json:"timeout"`
	PreviewProfileID int64  `json:"preview-profile-id,omitempty"`
}

type GooglePurityResult struct {
	Reachable       bool     `json:"reachable"`
	SearchBlocked   bool     `json:"search-blocked"`
	YoutubeBotCheck bool     `json:"youtube-bot-check"`
	GoogleRegion    string   `json:"google-region,omitempty"`
	GeminiAvailable *bool    `json:"gemini-available,omitempty"`
	Delay           int64    `json:"delay,omitempty"`
	Chains          []string `json:"chains,omitempty"`
	Error           string   `json:"error,omitempty"`
}

func handleGooglePurity(params *GooglePurityParams) *GooglePurityResult {
	timeout := timeoutFromMillis(params.Timeout, defaultProbeTimeout)
	ctx, cancel := context.WithTimeout(context.Background(), timeout*2)
	defer cancel()

	headers := map[string]string{
		"User-Agent":      browserUserAgent,
		"Accept-Language": "en-US,en;q=0.9",
	}

	var (
		searchRes *ProbeResult
		ytRes     *ProbeResult
		geminiRes *ProbeResult
		wg        sync.WaitGroup
	)

	wg.Add(3)
	go func() {
		defer wg.Done()
		searchRes = runProbe(ctx, probeRequest{
			method:           http.MethodGet,
			url:              googleSearchProbeUrl,
			proxyName:        params.ProxyName,
			previewProfileID: params.PreviewProfileID,
			headers:          headers,
			timeout:          timeout,
			maxBody:          googleSearchMaxBody,
			noRedirect:       true,
		})
	}()
	go func() {
		defer wg.Done()
		ytRes = runProbe(ctx, probeRequest{
			method:           http.MethodGet,
			url:              youtubeRegionProbeUrl,
			proxyName:        params.ProxyName,
			previewProfileID: params.PreviewProfileID,
			headers:          headers,
			timeout:          timeout,
			maxBody:          googleYoutubeMax,
			until: func(tail string) bool {
				return youtubeInnerTubeGLPattern.MatchString(tail) ||
					strings.Contains(tail, `"GL":"`)
			},
		})
	}()
	go func() {
		defer wg.Done()
		geminiRes = runProbe(ctx, probeRequest{
			method:           http.MethodGet,
			url:              geminiProbeUrl,
			proxyName:        params.ProxyName,
			previewProfileID: params.PreviewProfileID,
			headers:          headers,
			timeout:          timeout,
			maxBody:          googleGeminiMaxBody,
			noRedirect:       true,
		})
	}()
	wg.Wait()

	return buildGooglePurityResult(searchRes, ytRes, geminiRes)
}

func buildGooglePurityResult(searchRes, ytRes, geminiRes *ProbeResult) *GooglePurityResult {
	out := &GooglePurityResult{}

	if searchRes != nil && searchRes.Error == "" && searchRes.StatusCode > 0 {
		out.Reachable = true
		out.Delay = searchRes.Delay
		out.Chains = searchRes.Chains
		loc := ""
		if searchRes.header != nil {
			loc = strings.ToLower(searchRes.header.Get("Location"))
		}
		if searchRes.StatusCode == http.StatusTooManyRequests ||
			strings.Contains(loc, "/sorry/") ||
			bodyContains(searchRes, "/sorry/", "unusual traffic") {
			out.SearchBlocked = true
		}
	}

	if ytRes != nil && ytRes.Error == "" && ytRes.StatusCode > 0 {
		out.Reachable = true
		if len(out.Chains) == 0 {
			out.Chains = ytRes.Chains
		}
		if out.Delay == 0 {
			out.Delay = ytRes.Delay
		}
		if code := extractYouTubeRegion(ytRes.Body); code != "" {
			out.GoogleRegion = code
		}
		if strings.Contains(strings.ToLower(ytRes.Url), "/sorry/") ||
			bodyContains(
				ytRes,
				"sign in to confirm",
				"confirm you\u2019re not a bot",
				"confirm you're not a bot",
				"/sorry/",
			) {
			out.YoutubeBotCheck = true
		}
	}

	if geminiRes != nil && geminiRes.Error == "" && geminiRes.StatusCode > 0 {
		out.Reachable = true
		if len(out.Chains) == 0 {
			out.Chains = geminiRes.Chains
		}
		if out.Delay == 0 {
			out.Delay = geminiRes.Delay
		}
		avail := evaluateGeminiAvailability(geminiRes, out.GoogleRegion)
		out.GeminiAvailable = &avail
	} else if out.GoogleRegion != "" && slices.Contains(googleRestrictedRegions, out.GoogleRegion) {
		avail := false
		out.GeminiAvailable = &avail
	}

	if !out.Reachable {
		out.Error = firstProbeError(searchRes, ytRes, geminiRes)
	}
	return out
}

func extractYouTubeRegion(body string) string {
	if code := firstSubmatch(youtubeInnerTubeGLPattern, body); code != "" {
		return normalizeRegion(code)
	}
	for _, pattern := range youTubeRegionPatterns {
		if code := firstSubmatch(pattern, body); code != "" {
			return normalizeRegion(code)
		}
	}
	return ""
}

func evaluateGeminiAvailability(res *ProbeResult, googleRegion string) bool {
	if googleRegion != "" && slices.Contains(googleRestrictedRegions, googleRegion) {
		return false
	}
	if res.StatusCode == http.StatusForbidden || res.StatusCode == http.StatusUnavailableForLegalReasons {
		return false
	}
	loc := ""
	if res.header != nil {
		loc = strings.ToLower(res.header.Get("Location"))
	}
	if strings.Contains(loc, "/faq") ||
		strings.Contains(loc, "unsupported") ||
		strings.Contains(loc, "not-available") {
		return false
	}
	if bodyContains(res, "gemini isn't currently supported", "not available in your country") {
		return false
	}
	return res.StatusCode >= 200 && res.StatusCode < 400
}

func firstProbeError(results ...*ProbeResult) string {
	for _, res := range results {
		if res != nil && res.Error != "" {
			return res.Error
		}
	}
	return probeErrorFailed
}
