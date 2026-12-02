//go:build windows

package core

import (
	"net"
	"syscall"
	"unsafe"
)

// sioTCPInfo is Windows SIO_TCP_INFO (IOC_INOUT | IOC_VENDOR | 39).
const sioTCPInfo = 0xD8000027

// tcpInfoV0 matches Windows mstcpip.h TCP_INFO_v0 (88 bytes on x64/arm64).
type tcpInfoV0 struct {
	State             uint32
	Mss               uint32
	ConnectionTimeMs  uint64
	TimestampsEnabled uint8
	_                 [3]byte
	RttUs             uint32
	MinRttUs          uint32
	BytesInFlight     uint32
	Cwnd              uint32
	SndWnd            uint32
	RcvWnd            uint32
	RcvBuf            uint32
	BytesOut          uint64
	BytesIn           uint64
	BytesReordered    uint32
	BytesRetrans      uint32
	FastRetrans       uint32
	DupAcksIn         uint32
	TimeoutEpisodes   uint32
	SynRetrans        uint8
	_                 [3]byte
}

type tcpSocketStats struct {
	BytesOut        uint64
	BytesRetrans    uint64
	RttUs           uint32
	TimeoutEpisodes uint32
}

// readTCPSocketStats queries Windows SIO_TCP_INFO on an active TCP socket
// without cgo or extra traffic.
func readTCPSocketStats(conn *net.TCPConn) (tcpSocketStats, bool) {
	if conn == nil {
		return tcpSocketStats{}, false
	}
	raw, err := conn.SyscallConn()
	if err != nil {
		return tcpSocketStats{}, false
	}
	var (
		info     tcpInfoV0
		version  uint32
		returned uint32
		ioctlErr error
	)
	ctrlErr := raw.Control(func(fd uintptr) {
		ioctlErr = syscall.WSAIoctl(
			syscall.Handle(fd),
			sioTCPInfo,
			(*byte)(unsafe.Pointer(&version)),
			uint32(unsafe.Sizeof(version)),
			(*byte)(unsafe.Pointer(&info)),
			uint32(unsafe.Sizeof(info)),
			&returned,
			nil,
			0,
		)
	})
	if ctrlErr != nil || ioctlErr != nil || returned < uint32(unsafe.Sizeof(info)) {
		return tcpSocketStats{}, false
	}
	return tcpSocketStats{
		BytesOut:        info.BytesOut,
		BytesRetrans:    uint64(info.BytesRetrans),
		RttUs:           info.RttUs,
		TimeoutEpisodes: info.TimeoutEpisodes,
	}, true
}
