// ShieldState.m
#import "ShieldState.h"

ShieldStateType ShieldState = {
    .beaconRelayEnabled     = YES,
    .dnsBlockEnabled        = YES,
    .urlSessionBlockEnabled = YES,
    .antiDebugEnabled       = YES,
    .jbHideEnabled          = YES,
    .processHideEnabled     = YES,
    .dyldSpoofEnabled       = YES,
    .ramCleanEnabled        = YES,
};

static NSString *const kKey = @"com.shield.ffvn.v2";

void ShieldStateSetDefault(void) {
    ShieldState.beaconRelayEnabled     = YES;
    ShieldState.dnsBlockEnabled        = YES;
    ShieldState.urlSessionBlockEnabled = YES;
    ShieldState.antiDebugEnabled       = YES;
    ShieldState.jbHideEnabled          = YES;
    ShieldState.processHideEnabled     = YES;
    ShieldState.dyldSpoofEnabled       = YES;
    ShieldState.ramCleanEnabled        = YES;
}

void ShieldStateLoad(void) {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] objectForKey:kKey];
    if (!d) { ShieldStateSetDefault(); return; }
    ShieldState.beaconRelayEnabled     = [d[@"relay"]    boolValue];
    ShieldState.dnsBlockEnabled        = [d[@"dns"]      boolValue];
    ShieldState.urlSessionBlockEnabled = [d[@"urlsess"]  boolValue];
    ShieldState.antiDebugEnabled       = [d[@"antidebug"]boolValue];
    ShieldState.jbHideEnabled          = [d[@"jbhide"]   boolValue];
    ShieldState.processHideEnabled     = [d[@"prochide"] boolValue];
    ShieldState.dyldSpoofEnabled       = [d[@"dyld"]     boolValue];
    ShieldState.ramCleanEnabled        = [d[@"ram"]      boolValue];
}

void ShieldStateSave(void) {
    NSDictionary *d = @{
        @"relay":    @(ShieldState.beaconRelayEnabled),
        @"dns":      @(ShieldState.dnsBlockEnabled),
        @"urlsess":  @(ShieldState.urlSessionBlockEnabled),
        @"antidebug":@(ShieldState.antiDebugEnabled),
        @"jbhide":   @(ShieldState.jbHideEnabled),
        @"prochide": @(ShieldState.processHideEnabled),
        @"dyld":     @(ShieldState.dyldSpoofEnabled),
        @"ram":      @(ShieldState.ramCleanEnabled),
    };
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:d forKey:kKey];
    [ud synchronize];
}
