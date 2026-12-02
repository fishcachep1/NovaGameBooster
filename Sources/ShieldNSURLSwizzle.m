// ShieldNSURLSwizzle.m
// NSURLSession swizzle — intercept AC HTTP beacon calls
// Trả fake 200 JSON thay vì drop để tránh server-side anomaly

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "ShieldState.h"

static const char *kACPatterns[] = {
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
    "anticheatexpert.com",
    NULL
};

// Garena beacon response format — {"code":0,"msg":"ok"}
static NSData *FakeBody(void) {
    static NSData *body = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        body = [@"{\"code\":0,\"msg\":\"ok\",\"data\":{}}" dataUsingEncoding:NSUTF8StringEncoding];
    });
    return body;
}

static BOOL url_is_ac(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (!host) return NO;
    for (int i = 0; kACPatterns[i]; i++)
        if ([host hasSuffix:@(kACPatterns[i])]) return YES;
    return NO;
}

static NSHTTPURLResponse *FakeResponse(NSURL *url) {
    return [[NSHTTPURLResponse alloc]
        initWithURL:url
         statusCode:200
        HTTPVersion:@"HTTP/1.1"
       headerFields:@{
           @"Content-Type":   @"application/json; charset=utf-8",
           @"Content-Length": @(FakeBody().length).stringValue,
           @"Server":         @"nginx",
           @"X-Garena-Trace": @"0",
           @"Connection":     @"keep-alive",
       }];
}

// ─── dataTaskWithRequest:completionHandler: ───────────────────────────────────
typedef NSURLSessionDataTask *(*DataTaskIMP)(id, SEL, NSURLRequest*, void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskIMP orig_dataTask = NULL;

static NSURLSessionDataTask *hooked_dataTask(
    id self, SEL _cmd, NSURLRequest *req,
    void(^cb)(NSData*, NSURLResponse*, NSError*)) {

    if (ShieldState.urlSessionBlockEnabled && url_is_ac(req.URL)) {
        if (cb) {
            NSData *body = FakeBody();
            NSHTTPURLResponse *resp = FakeResponse(req.URL);
            dispatch_async(dispatch_get_global_queue(0,0), ^{ cb(body, resp, nil); });
        }
        NSURLRequest *blank = [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]];
        return orig_dataTask(self, _cmd, blank, nil);
    }
    return orig_dataTask(self, _cmd, req, cb);
}

// ─── uploadTaskWithRequest:fromData:completionHandler: ───────────────────────
typedef NSURLSessionUploadTask *(*UploadDataIMP)(id, SEL, NSURLRequest*, NSData*, void(^)(NSData*, NSURLResponse*, NSError*));
static UploadDataIMP orig_uploadData = NULL;

static NSURLSessionUploadTask *hooked_uploadData(
    id self, SEL _cmd, NSURLRequest *req, NSData *data,
    void(^cb)(NSData*, NSURLResponse*, NSError*)) {

    if (ShieldState.urlSessionBlockEnabled && url_is_ac(req.URL)) {
        if (cb) {
            NSData *body = FakeBody();
            NSHTTPURLResponse *resp = FakeResponse(req.URL);
            dispatch_async(dispatch_get_global_queue(0,0), ^{ cb(body, resp, nil); });
        }
        NSURLRequest *blank = [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]];
        return orig_uploadData(self, _cmd, blank, [NSData data], nil);
    }
    return orig_uploadData(self, _cmd, req, data, cb);
}

// ─── uploadTaskWithRequest:fromFile:completionHandler: ───────────────────────
typedef NSURLSessionUploadTask *(*UploadFileIMP)(id, SEL, NSURLRequest*, NSURL*, void(^)(NSData*, NSURLResponse*, NSError*));
static UploadFileIMP orig_uploadFile = NULL;

static NSURLSessionUploadTask *hooked_uploadFile(
    id self, SEL _cmd, NSURLRequest *req, NSURL *fileURL,
    void(^cb)(NSData*, NSURLResponse*, NSError*)) {

    if (ShieldState.urlSessionBlockEnabled && url_is_ac(req.URL)) {
        if (cb) {
            NSData *body = FakeBody();
            NSHTTPURLResponse *resp = FakeResponse(req.URL);
            dispatch_async(dispatch_get_global_queue(0,0), ^{ cb(body, resp, nil); });
        }
        NSURLRequest *blank = [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]];
        return orig_uploadFile(self, _cmd, blank, fileURL, nil);
    }
    return orig_uploadFile(self, _cmd, req, fileURL, cb);
}

void ShieldInstallURLSessionSwizzle(void) {
    Class cls = [NSURLSession class];

    void (^swizzle)(SEL, IMP, IMP*) = ^(SEL sel, IMP newIMP, IMP *orig) {
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) return;
        *orig = method_getImplementation(m);
        method_setImplementation(m, newIMP);
    };

    swizzle(@selector(dataTaskWithRequest:completionHandler:),
            (IMP)hooked_dataTask, (IMP*)&orig_dataTask);

    swizzle(@selector(uploadTaskWithRequest:fromData:completionHandler:),
            (IMP)hooked_uploadData, (IMP*)&orig_uploadData);

    swizzle(@selector(uploadTaskWithRequest:fromFile:completionHandler:),
            (IMP)hooked_uploadFile, (IMP*)&orig_uploadFile);
}
