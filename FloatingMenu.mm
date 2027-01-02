#import "FloatingMenu.h"
#import "ESPOverlay.h"
#import "MemoryPatch.h"

@implementation FloatingMenu {
    UIButton *_fab;
    UIView *_panel;
    UISegmentedControl *_tabs;
    UIScrollView *_scroll;
    BOOL _expanded;
    NSInteger _currentTab;
}

+ (instancetype)shared {
    static FloatingMenu *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[FloatingMenu alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super initWithFrame:[UIScreen mainScreen].bounds];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES;
        self.hidden = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        _fab = [UIButton buttonWithType:UIButtonTypeSystem];
        _fab.frame = CGRectMake(self.bounds.size.width - 76, 70, 52, 52);
        _fab.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.25];
        _fab.layer.cornerRadius = 26;
        _fab.layer.borderWidth = 0.5;
        _fab.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.4].CGColor;
        _fab.clipsToBounds = YES;
        [_fab setImage:[UIImage systemImageNamed:@"line.3.horizontal"] forState:UIControlStateNormal];
        _fab.tintColor = [UIColor whiteColor];
        [_fab addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_fab];

        CGFloat pw = 260;
        CGFloat ph = 380;
        _panel = [[UIView alloc] initWithFrame:CGRectMake(16, 100, pw, ph)];
        _panel.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.18];
        _panel.layer.cornerRadius = 16;
        _panel.layer.borderWidth = 0.5;
        _panel.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.3].CGColor;
        _panel.clipsToBounds = YES;
        _panel.hidden = YES;
        _panel.alpha = 0;
        [self addSubview:_panel];

        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialLight];
        UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
        blurView.frame = _panel.bounds;
        blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_panel insertSubview:blurView atIndex:0];

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(14, 8, 120, 22)];
        title.text = @"Menu";
        title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        title.textColor = [UIColor labelColor];
        [_panel addSubview:title];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(pw - 36, 4, 28, 28);
        [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
        close.tintColor = [UIColor secondaryLabelColor];
        [close addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
        [_panel addSubview:close];

        _tabs = [[UISegmentedControl alloc] initWithItems:@[@"ESP", @"Aimbot", @"Memory"]];
        _tabs.frame = CGRectMake(10, 36, pw - 20, 30);
        _tabs.selectedSegmentIndex = 0;
        [_tabs addTarget:self action:@selector(tabChanged:) forControlEvents:UIControlEventValueChanged];
        [_panel addSubview:_tabs];

        _scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 72, pw, ph - 80)];
        _scroll.showsVerticalScrollIndicator = YES;
        [_panel addSubview:_scroll];

        [self reloadTab];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        [_panel addGestureRecognizer:pan];

        UIPanGestureRecognizer *fabPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFabPan:)];
        [_fab addGestureRecognizer:fabPan];
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) return nil;

    CGPoint fabPoint = [self convertPoint:point toView:_fab];
    if ([_fab pointInside:fabPoint withEvent:event]) {
        return [_fab hitTest:fabPoint withEvent:event] ?: _fab;
    }

    if (_expanded && !_panel.hidden && _panel.alpha > 0.01) {
        CGPoint pp = [self convertPoint:point toView:_panel];
        if ([_panel pointInside:pp withEvent:event]) {
            return [_panel hitTest:pp withEvent:event] ?: _panel;
        }
    }
    return nil;
}

- (void)tabChanged:(UISegmentedControl *)seg {
    _currentTab = seg.selectedSegmentIndex;
    [self reloadTab];
}

- (void)reloadTab {
    for (UIView *v in _scroll.subviews) {
        [v removeFromSuperview];
    }
    CGFloat y = 4;

    if (_currentTab == 0) { // ESP
        y = [self addSwitchRow:@"Boxes" y:y tag:100 on:[ESPOverlay shared].showBoxes];
        y = [self addSwitchRow:@"Snaplines" y:y tag:101 on:[ESPOverlay shared].showSnaplines];
        y = [self addSwitchRow:@"Skeleton" y:y tag:102 on:[ESPOverlay shared].showSkeleton];
        y = [self addSwitchRow:@"HP + Shield" y:y tag:103 on:[ESPOverlay shared].showHP];
        y = [self addSwitchRow:@"Names / Dist" y:y tag:104 on:[ESPOverlay shared].showNames];
    } else if (_currentTab == 1) { // Aimbot
        y = [self addSwitchRow:@"Aimbot" y:y tag:200 on:[ESPOverlay shared].aimbotEnabled];
        y = [self addSwitchRow:@"Silent Aim" y:y tag:201 on:[ESPOverlay shared].silentAimEnabled];
        y = [self addSwitchRow:@"Aim FOV" y:y tag:202 on:[ESPOverlay shared].showAimFOV];
        y = [self addSwitchRow:@"Aim Power" y:y tag:203 on:NO];
        y = [self addSwitchRow:@"Max Distance" y:y tag:204 on:NO];
    } else { // Memory
        MemoryPatch *mem = [MemoryPatch shared];
        y = [self addSwitchRow:@"No Recoil" y:y tag:300 on:[mem isNoRecoilActive]];
        y = [self addSwitchRow:@"Speed Hack" y:y tag:301 on:[mem isSpeedHackActive]];
        y = [self addSwitchRow:@"Auto Scope" y:y tag:302 on:[mem isAutoScopeActive]];
    }
    _scroll.contentSize = CGSizeMake(_scroll.bounds.size.width, y + 8);
}

- (CGFloat)addSwitchRow:(NSString *)title y:(CGFloat)y tag:(NSInteger)tag on:(BOOL)on {
    CGFloat w = _scroll.bounds.size.width;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 44)];

    UILabel *lb = [[UILabel alloc] initWithFrame:CGRectMake(16, 0, w - 90, 44)];
    lb.text = title;
    lb.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    lb.textColor = [UIColor labelColor];
    [row addSubview:lb];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(w - 67, 6, 51, 31)];
    sw.on = on;
    sw.onTintColor = [UIColor colorWithRed:0.2 green:0.78 blue:0.35 alpha:1.0];
    sw.tag = tag;
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [row addSubview:sw];

    [_scroll addSubview:row];
    return y + 44;
}

- (void)switchChanged:(UISwitch *)sw {
    ESPOverlay *esp = [ESPOverlay shared];
    MemoryPatch *mem = [MemoryPatch shared];

    switch (sw.tag) {
        case 100: esp.showBoxes = sw.on; break;
        case 101: esp.showSnaplines = sw.on; break;
        case 102: esp.showSkeleton = sw.on; break;
        case 103: esp.showHP = sw.on; esp.showShield = sw.on; break;
        case 104: esp.showNames = sw.on; esp.showDistance = sw.on; break;

        case 200: esp.aimbotEnabled = sw.on; break;
        case 201: esp.silentAimEnabled = sw.on; break;
        case 202: esp.showAimFOV = sw.on; break;
        case 203:
            NSLog(@"[Menu] Aim Power %@", sw.on ? @"ON" : @"OFF");
            break;
        case 204:
            NSLog(@"[Menu] Max Distance %@", sw.on ? @"ON" : @"OFF");
            break;

        case 300:
            if (sw.on) [mem enableNoRecoil];
            else [mem disableNoRecoil];
            break;
        case 301:
            if (sw.on) [mem enableSpeedHack:1.8];
            else [mem disableSpeedHack];
            break;
        case 302:
            if (sw.on) [mem enableAutoScope:0x4f7];
            else [mem disableAutoScope];
            break;
        default: break;
    }
    [esp start];
}

- (void)toggleMenu {
    _expanded = !_expanded;
    if (_expanded) {
        [self reloadTab];
        _panel.hidden = NO;
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self->_panel.alpha = 1;
            self->_panel.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.2 animations:^{
            self->_panel.alpha = 0;
            self->_panel.transform = CGAffineTransformMakeScale(0.95, 0.95);
        } completion:^(BOOL finished) {
            self->_panel.hidden = YES;
        }];
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self];
    CGPoint newCenter = CGPointMake(_panel.center.x + translation.x, _panel.center.y + translation.y);
    CGFloat halfW = _panel.bounds.size.width / 2.0;
    CGFloat halfH = _panel.bounds.size.height / 2.0;
    CGRect b = self.bounds;
    newCenter.x = MAX(halfW, MIN(b.size.width - halfW, newCenter.x));
    newCenter.y = MAX(halfH + 10, MIN(b.size.height - halfH - 10, newCenter.y));
    _panel.center = newCenter;
    [gesture setTranslation:CGPointZero inView:self];
}

- (void)handleFabPan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self];
    CGPoint newCenter = CGPointMake(_fab.center.x + translation.x, _fab.center.y + translation.y);
    CGFloat half = 26;
    CGRect b = self.bounds;
    newCenter.x = MAX(half, MIN(b.size.width - half, newCenter.x));
    newCenter.y = MAX(half + 10, MIN(b.size.height - half - 10, newCenter.y));
    _fab.center = newCenter;
    [gesture setTranslation:CGPointZero inView:self];
}

- (void)show {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        if (@available(iOS 13.0, *)) {
            for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (scene.activationState == UISceneActivationStateForegroundActive) {
                    window = scene.windows.firstObject;
                    break;
                }
            }
        }
        if (!window) window = [UIApplication sharedApplication].keyWindow;
        if (window && self.superview != window) {
            self.frame = window.bounds;
            [window addSubview:self];
        }
        self.hidden = NO;
    });
}

- (void)hide {
    self.hidden = YES;
    _expanded = NO;
    _panel.hidden = YES;
}

@end