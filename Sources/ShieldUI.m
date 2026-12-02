// ShieldUI.m
// Floating glass panel — iOS 18, iPhone XS (375pt wide)
// Trigger: 3-finger triple-tap
// 8 toggles với màu trạng thái, drag, persist

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import "ShieldState.h"
#import "ShieldUI.h"

void ShieldUIShow(void);
void ShieldUIHide(void);
void ShieldUIToggle(void);

// ─────────────────────────────────────────────────────────────────────────────
// Màu hệ thống
// ─────────────────────────────────────────────────────────────────────────────
#define kColorGreen   [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0]
#define kColorRed     [UIColor colorWithRed:0.90 green:0.26 blue:0.21 alpha:1.0]
#define kColorOrange  [UIColor colorWithRed:1.00 green:0.62 blue:0.04 alpha:1.0]
#define kColorText    [UIColor whiteColor]
#define kColorSub     [UIColor colorWithWhite:1.0 alpha:0.45]
#define kColorBorder  [UIColor colorWithWhite:1.0 alpha:0.12]
#define kColorRowBG   [UIColor colorWithWhite:1.0 alpha:0.05]

// ─────────────────────────────────────────────────────────────────────────────
// Row config
// ─────────────────────────────────────────────────────────────────────────────
@interface ShieldRowConfig : NSObject
@property NSString *title;
@property NSString *subtitle;
@property NSString *badge; // "BEST" / "SAFE" / ""
@property BOOL (^getter)(void);
@property void (^setter)(BOOL);
@end
@implementation ShieldRowConfig @end

// ─────────────────────────────────────────────────────────────────────────────
// ShieldToggleRow
// ─────────────────────────────────────────────────────────────────────────────
@interface ShieldToggleRow : UIView
- (instancetype)initWithConfig:(ShieldRowConfig *)cfg;
- (void)refresh;
@end

@implementation ShieldToggleRow {
    UILabel  *_titleLabel;
    UILabel  *_subtitleLabel;
    UILabel  *_badgeLabel;
    UIView   *_dot;
    UISwitch *_toggle;
    ShieldRowConfig *_cfg;
}

- (instancetype)initWithConfig:(ShieldRowConfig *)cfg {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _cfg = cfg;

    self.backgroundColor = kColorRowBG;
    self.layer.cornerRadius = 10;
    self.clipsToBounds = YES;

    // Dot
    _dot = [[UIView alloc] initWithFrame:CGRectMake(14, 20, 7, 7)];
    _dot.layer.cornerRadius = 3.5;
    [self addSubview:_dot];

    // Title
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = cfg.title;
    _titleLabel.textColor = kColorText;
    _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_titleLabel];

    // Subtitle
    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.text = cfg.subtitle;
    _subtitleLabel.textColor = kColorSub;
    _subtitleLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
    _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_subtitleLabel];

    // Badge
    if (cfg.badge.length > 0) {
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.text = cfg.badge;
        _badgeLabel.font = [UIFont systemFontOfSize:8 weight:UIFontWeightBold];
        _badgeLabel.textColor = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0];
        _badgeLabel.layer.cornerRadius = 3;
        _badgeLabel.layer.borderWidth = 0.5;
        _badgeLabel.layer.borderColor = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:0.6].CGColor;
        _badgeLabel.clipsToBounds = YES;
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_badgeLabel];
    }

    // Toggle
    _toggle = [[UISwitch alloc] init];
    _toggle.onTintColor = kColorGreen;
    _toggle.transform = CGAffineTransformMakeScale(0.72, 0.72);
    _toggle.translatesAutoresizingMaskIntoConstraints = NO;
    [_toggle addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_toggle];

    NSMutableArray *constraints = [NSMutableArray array];
    [constraints addObjectsFromArray:@[
        [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:30],
        [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:9],

        [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_subtitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:1],

        [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
        [_toggle.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

        [self.heightAnchor constraintEqualToConstant:48],
    ]];

    if (_badgeLabel) {
        [constraints addObjectsFromArray:@[
            [_badgeLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor constant:5],
            [_badgeLabel.centerYAnchor constraintEqualToAnchor:_titleLabel.centerYAnchor],
            [_badgeLabel.widthAnchor constraintGreaterThanOrEqualToConstant:28],
            [_badgeLabel.heightAnchor constraintEqualToConstant:13],
        ]];
    }

    [NSLayoutConstraint activateConstraints:constraints];
    [self refresh];
    return self;
}

- (void)refresh {
    BOOL on = _cfg.getter();
    _toggle.on = on;
    _dot.backgroundColor = on ? kColorGreen : kColorRed;
}

- (void)toggled:(UISwitch *)sw {
    _cfg.setter(sw.on);
    ShieldStateSave();
    [self refresh];
}
@end

// ─────────────────────────────────────────────────────────────────────────────
// ShieldPanel
// ─────────────────────────────────────────────────────────────────────────────
@interface ShieldPanel : UIView
- (void)refresh;
@end

@implementation ShieldPanel {
    NSMutableArray<ShieldToggleRow *> *_rows;
    UILabel *_statusBar;
    UILabel *_versionLabel;
}

- (NSArray<ShieldRowConfig *> *)buildConfig {
    NSMutableArray *arr = [NSMutableArray array];

    void (^add)(NSString*, NSString*, NSString*, BOOL(^)(void), void(^)(BOOL)) =
    ^(NSString *t, NSString *s, NSString *badge, BOOL(^g)(void), void(^set)(BOOL)) {
        ShieldRowConfig *c = [ShieldRowConfig new];
        c.title    = t;
        c.subtitle = s;
        c.badge    = badge;
        c.getter   = g;
        c.setter   = set;
        [arr addObject:c];
    };

    add(@"Beacon Relay",    @"Fake 200 JSON — no server anomaly",  @"BEST",
        ^{ return ShieldState.beaconRelayEnabled; },
        ^(BOOL v){ ShieldState.beaconRelayEnabled = v; });

    add(@"Dyld Spoof",      @"Ẩn framework lạ khỏi image list",   @"BEST",
        ^{ return ShieldState.dyldSpoofEnabled; },
        ^(BOOL v){ ShieldState.dyldSpoofEnabled = v; });

    add(@"DNS Block",       @"Chặn ACE telemetry beacon host",     @"",
        ^{ return ShieldState.dnsBlockEnabled; },
        ^(BOOL v){ ShieldState.dnsBlockEnabled = v; });

    add(@"URL Session",     @"Intercept HTTP upload payload",      @"",
        ^{ return ShieldState.urlSessionBlockEnabled; },
        ^(BOOL v){ ShieldState.urlSessionBlockEnabled = v; });

    add(@"Anti-Debug",      @"Noop ptrace PT_DENY_ATTACH",         @"SAFE",
        ^{ return ShieldState.antiDebugEnabled; },
        ^(BOOL v){ ShieldState.antiDebugEnabled = v; });

    add(@"JB Path Hide",    @"stat/fopen → ENOENT cho JB paths",   @"SAFE",
        ^{ return ShieldState.jbHideEnabled; },
        ^(BOOL v){ ShieldState.jbHideEnabled = v; });

    add(@"Process Clean",   @"Strip P_TRACED khỏi proc list",      @"",
        ^{ return ShieldState.processHideEnabled; },
        ^(BOOL v){ ShieldState.processHideEnabled = v; });

    add(@"RAM Clean",       @"Heap pressure relief mỗi 15 giây",   @"",
        ^{ return ShieldState.ramCleanEnabled; },
        ^(BOOL v){ ShieldState.ramCleanEnabled = v; });

    return arr;
}

- (instancetype)init {
    self = [super initWithFrame:CGRectMake(16, 90, 300, 100)];
    if (!self) return nil;

    // Glass blur background
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
    blurView.frame = self.bounds;
    blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    blurView.layer.cornerRadius = 20;
    blurView.clipsToBounds = YES;
    [self addSubview:blurView];

    // Border
    self.layer.cornerRadius = 20;
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = kColorBorder.CGColor;

    // Shadow
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.4;
    self.layer.shadowRadius = 12;
    self.layer.shadowOffset = CGSizeMake(0, 4);

    // Header
    UILabel *header = [[UILabel alloc] initWithFrame:CGRectMake(16, 15, 220, 18)];
    NSMutableAttributedString *hs = [[NSMutableAttributedString alloc] initWithString:@"FFVN SHIELD"];
    [hs addAttribute:NSKernAttributeName value:@2.5 range:NSMakeRange(0, hs.length)];
    [hs addAttribute:NSForegroundColorAttributeName value:kColorGreen range:NSMakeRange(0, hs.length)];
    [hs addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:12 weight:UIFontWeightBold]
               range:NSMakeRange(0, hs.length)];
    header.attributedText = hs;
    [self addSubview:header];

    // Subtitle
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, 33, 220, 13)];
    sub.text = @"iOS 18 · A12 · Anti-Detection v2";
    sub.textColor = [UIColor colorWithWhite:1.0 alpha:0.30];
    sub.font = [UIFont systemFontOfSize:9 weight:UIFontWeightRegular];
    [self addSubview:sub];

    // Live indicator dot
    UIView *liveDot = [[UIView alloc] initWithFrame:CGRectMake(16, 48, 5, 5)];
    liveDot.backgroundColor = kColorGreen;
    liveDot.layer.cornerRadius = 2.5;
    [self addSubview:liveDot];

    UILabel *liveLabel = [[UILabel alloc] initWithFrame:CGRectMake(25, 44, 80, 13)];
    liveLabel.text = @"ACTIVE";
    liveLabel.textColor = kColorGreen;
    liveLabel.font = [UIFont systemFontOfSize:8 weight:UIFontWeightBold];
    [self addSubview:liveLabel];

    // Close button
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(265, 12, 24, 24);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.45] forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:12];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:close];

    // Divider
    UIView *div = [[UIView alloc] initWithFrame:CGRectMake(16, 60, 268, 0.5)];
    div.backgroundColor = kColorBorder;
    [self addSubview:div];

    // Build rows
    _rows = [NSMutableArray array];
    NSArray<ShieldRowConfig *> *configs = [self buildConfig];
    CGFloat y = 68;
    for (ShieldRowConfig *cfg in configs) {
        ShieldToggleRow *row = [[ShieldToggleRow alloc] initWithConfig:cfg];
        row.frame = CGRectMake(10, y, 280, 48);
        [self addSubview:row];
        [_rows addObject:row];
        y += 51;
    }

    // Status bar
    _statusBar = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 4, 268, 13)];
    _statusBar.textColor = [UIColor colorWithWhite:1.0 alpha:0.28];
    _statusBar.font = [UIFont systemFontOfSize:9];
    _statusBar.textAlignment = NSTextAlignmentCenter;
    [self updateStatusBar];
    [self addSubview:_statusBar];

    // Hint
    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 19, 268, 11)];
    hint.text = @"3-finger triple-tap để ẩn";
    hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    hint.font = [UIFont systemFontOfSize:8];
    hint.textAlignment = NSTextAlignmentCenter;
    [self addSubview:hint];

    // Final frame height
    self.frame = CGRectMake(16, 90, 300, y + 34);

    // Drag gesture
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePan:)];
    [self addGestureRecognizer:pan];

    return self;
}

- (void)updateStatusBar {
    int active = 0;
    if (ShieldState.beaconRelayEnabled)     active++;
    if (ShieldState.dnsBlockEnabled)        active++;
    if (ShieldState.urlSessionBlockEnabled) active++;
    if (ShieldState.antiDebugEnabled)       active++;
    if (ShieldState.jbHideEnabled)          active++;
    if (ShieldState.processHideEnabled)     active++;
    if (ShieldState.dyldSpoofEnabled)       active++;
    if (ShieldState.ramCleanEnabled)        active++;

    UIColor *color = active >= 6 ? kColorGreen
                   : active >= 3 ? kColorOrange
                                 : kColorRed;
    _statusBar.textColor = color;
    _statusBar.text = [NSString stringWithFormat:@"%d/8 lớp bảo vệ đang hoạt động", active];
}

- (void)refresh {
    for (ShieldToggleRow *r in _rows) [r refresh];
    [self updateStatusBar];
}

- (void)closeTapped { ShieldUIHide(); }

- (void)handlePan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint center = CGPointMake(self.center.x + t.x, self.center.y + t.y);

    // Clamp trong màn hình
    CGSize screen = self.superview.bounds.size;
    CGFloat hw = self.bounds.size.width / 2.0;
    CGFloat hh = self.bounds.size.height / 2.0;
    center.x = MAX(hw + 8, MIN(screen.width  - hw - 8, center.x));
    center.y = MAX(hh + 8, MIN(screen.height - hh - 8, center.y));

    self.center = center;
    [g setTranslation:CGPointZero inView:self.superview];
}
@end

// ─────────────────────────────────────────────────────────────────────────────
// Tap trigger target
// ─────────────────────────────────────────────────────────────────────────────
@interface ShieldTapTarget : NSObject
- (void)handleTap;
@end
@implementation ShieldTapTarget
- (void)handleTap { ShieldUIToggle(); }
@end

// ─────────────────────────────────────────────────────────────────────────────
// Singleton state
// ─────────────────────────────────────────────────────────────────────────────
static ShieldPanel      *gPanel     = nil;
static UIWindow         *gWindow    = nil;
static ShieldTapTarget  *gTapTarget = nil;
static BOOL              gVisible   = NO;

// ─────────────────────────────────────────────────────────────────────────────
// Public API
// ─────────────────────────────────────────────────────────────────────────────
void ShieldUIShow(void) {
    if (gVisible) { [gPanel refresh]; return; }

    if (!gWindow) {
        // iOS 13+ scene API
        UIWindowScene *scene = nil;
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]] &&
                s.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)s;
                break;
            }
        }
        if (!scene) return;

        gWindow = [[UIWindow alloc] initWithWindowScene:scene];
        gWindow.windowLevel = UIWindowLevelAlert + 200;
        gWindow.backgroundColor = [UIColor clearColor];
        gWindow.hidden = NO;

        UIViewController *vc = [[UIViewController alloc] init];
        vc.view.backgroundColor = [UIColor clearColor];
        gWindow.rootViewController = vc;

        gPanel = [[ShieldPanel alloc] init];
        [vc.view addSubview:gPanel];

        // 3-finger triple-tap gesture
        gTapTarget = [[ShieldTapTarget alloc] init];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:gTapTarget action:@selector(handleTap)];
        tap.numberOfTapsRequired    = 3;
        tap.numberOfTouchesRequired = 3;
        [vc.view addGestureRecognizer:tap];
    }

    [gPanel refresh];
    gPanel.alpha = 0;
    gPanel.transform = CGAffineTransformMakeScale(0.92, 0.92);
    gPanel.hidden = NO;

    [UIView animateWithDuration:0.20
                          delay:0
         usingSpringWithDamping:0.75
          initialSpringVelocity:0.5
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        gPanel.alpha = 1;
        gPanel.transform = CGAffineTransformIdentity;
    } completion:nil];

    gVisible = YES;
}

void ShieldUIHide(void) {
    if (!gVisible) return;
    [UIView animateWithDuration:0.16
                     animations:^{
        gPanel.alpha = 0;
        gPanel.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL done) {
        gPanel.hidden = YES;
        gPanel.transform = CGAffineTransformIdentity;
        gVisible = NO;
    }];
}

void ShieldUIToggle(void) {
    gVisible ? ShieldUIHide() : ShieldUIShow();
}
