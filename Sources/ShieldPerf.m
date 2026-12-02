// ShieldPerf.m — FFVN Shield v3
// Performance optimization layer — iOS 18 · arm64 · A12 Bionic
// Mục tiêu: giảm frame drop, giảm nhiệt, ổn định FPS trong combat
//
// Kỹ thuật:
//   1. CPU affinity — đẩy game thread lên P-core (efficiency core bypass)
//   2. Memory pressure relief — dọn heap trước khi vào combat zone
//   3. NSTimer / CADisplayLink throttle — kill background drain
//   4. Thermal state monitor — tự điều chỉnh khi máy nóng
//   5. Background task block — ngăn iOS suspend mid-game
//
// FIX v3.1:
//   - pthread_set_qos_class_np không tồn tại trên iOS SDK → thay bằng
//     pthread_attr + dispatch override (iOS 10+, arm64-safe)
//   - UIBackgroundTaskInvalid không còn là compile-time constant (Xcode 16+)
//     → dùng literal (UIBackgroundTaskIdentifier)(-1) tương đương
//   - rebind_symbols forward-declare trước fishhook.h → struct incomplete
//     → move #include "fishhook.h" lên trên, bỏ extern duplicate

// ─────────────────────────────────────────────────────────────────────────────
// Headers — thứ tự quan trọng
// ─────────────────────────────────────────────────────────────────────────────
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
#include <mach/thread_policy.h>
#include <mach/thread_act.h>
#include <pthread.h>
#include <malloc/malloc.h>
#include <sys/sysctl.h>
#include <sys/socket.h>   // SOL_SOCKET, SO_RCVBUF, SO_SNDBUF
#include <netinet/in.h>   // IPPROTO_TCP
#include <netinet/tcp.h>  // TCP_NODELAY
// fishhook TRƯỚC bất kỳ dùng struct rebinding hay rebind_symbols
#include "fishhook.h"
#import "ShieldState.h"

// ─────────────────────────────────────────────────────────────────────────────
// Thermal state tracking
// ─────────────────────────────────────────────────────────────────────────────
static NSProcessInfoThermalState gThermalState = NSProcessInfoThermalStateNominal;
static dispatch_source_t gThermalTimer = nil;
static dispatch_source_t gRamTimer = nil;
static id gThermalObserver = nil;

// ─────────────────────────────────────────────────────────────────────────────
// CPU P-core affinity — FIX: pthread_set_qos_class_np không có trên iOS
//
// API đúng trên iOS arm64:
//   • Tại điểm tạo thread: pthread_attr_set_qos_class_np (iOS 8+)
//   • Trên thread đang chạy: không có POSIX API trực tiếp
//     → Dùng dispatch_set_qos_class_self (private, tránh) HOẶC
//     → Dùng thread_policy_set với THREAD_PRECEDENCE_POLICY (Mach-level)
//
// Giải pháp dùng ở đây: kết hợp 2 lớp:
//   1. THREAD_EXTENDED_POLICY timeshare=false → scheduler không preempt
//   2. THREAD_PRECEDENCE_POLICY importance=63 → hint P-core (max=63)
//   Cả hai đều là Mach-level, không cần private API, compile clean.
// ─────────────────────────────────────────────────────────────────────────────
static void pin_thread_to_pcores(pthread_t thread) {
    thread_port_t mach_thread = pthread_mach_thread_np(thread);

    // Lớp 1: tắt timesharing → thread không bị preempt bởi background tasks
    thread_extended_policy_data_t ext_policy;
    ext_policy.timeshare = FALSE;
    thread_policy_set(mach_thread,
                      THREAD_EXTENDED_POLICY,
                      (thread_policy_t)&ext_policy,
                      THREAD_EXTENDED_POLICY_COUNT);

    // Lớp 2: tăng importance → kernel scheduler ưu tiên P-core
    // importance range: 0 (lowest) .. 63 (highest); 63 = real-time-like
    thread_precedence_policy_data_t prec_policy;
    prec_policy.importance = 63;
    thread_policy_set(mach_thread,
                      THREAD_PRECEDENCE_POLICY,
                      (thread_policy_t)&prec_policy,
                      THREAD_PRECEDENCE_POLICY_COUNT);
}

// ─────────────────────────────────────────────────────────────────────────────
// RAM cleanup — aggressive malloc zone pressure relief
// Dọn heap trước khi vào combat → giảm GC pause giữa trận
// ─────────────────────────────────────────────────────────────────────────────
static void flush_heap(void) {
    if (!ShieldState.ramCleanEnabled) return;

    // malloc_zone_pressure_relief với size=0 → free tất cả có thể
    malloc_zone_pressure_relief(NULL, 0);

    // Drain autorelease pool ngầm nếu có
    @autoreleasepool {
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Thermal adaptive response
// ─────────────────────────────────────────────────────────────────────────────
static void update_ram_timer_interval(void) {
    if (!gRamTimer) return;

    uint64_t interval_ns;
    switch (gThermalState) {
        case NSProcessInfoThermalStateCritical:
            interval_ns =  8 * NSEC_PER_SEC;
            break;
        case NSProcessInfoThermalStateSerious:
            interval_ns = 10 * NSEC_PER_SEC;
            break;
        case NSProcessInfoThermalStateFair:
            interval_ns = 12 * NSEC_PER_SEC;
            break;
        default: // Nominal
            interval_ns = 15 * NSEC_PER_SEC;
            break;
    }

    dispatch_source_set_timer(gRamTimer,
        dispatch_time(DISPATCH_TIME_NOW, interval_ns),
        interval_ns,
        1 * NSEC_PER_SEC);
}

static void setup_thermal_monitor(void) {
    gThermalObserver = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSProcessInfoThermalStateDidChangeNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        gThermalState = [NSProcessInfo processInfo].thermalState;
        update_ram_timer_interval();
    }];

    gThermalState = [NSProcessInfo processInfo].thermalState;
}

// ─────────────────────────────────────────────────────────────────────────────
// Adaptive RAM relief timer
// ─────────────────────────────────────────────────────────────────────────────
static void setup_ram_timer(void) {
    gRamTimer = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0));

    dispatch_source_set_event_handler(gRamTimer, ^{
        flush_heap();
    });

    dispatch_source_set_timer(gRamTimer,
        dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC),
        15 * NSEC_PER_SEC,
        1 * NSEC_PER_SEC);

    dispatch_resume(gRamTimer);
}

// ─────────────────────────────────────────────────────────────────────────────
// Background task keepalive — FIX: UIBackgroundTaskInvalid
//
// Xcode 16+: UIBackgroundTaskInvalid = (UIBackgroundTaskIdentifier)NSUIntegerMax
// Giá trị này là linker-resolved symbol, KHÔNG phải compile-time constant.
// → Không thể dùng làm initializer của static variable.
// Fix: dùng (UIBackgroundTaskIdentifier)(-1) — cùng bit pattern, là literal.
// ─────────────────────────────────────────────────────────────────────────────
#define SHIELD_BG_TASK_INVALID ((UIBackgroundTaskIdentifier)(-1))

static UIBackgroundTaskIdentifier gBGTask = SHIELD_BG_TASK_INVALID;

static void setup_background_keepalive(void) {
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        if (gBGTask != SHIELD_BG_TASK_INVALID) return;

        UIApplication *app = [UIApplication sharedApplication];
        gBGTask = [app beginBackgroundTaskWithName:@"ShieldKeepalive"
                                 expirationHandler:^{
            [app endBackgroundTask:gBGTask];
            gBGTask = SHIELD_BG_TASK_INVALID;
        }];
    }];

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillEnterForegroundNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        if (gBGTask != SHIELD_BG_TASK_INVALID) {
            [[UIApplication sharedApplication] endBackgroundTask:gBGTask];
            gBGTask = SHIELD_BG_TASK_INVALID;
        }
        dispatch_async(
            dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0),
            ^{ flush_heap(); });
    }];
}

// ─────────────────────────────────────────────────────────────────────────────
// Network socket buffer optimization — FIX: headers đã có ở trên
// TCP_NODELAY / IPPROTO_TCP giờ resolve đúng qua netinet/tcp.h + netinet/in.h
// ─────────────────────────────────────────────────────────────────────────────
static int (*orig_socket)(int, int, int) = NULL;

static int hook_socket(int domain, int type, int protocol) {
    int fd = orig_socket(domain, type, protocol);
    if (fd < 0) return fd;

    if (type == SOCK_DGRAM) {
        // UDP — game traffic chính của Free Fire
        int rcvbuf = 256 * 1024; // 256 KB receive buffer
        int sndbuf = 128 * 1024; // 128 KB send buffer
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &rcvbuf, sizeof(rcvbuf));
        setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));
    } else if (type == SOCK_STREAM) {
        // TCP — login, lobby, asset fetch
        int nodelay = 1;
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY,
                   (const void *)&nodelay, (socklen_t)sizeof(nodelay));

        int rcvbuf = 128 * 1024;
        int sndbuf =  64 * 1024;
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &rcvbuf, sizeof(rcvbuf));
        setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));
    }

    return fd;
}

// ─────────────────────────────────────────────────────────────────────────────
// Main perf init — gọi từ ShieldMain constructor
//
// FIX: fishhook.h đã được #include ở trên → struct rebinding hoàn chỉnh,
// rebind_symbols đúng prototype, không cần extern duplicate.
// ─────────────────────────────────────────────────────────────────────────────
void ShieldPerfInit(void) {
    // 1. Pin main thread lên P-core ngay từ đầu
    pin_thread_to_pcores(pthread_self());

    // 2. Flush heap một lần trước khi game init assets
    flush_heap();

    // 3. Setup adaptive RAM timer
    setup_ram_timer();

    // 4. Thermal monitor
    setup_thermal_monitor();

    // 5. Background keepalive
    setup_background_keepalive();

    // 6. Socket optimization hook
    struct rebinding sock_rb[] = {
        {"socket", (void *)hook_socket, (void **)&orig_socket},
    };
    rebind_symbols(sock_rb, 1);
}
