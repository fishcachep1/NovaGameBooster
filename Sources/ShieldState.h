// ShieldState.h
// Shared toggle state — iOS 18, arm64, A12+
#pragma once
#import <Foundation/Foundation.h>

typedef struct {
    // ── Lớp 1: Beacon relay (giả response thay vì drop)
    BOOL beaconRelayEnabled;
    // ── Lớp 2: DNS block getaddrinfo
    BOOL dnsBlockEnabled;
    // ── Lớp 3: NSURLSession intercept
    BOOL urlSessionBlockEnabled;
    // ── Lớp 4: Anti-debug — noop ptrace PT_DENY_ATTACH
    BOOL antiDebugEnabled;
    // ── Lớp 5: JB path hide — stat/lstat/access/fopen
    BOOL jbHideEnabled;
    // ── Lớp 6: Process list clean — sysctl P_TRACED strip
    BOOL processHideEnabled;
    // ── Lớp 7: Dyld image list spoof — ẩn framework lạ
    BOOL dyldSpoofEnabled;
    // ── Lớp 8: RAM pressure relief
    BOOL ramCleanEnabled;
} ShieldStateType;

extern ShieldStateType ShieldState;

void ShieldStateLoad(void);
void ShieldStateSave(void);
void ShieldStateSetDefault(void);
