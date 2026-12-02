// ShieldState.m
#import "ShieldState.h"

ShieldStateType ShieldState = {
    .dnsBlockEnabled        = YES,
    .antiDebugEnabled       = YES,
    .jbHideEnabled          = YES,
    .processHideEnabled     = YES,
    .ramCleanEnabled        = YES,
    .urlSessionBlockEnabled = YES,
};

static NSString *const kStateKey = @"com.shield.ffvn.state";

void ShieldStateSetDefault(void) {
    ShieldState.dnsBlockEnabled        = YES;
    ShieldState.antiDebugEnabled       = YES;
    ShieldState.jbHideEnabled          = YES;
    ShieldState.processHideEnabled     = YES;
    ShieldState.ramCleanEnabled        = YES;
    ShieldState.urlSessionBlockEnabled = YES;
}

void ShieldStateLoad(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSDictionary *saved = [d objectForKey:kStateKey];
    if (!saved) { ShieldStateSetDefault(); return; }
    ShieldState.dnsBlockEnabled        = [saved[@"dns"]     boolValue];
    ShieldState.antiDebugEnabled       = [saved[@"antidebug"] boolValue];
    ShieldState.jbHideEnabled          = [saved[@"jbhide"]  boolValue];
    ShieldState.processHideEnabled     = [saved[@"prochide"] boolValue];
    ShieldState.ramCleanEnabled        = [saved[@"ram"]     boolValue];
    ShieldState.urlSessionBlockEnabled = [saved[@"urlsess"] boolValue];
}

void ShieldStateSave(void) {
    NSDictionary *d = @{
        @"dns":      @(ShieldState.dnsBlockEnabled),
        @"antidebug":@(ShieldState.antiDebugEnabled),
        @"jbhide":   @(ShieldState.jbHideEnabled),
        @"prochide": @(ShieldState.processHideEnabled),
        @"ram":      @(ShieldState.ramCleanEnabled),
        @"urlsess":  @(ShieldState.urlSessionBlockEnabled),
    };
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kStateKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
