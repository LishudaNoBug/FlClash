//go:build !windows

package core

import "net"

type tcpSocketStats struct {
	BytesOut        uint64
	BytesRetrans    uint64
	RttUs           uint32
	TimeoutEpisodes uint32
}

// readTCPSocketStats is a no-op outside Windows; cross-platform AI telemetry
// still tracks connection lifecycle (healthy streams vs early zero-byte drops).
func readTCPSocketStats(*net.TCPConn) (tcpSocketStats, bool) {
	return tcpSocketStats{}, false
}
