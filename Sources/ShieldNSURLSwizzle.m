// ShieldNSURLSwizzle.m
// Method-swizzle NSURLSession to filter HTTP requests to AC beacon URLs.
// Covers cases where ACE caches IP and skips DNS entirely.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "ShieldState.h"

static const char *kACURLPatterns[] = {
    "log.ff.garena.com",
    "safety.ff.garena.com",
    "anticheat.garena.com",
    "ace.garena.com",
    "sdkssl.garena.com",
    "sdklog.garena.com",
    "dlog.garena.com",
    "anticheatexpert.com",
    NULL
};

static BOOL url_is_ac(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (!host) return NO;
    for (int i = 0; kACURLPatterns[i] != NULL; i++) {
        if ([host hasSuffix:@(kACURLPatterns[i])]) return YES;
    }
    return NO;
}

// Swizzle -[NSURLSession dataTaskWithRequest:completionHandler:]
typedef NSURLSessionDataTask *(*DataTaskIMP)(id, SEL, NSURLRequest *, void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskIMP orig_dataTaskWithRequest = NULL;

static NSURLSessionDataTask *hooked_dataTaskWithRequest(
    id self, SEL _cmd, NSURLRequest *req,
    void(^completion)(NSData*, NSURLResponse*, NSError*)) {

    if (ShieldState.urlSessionBlockEnabled && url_is_ac(req.URL)) {
        // Return empty success — game network stays alive
        if (completion) {
            dispatch_async(dispatch_get_global_queue(0, 0), ^{
                completion(nil, nil, nil);
            });
        }
        // Return a dummy task (never resumed)
        return orig_dataTaskWithRequest(self, _cmd,
            [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]],
            nil);
    }
    return orig_dataTaskWithRequest(self, _cmd, req, completion);
}

void ShieldInstallURLSessionSwizzle(void) {
    Class cls = NSClassFromString(@"__NSCFURLSessionConfiguration");
    if (!cls) cls = NSClassFromString(@"NSURLSessionConfiguration");
    // Swizzle on NSURLSession itself
    Method m = class_getInstanceMethod([NSURLSession class],
        @selector(dataTaskWithRequest:completionHandler:));
    if (!m) return;
    orig_dataTaskWithRequest = (DataTaskIMP)method_getImplementation(m);
    method_setImplementation(m, (IMP)hooked_dataTaskWithRequest);
}
