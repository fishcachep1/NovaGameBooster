// ShieldMain.m
// Target: iOS 15–18, arm64, A12 Bionic (iPhone XS)
// Hook layer: fishhook PLT — zero .text modification
// Constructor fires before ACE SDK init

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <errno.h>
#include <netdb.h>
#include <pthread.h>
#include <malloc/malloc.h>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <stdio.h>
#include "fishhook.h"
#include "ShieldState.h"
#include "ShieldUI.h"

// ─────────────────────────────────────────────────────────────────────────────
// Original pointers
// ─────────────────────────────────────────────────────────────────────────────
static int    (*orig_ptrace)(int, pid_t, caddr_t, int)                           = NULL;
static int    (*orig_sysctl)(int*, u_int, void*, size_t*, void*, size_t)         = NULL;
static int    (*orig_stat)(const char*, struct stat*)                             = NULL;
static int    (*orig_lstat)(const char*, struct stat*)                            = NULL;
static int    (*orig_access)(const char*, int)                                    = NULL;
static FILE*  (*orig_fopen)(const char*, const char*)                             = NULL;
static int    (*orig_getaddrinfo)(const char*, const char*,
                                   const struct addrinfo*, struct addrinfo**)     = NULL;

// dyld image list
static uint32_t            (*orig_dyld_image_count)(void)                        = NULL;
static const char*         (*orig_dyld_get_image_name)(uint32_t)                 = NULL;
static const struct mach_header* (*orig_dyld_get_image_header)(uint32_t)         = NULL;
static intptr_t            (*orig_dyld_get_image_vmaddr_slide)(uint32_t)         = NULL;

// vm_region
static kern_return_t (*orig_vm_region_recurse_64)(
    vm_map_t, mach_vm_address_t*, mach_vm_size_t*,
    natural_t*, vm_region_recurse_info_t, mach_msg_type_number_t*)               = NULL;

// ─────────────────────────────────────────────────────────────────────────────
// Block lists
// ─────────────────────────────────────────────────────────────────────────────

// ACE / Garena beacon domains — telemetry, không phải game socket
static const char *kBlockedHosts[] = {
    "log.ff.garena.com",
    "safety.ff.garena.com",
    "anticheat.garena.com",
    "ace.garena.com",
    "ace2.garena.com",
    "shield.garena.com",
    "monitor.garena.com",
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

// JB / tool paths ACE scan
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
    "/var/jb/usr/lib",
    "/var/jb/Library/MobileSubstrate",
    "/var/jb/.installed_dopamine",
    "/var/jb/.installed_unc0ver",
    "/Library/MobileSubstrate/MobileSubstrate.dylib",
    "/usr/lib/TweakInject.dylib",
    "/usr/lib/substitute-inserter.dylib",
    "/usr/lib/frida",
    "/private/var/containers/Bundle/tweaksupport",
    NULL
};

// Dylib names ACE tìm trong image list
// Framework của chúng ta được rename thành MetalPerformanceShadersGraph
// nhưng vẫn ẩn thêm các string này phòng khi scan substring
static const char *kHiddenLibSubstrings[] = {
    "Shield",
    "shield",
    "MobileSubstrate",
    "TweakInject",
    "substitute",
    "frida",
    "cycript",
    NULL
};

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

static BOOL path_is_jb(const char *path) {
    if (!path) return NO;
    for (int i = 0; kJBPaths[i]; i++)
        if (strcmp(path, kJBPaths[i]) == 0) return YES;
    return NO;
}

static BOOL host_is_blocked(const char *host) {
    if (!host) return NO;
    for (int i = 0; kBlockedHosts[i]; i++) {
        if (strcasecmp(host, kBlockedHosts[i]) == 0) return YES;
        size_t hlen = strlen(host), blen = strlen(kBlockedHosts[i]);
        if (hlen > blen + 1 &&
            host[hlen - blen - 1] == '.' &&
            strcasecmp(host + hlen - blen, kBlockedHosts[i]) == 0) return YES;
    }
    return NO;
}

static BOOL image_should_hide(const char *name) {
    if (!name) return NO;
    for (int i = 0; kHiddenLibSubstrings[i]; i++)
        if (strstr(name, kHiddenLibSubstrings[i])) return YES;
    return NO;
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: ptrace — noop PT_DENY_ATTACH (request=31)
// ─────────────────────────────────────────────────────────────────────────────
static int hook_ptrace(int request, pid_t pid, caddr_t addr, int data) {
    if (ShieldState.antiDebugEnabled && request == 31) return 0;
    return orig_ptrace(request, pid, addr, data);
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: sysctl — strip P_TRACED (0x800) từ proc list
// ACE dùng KERN_PROC scan tìm debugger attach
// ─────────────────────────────────────────────────────────────────────────────
static int hook_sysctl(int *name, u_int namelen, void *oldp,
                        size_t *oldlenp, void *newp, size_t newlen) {
    int ret = orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    if (!ShieldState.processHideEnabled || ret != 0) return ret;
    if (namelen >= 3 && name[0] == CTL_KERN && name[1] == KERN_PROC && oldp && oldlenp) {
        struct kinfo_proc *procs = (struct kinfo_proc *)oldp;
        size_t count = *oldlenp / sizeof(struct kinfo_proc);
        for (size_t i = 0; i < count; i++)
            procs[i].kp_proc.p_flag &= ~0x800;
    }
    return ret;
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: stat / lstat / access / fopen — ẩn JB paths
// ─────────────────────────────────────────────────────────────────────────────
static int hook_stat(const char *path, struct stat *buf) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) { errno = ENOENT; return -1; }
    return orig_stat(path, buf);
}
static int hook_lstat(const char *path, struct stat *buf) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) { errno = ENOENT; return -1; }
    return orig_lstat(path, buf);
}
static int hook_access(const char *path, int amode) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) { errno = ENOENT; return -1; }
    return orig_access(path, amode);
}
static FILE* hook_fopen(const char *path, const char *mode) {
    if (ShieldState.jbHideEnabled && path_is_jb(path)) { errno = ENOENT; return NULL; }
    return orig_fopen(path, mode);
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: getaddrinfo — DNS block cho beacon domains
// ─────────────────────────────────────────────────────────────────────────────
static int hook_getaddrinfo(const char *host, const char *serv,
                             const struct addrinfo *hints, struct addrinfo **res) {
    if (ShieldState.dnsBlockEnabled && host_is_blocked(host)) return EAI_NONAME;
    return orig_getaddrinfo(host, serv, hints, res);
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: dyld image list — ẩn injected framework khỏi ACE scan
// Remap index liên tục, bỏ qua hidden images
// ─────────────────────────────────────────────────────────────────────────────
static uint32_t hook_dyld_image_count(void) {
    if (!ShieldState.dyldSpoofEnabled) return orig_dyld_image_count();
    uint32_t total = orig_dyld_image_count(), visible = 0;
    for (uint32_t i = 0; i < total; i++)
        if (!image_should_hide(orig_dyld_get_image_name(i))) visible++;
    return visible;
}

static const char* hook_dyld_get_image_name(uint32_t idx) {
    if (!ShieldState.dyldSpoofEnabled) return orig_dyld_get_image_name(idx);
    uint32_t total = orig_dyld_image_count(), vis = 0;
    for (uint32_t i = 0; i < total; i++) {
        const char *n = orig_dyld_get_image_name(i);
        if (image_should_hide(n)) continue;
        if (vis == idx) return n;
        vis++;
    }
    return NULL;
}

static const struct mach_header* hook_dyld_get_image_header(uint32_t idx) {
    if (!ShieldState.dyldSpoofEnabled) return orig_dyld_get_image_header(idx);
    uint32_t total = orig_dyld_image_count(), vis = 0;
    for (uint32_t i = 0; i < total; i++) {
        const char *n = orig_dyld_get_image_name(i);
        if (image_should_hide(n)) continue;
        if (vis == idx) return orig_dyld_get_image_header(i);
        vis++;
    }
    return NULL;
}

static intptr_t hook_dyld_get_image_vmaddr_slide(uint32_t idx) {
    if (!ShieldState.dyldSpoofEnabled) return orig_dyld_get_image_vmaddr_slide(idx);
    uint32_t total = orig_dyld_image_count(), vis = 0;
    for (uint32_t i = 0; i < total; i++) {
        const char *n = orig_dyld_get_image_name(i);
        if (image_should_hide(n)) continue;
        if (vis == idx) return orig_dyld_get_image_vmaddr_slide(i);
        vis++;
    }
    return 0;
}

// ─────────────────────────────────────────────────────────────────────────────
// Hook: vm_region_recurse_64 — mask RWX pages
// ACE dùng vm_region walk tìm injected RWX segment
// ─────────────────────────────────────────────────────────────────────────────
static kern_return_t hook_vm_region_recurse_64(
    vm_map_t task, mach_vm_address_t *addr, mach_vm_size_t *size,
    natural_t *depth, vm_region_recurse_info_t info,
    mach_msg_type_number_t *cnt) {

    kern_return_t ret = orig_vm_region_recurse_64(task, addr, size, depth, info, cnt);
    if (!ShieldState.dyldSpoofEnabled || ret != KERN_SUCCESS || !info) return ret;

    vm_region_submap_info_64_t si = (vm_region_submap_info_64_t)info;
    // Strip write bit từ RWX page — hiện ra là RX (normal code page)
    if ((si->protection & VM_PROT_EXECUTE) && (si->protection & VM_PROT_WRITE)) {
        si->protection     &= ~VM_PROT_WRITE;
        si->max_protection &= ~VM_PROT_WRITE;
    }
    return ret;
}

// ─────────────────────────────────────────────────────────────────────────────
// NSURLSession swizzle — xem ShieldNSURLSwizzle.m
// ─────────────────────────────────────────────────────────────────────────────
extern void ShieldInstallURLSessionSwizzle(void);

// ─────────────────────────────────────────────────────────────────────────────
// Install all hooks
// ─────────────────────────────────────────────────────────────────────────────
static void install_hooks(void) {
    struct rebinding b[] = {
        // Anti-debug
        {"ptrace",                      hook_ptrace,                      (void**)&orig_ptrace},
        // Process hide
        {"sysctl",                      hook_sysctl,                      (void**)&orig_sysctl},
        // JB path hide
        {"stat",                        hook_stat,                        (void**)&orig_stat},
        {"lstat",                       hook_lstat,                       (void**)&orig_lstat},
        {"access",                      hook_access,                      (void**)&orig_access},
        {"fopen",                       hook_fopen,                       (void**)&orig_fopen},
        // DNS
        {"getaddrinfo",                 hook_getaddrinfo,                 (void**)&orig_getaddrinfo},
        // Dyld spoof
        {"_dyld_image_count",           hook_dyld_image_count,           (void**)&orig_dyld_image_count},
        {"_dyld_get_image_name",        hook_dyld_get_image_name,        (void**)&orig_dyld_get_image_name},
        {"_dyld_get_image_header",      hook_dyld_get_image_header,      (void**)&orig_dyld_get_image_header},
        {"_dyld_get_image_vmaddr_slide",hook_dyld_get_image_vmaddr_slide,(void**)&orig_dyld_get_image_vmaddr_slide},
        // vm_region mask
        {"vm_region_recurse_64",        hook_vm_region_recurse_64,       (void**)&orig_vm_region_recurse_64},
    };
    rebind_symbols(b, sizeof(b) / sizeof(b[0]));
}

// ─────────────────────────────────────────────────────────────────────────────
// RAM pressure relief — heap clean mỗi 15 giây
// ─────────────────────────────────────────────────────────────────────────────
static void start_ram_relief(void) {
    dispatch_source_t t = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0));
    dispatch_source_set_timer(t,
        dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC),
        15 * NSEC_PER_SEC, 2 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(t, ^{
        if (ShieldState.ramCleanEnabled)
            malloc_zone_pressure_relief(NULL, 0);
    });
    dispatch_resume(t);
}

// ─────────────────────────────────────────────────────────────────────────────
// Constructor — trước main(), trước ACE init
// ─────────────────────────────────────────────────────────────────────────────
__attribute__((constructor))
static void ShieldInit(void) {
    ShieldStateLoad();
    install_hooks();
    ShieldInstallURLSessionSwizzle();
    start_ram_relief();

    // Hiện panel sau khi app launch xong (1.5s)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        ShieldUIShow();
    });
}
