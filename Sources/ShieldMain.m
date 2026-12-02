// ShieldMain.m
// Language: ObjC/C, Target: iOS 15-18, arm64
// Entry: __attribute__((constructor)) fires before ACE initializes
// Hook layer: fishhook (PLT-level, no inline patch = no .text modification)

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <sys/sysctl.h>
#include <sys/stat.h>
#include <netdb.h>
#include <pthread.h>
#include <malloc/malloc.h>
#include "fishhook.h"
#include "ShieldState.h"
#include "ShieldUI.h"

// ─── Original function pointers ───────────────────────────────────────────────
static int   (*orig_ptrace)(int, pid_t, caddr_t, int)  = NULL;
static int   (*orig_sysctl)(int*, u_int, void*, size_t*, void*, size_t) = NULL;
static int   (*orig_stat)(const char*, struct stat*)   = NULL;
static int   (*orig_lstat)(const char*, struct stat*)  = NULL;
static int   (*orig_access)(const char*, int)          = NULL;
static int   (*orig_getaddrinfo)(const char*, const char*,
                                  const struct addrinfo*,
                                  struct addrinfo**) = NULL;

// ─── ACE / Garena anticheat reporting domains ─────────────────────────────────
// These are the known Garena telemetry + ACE SDK upload endpoints.
// Reports travel through game socket, but these secondary beacons can be silenced.
static const char *kBlockedHosts[] = {
    "log.ff.garena.com",
    "safety.ff.garena.com",
    "anticheat.garena.com",
    "ace.garena.com",
    "sdkssl.garena.com",
    "sdklog.garena.com",
    "dlog.garena.com",
    "msdk.garena.com",
    "msdkbak.garena.com",
    "anticheatexpert.com",
    "speed.anticheatexpert.com",
    "dl.anticheatexpert.com",
    NULL
};

// ─── Jailbreak / tool paths ACE scans for ────────────────────────────────────
static const char *kJBPaths[] = {
    "/Applications/Cydia.app",
    "/Applications/Sileo.app",
    "/Applications/Zebra.app",
    "/Applications/Installer.app",
    "/usr/lib/libcycript.dylib",
    "/usr/bin/sshd",
    "/usr/sbin/sshd",
    "/bin/bash",
    "/bin/sh",
    "/etc/apt",
    "/private/var/lib/apt",
    "/private/var/lib/cydia",
    "/private/var/stash",
    "/private/var/jailbreak",
    "/var/jb",
    "/var/jb/usr/bin",
    "/Library/MobileSubstrate/MobileSubstrate.dylib",
    "/usr/lib/TweakInject.dylib",
    "/usr/lib/substitute-inserter.dylib",
    "/usr/lib/frida",
    NULL
};

// ─── Helpers ──────────────────────────────────────────────────────────────────
static BOOL path_is_jb(const char *path) {
    if (!path) return NO;
    for (int i = 0; kJBPaths[i] != NULL; i++) {
        if (strcmp(path, kJBPaths[i]) == 0) return YES;
    }
    return NO;
}

static BOOL host_is_blocked(const char *host) {
    if (!host || !ShieldState.dnsBlockEnabled) return NO;
    for (int i = 0; kBlockedHosts[i] != NULL; i++) {
        if (strcasecmp(host, kBlockedHosts[i]) == 0) return YES;
        // subdomain match
        size_t hlen = strlen(host);
        size_t blen = strlen(kBlockedHosts[i]);
        if (hlen > blen + 1 &&
            host[hlen - blen - 1] == '.' &&
            strcasecmp(host + hlen - blen, kBlockedHosts[i]) == 0) {
            return YES;
        }
    }
    return NO;
}

// ─── Hook: ptrace → noop ──────────────────────────────────────────────────────
// Defeats PT_DENY_ATTACH anti-debug that ACE installs on itself.
static int hook_ptrace(int request, pid_t pid, caddr_t addr, int data) {
    if (!ShieldState.antiDebugEnabled) return orig_ptrace(request, pid, addr, data);
    // PT_DENY_ATTACH = 31. Return 0 (success) silently.
    if (request == 31) return 0;
    return orig_ptrace(request, pid, addr, data);
}

// ─── Hook: sysctl → filter debug process names ────────────────────────────────
// ACE uses sysctl(KERN_PROC) to walk process list looking for debuggers/tools.
static int hook_sysctl(int *name, u_int namelen, void *oldp,
                        size_t *oldlenp, void *newp, size_t newlen) {
    int ret = orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    if (!ShieldState.processHideEnabled) return ret;
    // KERN_PROC_ALL or KERN_PROC_PID scan — zero the kp_proc.p_flag P_TRACED bit
    if (ret == 0 && namelen >= 3 &&
        name[0] == CTL_KERN && name[1] == KERN_PROC) {
        if (oldp && oldlenp) {
            struct kinfo_proc *procs = (struct kinfo_proc *)oldp;
            size_t count = *oldlenp / sizeof(struct kinfo_proc);
            for (size_t i = 0; i < count; i++) {
                // Clear P_TRACED (0x800) so we don't appear traced
                procs[i].kp_proc.p_flag &= ~0x800;
            }
        }
    }
    return ret;
}

// ─── Hook: stat / lstat / access → hide JB paths ────────────────────────────
static int hook_stat(const char *path, struct stat *buf) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) {
        errno = ENOENT;
        return -1;
    }
    return orig_stat(path, buf);
}

static int hook_lstat(const char *path, struct stat *buf) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) {
        errno = ENOENT;
        return -1;
    }
    return orig_lstat(path, buf);
}

static int hook_access(const char *path, int amode) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) {
        errno = ENOENT;
        return -1;
    }
    return orig_access(path, amode);
}

// ─── Hook: getaddrinfo → NXDOMAIN for AC beacons ────────────────────────────
// Secondary telemetry beacons (not main game socket) get blackholed.
static int hook_getaddrinfo(const char *hostname, const char *servname,
                             const struct addrinfo *hints, struct addrinfo **res) {
    if (host_is_blocked(hostname)) {
        return EAI_NONAME; // NXDOMAIN
    }
    return orig_getaddrinfo(hostname, servname, hints, res);
}

// ─── NSURLSession swizzle — block AC HTTP beacons ────────────────────────────
// Swizzle at ObjC level for HTTP calls that bypass getaddrinfo (e.g. cached IPs).
static void swizzle_nsurlsession(void) {
    // Implemented via method_exchangeImplementations in ShieldNSURLSwizzle.m
    extern void ShieldInstallURLSessionSwizzle(void);
    ShieldInstallURLSessionSwizzle();
}

// ─── fishhook rebind ──────────────────────────────────────────────────────────
static void install_hooks(void) {
    struct rebinding bindings[] = {
        {"ptrace",      (void *)hook_ptrace,      (void **)&orig_ptrace},
        {"sysctl",      (void *)hook_sysctl,       (void **)&orig_sysctl},
        {"stat",        (void *)hook_stat,         (void **)&orig_stat},
        {"lstat",       (void *)hook_lstat,        (void **)&orig_lstat},
        {"access",      (void *)hook_access,       (void **)&orig_access},
        {"getaddrinfo", (void *)hook_getaddrinfo,  (void **)&orig_getaddrinfo},
    };
    rebind_symbols(bindings, sizeof(bindings) / sizeof(bindings[0]));
}

// ─── Memory pressure relief — periodic RAM flush ─────────────────────────────
// ACE fingerprints memory anomalies; keeping heap clean reduces signal.
static void start_ram_relief(void) {
    dispatch_source_t timer = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0));
    dispatch_source_set_timer(timer,
        dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC),
        15 * NSEC_PER_SEC, 2 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{
        if (ShieldState.ramCleanEnabled) {
            malloc_zone_pressure_relief(NULL, 0);
        }
    });
    dispatch_resume(timer);
}

// ─── Constructor — fires before main(), before ACE init ──────────────────────
__attribute__((constructor))
static void ShieldInit(void) {
    // Load persisted toggle state
    ShieldStateLoad();

    // Install PLT hooks (fishhook — no .text modification)
    install_hooks();

    // NSURLSession swizzle
    swizzle_nsurlsession();

    // RAM relief timer
    start_ram_relief();

    // Show floating UI after app finishes launching
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        ShieldUIShow();
    });
}
