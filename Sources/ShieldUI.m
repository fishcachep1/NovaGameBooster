// ShieldUI.m
// Floating glass panel over the game.
// Trigger: 3-finger triple-tap anywhere on screen.
// Panel is draggable. Each row has a live toggle + status dot.

#import <UIKit/UIKit.h>
#import "ShieldState.h"
#import "ShieldUI.h"

// ─── Forward declarations (C functions declared before use) ───────────────────
void ShieldUIShow(void);
void ShieldUIHide(void);
void ShieldUIToggle(void);

// ─── Forward declarations (ObjC classes) ─────────────────────────────────────
@interface ShieldToggleRow : UIView
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       getter:(BOOL (^)(void))getter
                       setter:(void (^)(BOOL))setter;
- (void)refresh;
@end

@interface ShieldPanel : UIView
+ (NSNumber *)valueForStateKey:(NSString *)key;
+ (void)setStateKey:(NSString *)key value:(BOOL)val;
- (void)refresh;
@end

// ─── Singleton ────────────────────────────────────────────────────────────────
static ShieldPanel *gPanel = nil;
static UIWindow    *gWindow = nil;
static BOOL         gVisible = NO;

// ─── ShieldToggleRow ──────────────────────────────────────────────────────────
@implementation ShieldToggleRow {
    UILabel     *_titleLabel;
    UILabel     *_subtitleLabel;
    UIView      *_dot;
    UISwitch    *_toggle;
    BOOL (^_getter)(void);
    void (^_setter)(BOOL);
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                       getter:(BOOL (^)(void))getter
                       setter:(void (^)(BOOL))setter {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _getter = getter;
    _setter = setter;

    self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.04];
    self.layer.cornerRadius = 10;
    self.clipsToBounds = YES;

    // Status dot
    _dot = [[UIView alloc] initWithFrame:CGRectMake(14, 14, 8, 8)];
    _dot.layer.cornerRadius = 4;
    [self addSubview:_dot];

    // Title
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = title;
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_titleLabel];

    // Subtitle
    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.text = subtitle;
    _subtitleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.45];
    _subtitleLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
    _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_subtitleLabel];

    // Toggle
    _toggle = [[UISwitch alloc] init];
    _toggle.onTintColor = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0];
    _toggle.transform = CGAffineTransformMakeScale(0.75, 0.75);
    _toggle.translatesAutoresizingMaskIntoConstraints = NO;
    [_toggle addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_toggle];

    [NSLayoutConstraint activateConstraints:@[
        [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:30],
        [_titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:9],

        [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_subtitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:1],

        [_toggle.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
        [_toggle.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],

        [self.heightAnchor constraintEqualToConstant:52],
    ]];

    [self refresh];
    return self;
}

- (void)refresh {
    BOOL on = _getter();
    _toggle.on = on;
    _dot.backgroundColor = on
        ? [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0]
        : [UIColor colorWithRed:0.90 green:0.26 blue:0.21 alpha:1.0];
}

- (void)toggled:(UISwitch *)sw {
    _setter(sw.on);
    ShieldStateSave();
    [self refresh];
}
@end

// ─── ShieldPanel ─────────────────────────────────────────────────────────────
@implementation ShieldPanel {
    NSMutableArray<ShieldToggleRow *> *_rows;
    UILabel *_statusBar;
}

- (instancetype)init {
    self = [super initWithFrame:CGRectMake(20, 100, 290, 420)];
    if (!self) return nil;

    // Glass background
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
    blurView.frame = self.bounds;
    blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    blurView.layer.cornerRadius = 18;
    blurView.clipsToBounds = YES;
    [self addSubview:blurView];

    // Border
    self.layer.cornerRadius = 18;
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;

    // Header — letterSpacing via NSAttributedString (UILabel không có property đó)
    UILabel *header = [[UILabel alloc] initWithFrame:CGRectMake(16, 16, 200, 20)];
    NSMutableAttributedString *headerStr = [[NSMutableAttributedString alloc]
        initWithString:@"FFVN SHIELD"];
    [headerStr addAttribute:NSKernAttributeName value:@2.0
                      range:NSMakeRange(0, headerStr.length)];
    [headerStr addAttribute:NSForegroundColorAttributeName
                      value:[UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0]
                      range:NSMakeRange(0, headerStr.length)];
    [headerStr addAttribute:NSFontAttributeName
                      value:[UIFont systemFontOfSize:13 weight:UIFontWeightBold]
                      range:NSMakeRange(0, headerStr.length)];
    header.attributedText = headerStr;
    [self addSubview:header];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, 36, 220, 14)];
    sub.text = @"Anti-Detection Layer • OB54";
    sub.textColor = [UIColor colorWithWhite:1.0 alpha:0.35];
    sub.font = [UIFont systemFontOfSize:9 weight:UIFontWeightRegular];
    [self addSubview:sub];

    // Close button
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(252, 14, 24, 24);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.5] forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:13];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:close];

    // Divider
    UIView *div = [[UIView alloc] initWithFrame:CGRectMake(16, 56, 258, 0.5)];
    div.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [self addSubview:div];

    // Rows
    _rows = [NSMutableArray array];
    NSArray *config = @[
        @{@"t": @"DNS Block",          @"s": @"Block AC telemetry beacons",   @"k": @"dnsBlockEnabled"},
        @{@"t": @"Anti-Debug",         @"s": @"Noop ptrace PT_DENY_ATTACH",   @"k": @"antiDebugEnabled"},
        @{@"t": @"JB Path Hide",       @"s": @"Hide tool paths from ACE scan",@"k": @"jbHideEnabled"},
        @{@"t": @"Process Hide",       @"s": @"Strip P_TRACED from proc list",@"k": @"processHideEnabled"},
        @{@"t": @"URL Session Block",  @"s": @"Filter AC HTTP beacon calls",  @"k": @"urlSessionBlockEnabled"},
        @{@"t": @"RAM Clean",          @"s": @"Periodic heap pressure relief",@"k": @"ramCleanEnabled"},
    ];

    CGFloat y = 66;
    for (NSDictionary *c in config) {
        NSString *key = c[@"k"];
        ShieldToggleRow *row = [[ShieldToggleRow alloc]
            initWithTitle:c[@"t"]
                 subtitle:c[@"s"]
                   getter:^BOOL{
                       return [[ShieldPanel valueForStateKey:key] boolValue];
                   }
                   setter:^(BOOL val){
                       [ShieldPanel setStateKey:key value:val];
                   }];
        row.frame = CGRectMake(10, y, 270, 52);
        [self addSubview:row];
        [_rows addObject:row];
        y += 56;
    }

    // Status bar
    _statusBar = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 4, 258, 14)];
    _statusBar.textColor = [UIColor colorWithWhite:1.0 alpha:0.30];
    _statusBar.font = [UIFont systemFontOfSize:9];
    _statusBar.textAlignment = NSTextAlignmentCenter;
    [self updateStatusBar];
    [self addSubview:_statusBar];

    self.frame = CGRectMake(20, 100, 290, y + 24);

    // Drag gesture
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePan:)];
    [self addGestureRecognizer:pan];

    return self;
}

+ (NSNumber *)valueForStateKey:(NSString *)key {
    if ([key isEqualToString:@"dnsBlockEnabled"])        return @(ShieldState.dnsBlockEnabled);
    if ([key isEqualToString:@"antiDebugEnabled"])       return @(ShieldState.antiDebugEnabled);
    if ([key isEqualToString:@"jbHideEnabled"])          return @(ShieldState.jbHideEnabled);
    if ([key isEqualToString:@"processHideEnabled"])     return @(ShieldState.processHideEnabled);
    if ([key isEqualToString:@"urlSessionBlockEnabled"]) return @(ShieldState.urlSessionBlockEnabled);
    if ([key isEqualToString:@"ramCleanEnabled"])        return @(ShieldState.ramCleanEnabled);
    return @NO;
}

+ (void)setStateKey:(NSString *)key value:(BOOL)val {
    if ([key isEqualToString:@"dnsBlockEnabled"])        ShieldState.dnsBlockEnabled = val;
    if ([key isEqualToString:@"antiDebugEnabled"])       ShieldState.antiDebugEnabled = val;
    if ([key isEqualToString:@"jbHideEnabled"])          ShieldState.jbHideEnabled = val;
    if ([key isEqualToString:@"processHideEnabled"])     ShieldState.processHideEnabled = val;
    if ([key isEqualToString:@"urlSessionBlockEnabled"]) ShieldState.urlSessionBlockEnabled = val;
    if ([key isEqualToString:@"ramCleanEnabled"])        ShieldState.ramCleanEnabled = val;
}

- (void)updateStatusBar {
    int active = 0;
    if (ShieldState.dnsBlockEnabled)        active++;
    if (ShieldState.antiDebugEnabled)       active++;
    if (ShieldState.jbHideEnabled)          active++;
    if (ShieldState.processHideEnabled)     active++;
    if (ShieldState.urlSessionBlockEnabled) active++;
    if (ShieldState.ramCleanEnabled)        active++;
    _statusBar.text = [NSString stringWithFormat:@"%d/6 layers active  •  3-finger tap to hide", active];
}

- (void)refresh {
    for (ShieldToggleRow *r in _rows) [r refresh];
    [self updateStatusBar];
}

- (void)closeTapped {
    ShieldUIHide();
}

- (void)handlePan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    [g setTranslation:CGPointZero inView:self.superview];
}
@end

// ─── Tap gesture wrapper ──────────────────────────────────────────────────────
@interface ShieldTapTarget : NSObject
- (void)handleTap;
@end
@implementation ShieldTapTarget
- (void)handleTap { ShieldUIToggle(); }
@end
static ShieldTapTarget *gTapTarget = nil;

// ─── Public API ───────────────────────────────────────────────────────────────
void ShieldUIShow(void) {
    if (gVisible) return;

    if (!gWindow) {
        UIWindowScene *scene = nil;
        for (UIWindowScene *s in [UIApplication sharedApplication].connectedScenes) {
            if (s.activationState == UISceneActivationStateForegroundActive) {
                scene = s; break;
            }
        }
        if (!scene) return;

        gWindow = [[UIWindow alloc] initWithWindowScene:scene];
        gWindow.windowLevel = UIWindowLevelAlert + 100;
        gWindow.backgroundColor = [UIColor clearColor];
        gWindow.hidden = NO;

        UIViewController *vc = [[UIViewController alloc] init];
        vc.view.backgroundColor = [UIColor clearColor];
        gWindow.rootViewController = vc;

        gPanel = [[ShieldPanel alloc] init];
        [vc.view addSubview:gPanel];

        // 3-finger triple-tap trigger — ObjC target, no block
        gTapTarget = [[ShieldTapTarget alloc] init];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:gTapTarget action:@selector(handleTap)];
        tap.numberOfTapsRequired = 3;
        tap.numberOfTouchesRequired = 3;
        [vc.view addGestureRecognizer:tap];
    }

    gPanel.alpha = 0;
    gPanel.hidden = NO;
    [UIView animateWithDuration:0.22 animations:^{ gPanel.alpha = 1; }];
    gVisible = YES;
}

void ShieldUIHide(void) {
    if (!gVisible) return;
    [UIView animateWithDuration:0.18 animations:^{
        gPanel.alpha = 0;
    } completion:^(BOOL done) {
        gPanel.hidden = YES;
        gVisible = NO;
    }];
}

void ShieldUIToggle(void) {
    gVisible ? ShieldUIHide() : ShieldUIShow();
}
