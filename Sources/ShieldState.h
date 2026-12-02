// ShieldState.h — toggle state shared across all modules
#pragma once
#import <Foundation/Foundation.h>

// All toggles live here. Hooks read these values at call time.
// Persisted to NSUserDefaults under key "ShieldState".
typedef struct {
    BOOL dnsBlockEnabled;      // Block AC telemetry beacons via getaddrinfo
    BOOL antiDebugEnabled;     // Noop ptrace PT_DENY_ATTACH
    BOOL jbHideEnabled;        // Hide JB paths from stat/lstat/access
    BOOL processHideEnabled;   // Strip P_TRACED from sysctl proc list
    BOOL ramCleanEnabled;      // Periodic malloc pressure relief
    BOOL urlSessionBlockEnabled; // Block AC HTTP via NSURLSession swizzle
} ShieldStateType;

extern ShieldStateType ShieldState;

void ShieldStateLoad(void);
void ShieldStateSave(void);
void ShieldStateSetDefault(void);
