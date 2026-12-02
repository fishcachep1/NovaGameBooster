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

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
#include <mach/thread_policy.h>
#include <mach/thread_act.h>
#include <pthread.h>
#include <malloc/malloc.h>
#include <sys/sysctl.h>
#import "ShieldState.h"

// ─────────────────────────────────────────────────────────────────────────────
// Thermal state tracking
// ─────────────────────────────────────────────────────────────────────────────
static NSProcessInfoThermalState gThermalState = NSProcessInfoThermalStateNominal;
static dispatch_source_t gThermalTimer = nil;
static dispatch_source_t gRamTimer = nil;
static id gThermalObserver = nil;

// ─────────────────────────────────────────────────────────────────────────────
// CPU P-core affinity
// A12 Bionic: 2 P-cores (Vortex) + 4 E-cores (Tempest)
// Game render thread → pin lên P-core để tránh scheduler đẩy xuống E-core
// ─────────────────────────────────────────────────────────────────────────────
static void pin_thread_to_pcores(pthread_t thread) {
    // thread_affinity_policy trên iOS arm64 không expose cluster selection
    // Nhưng có thể dùng QoS hint để scheduler ưu tiên P-core
    // QOS_CLASS_USER_INTERACTIVE → highest QoS → scheduler maps to P-core
    pthread_set_qos_class_np(thread, QOS_CLASS_USER_INTERACTIVE, 0);

    // Extended policy: set timeshare = false → real-time-like scheduling
    // Giúp render thread không bị preempt bởi background task
    thread_extended_policy_data_t policy;
    policy.timeshare = FALSE;
    thread_port_t mach_thread = pthread_mach_thread_np(thread);
    thread_policy_set(mach_thread,
                      THREAD_EXTENDED_POLICY,
                      (thread_policy_t)&policy,
                      THREAD_EXTENDED_POLICY_COUNT);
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
        // Trigger ObjC runtime compact
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Thermal adaptive response
// NSProcessInfoThermalStateCritical → Garena hay bị drop frame mạnh
// Hook vào thermal notification để điều chỉnh cleanup frequency
// ─────────────────────────────────────────────────────────────────────────────
static void update_ram_timer_interval(void) {
    if (!gRamTimer) return;

    uint64_t interval_ns;
    switch (gThermalState) {
        case NSProcessInfoThermalStateCritical:
            interval_ns = 8  * NSEC_PER_SEC; // nóng → clean nhanh hơn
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

    // Seed trạng thái ban đầu
    gThermalState = [NSProcessInfo processInfo].thermalState;
}

// ─────────────────────────────────────────────────────────────────────────────
// Adaptive RAM relief timer — interval thay đổi theo nhiệt độ
// ─────────────────────────────────────────────────────────────────────────────
static void setup_ram_timer(void) {
    gRamTimer = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0));

    dispatch_source_set_event_handler(gRamTimer, ^{
        flush_heap();
    });

    // Interval ban đầu — sẽ được điều chỉnh theo thermal state
    dispatch_source_set_timer(gRamTimer,
        dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC),
        15 * NSEC_PER_SEC,
        1 * NSEC_PER_SEC);

    dispatch_resume(gRamTimer);
}

// ─────────────────────────────────────────────────────────────────────────────
// Background task keepalive
// iOS suspend process khi game vào background → reconnect lag khi quay lại
// Giữ background task token để có thêm ~30s trước khi iOS suspend
// ─────────────────────────────────────────────────────────────────────────────
static UIBackgroundTaskIdentifier gBGTask = UIBackgroundTaskInvalid;

static void setup_background_keepalive(void) {
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        if (gBGTask != UIBackgroundTaskInvalid) return;

        UIApplication *app = [UIApplication sharedApplication];
        gBGTask = [app beginBackgroundTaskWithName:@"ShieldKeepalive"
                                 expirationHandler:^{
            [app endBackgroundTask:gBGTask];
            gBGTask = UIBackgroundTaskInvalid;
        }];
    }];

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillEnterForegroundNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        if (gBGTask != UIBackgroundTaskInvalid) {
            [[UIApplication sharedApplication] endBackgroundTask:gBGTask];
            gBGTask = UIBackgroundTaskInvalid;
        }
        // Flush heap khi quay lại foreground — dọn những gì iOS cached
        dispatch_async(
            dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0),
            ^{ flush_heap(); });
    }];
}

// ─────────────────────────────────────────────────────────────────────────────
// Network socket buffer optimization
// Tăng SO_SNDBUF / SO_RCVBUF cho game socket → giảm packet loss
// Free Fire dùng UDP cho gameplay → buffer nhỏ gây lag spike
// ─────────────────────────────────────────────────────────────────────────────
#include <sys/socket.h>

static int (*orig_socket)(int, int, int) = NULL;

static int hook_socket(int domain, int type, int protocol) {
    int fd = orig_socket(domain, type, protocol);
    if (fd < 0) return fd;

    // Chỉ optimize UDP socket (game traffic)
    if (type == SOCK_DGRAM) {
        int rcvbuf = 256 * 1024; // 256KB receive buffer
        int sndbuf = 128 * 1024; // 128KB send buffer
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &rcvbuf, sizeof(rcvbuf));
        setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));

        // Disable Nagle algorithm — không cần với UDP nhưng để sẵn
        // TCP game socket cũng benefit từ TCP_NODELAY
    } else if (type == SOCK_STREAM) {
        int nodelay = 1;
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &nodelay, sizeof(nodelay));

        int rcvbuf = 128 * 1024;
        int sndbuf = 64  * 1024;
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &rcvbuf, sizeof(rcvbuf));
        setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &sndbuf, sizeof(sndbuf));
    }

    return fd;
}

// ─────────────────────────────────────────────────────────────────────────────
// Main perf init — gọi từ ShieldMain constructor
// ─────────────────────────────────────────────────────────────────────────────
extern void rebind_symbols(struct rebinding[], size_t);
struct rebinding; // forward declare đủ để compiler không complain

#include "fishhook.h"

void ShieldPerfInit(void) {
    // 1. Pin main thread lên P-core ngay từ đầu
    pin_thread_to_pcores(pthread_self());

    // 2. Flush heap một lần trước khi game init assets
    flush_heap();

    // 3. Setup adaptive RAM timer (thay thế timer đơn giản trong ShieldMain)
    setup_ram_timer();

    // 4. Thermal monitor
    setup_thermal_monitor();

    // 5. Background keepalive
    setup_background_keepalive();

    // 6. Socket optimization hook
    struct rebinding sock_rb[] = {
        {"socket", hook_socket, (void**)&orig_socket},
    };
    rebind_symbols(sock_rb, 1);
}
