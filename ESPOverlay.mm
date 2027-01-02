#import "ESPOverlay.h"

@implementation ESPOverlay {
    CADisplayLink *_displayLink;
    NSMutableArray<CAShapeLayer *> *_boxLayers;
    NSMutableArray<CAShapeLayer *> *_hpBgLayers;
    NSMutableArray<CAShapeLayer *> *_hpFgLayers;
    NSMutableArray<CAShapeLayer *> *_shieldLayers;
    NSMutableArray<CAShapeLayer *> *_lineLayers;
    NSMutableArray<CAShapeLayer *> *_skelLayers;
    NSMutableArray<UILabel *> *_nameLabels;
    CAShapeLayer *_fovLayer;
    NSInteger _frameCounter;
    NSString *_cachedText;
}

+ (instancetype)shared {
    static ESPOverlay *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ESPOverlay alloc] init];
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

        _showBoxes = YES;
        _showNames = YES;
        _showHP = YES;
        _showShield = YES;
        _showDistance = YES;
        _showSnaplines = YES;
        _showSkeleton = NO;
        _showAimFOV = NO;
        _showKnocked = YES;
        _showBotFlag = YES;
        _showVehicle = YES;
        _teamColors = YES;
        _aimbotEnabled = NO;
        _silentAimEnabled = NO;

        _boxLayers = [NSMutableArray array];
        _hpBgLayers = [NSMutableArray array];
        _hpFgLayers = [NSMutableArray array];
        _shieldLayers = [NSMutableArray array];
        _lineLayers = [NSMutableArray array];
        _skelLayers = [NSMutableArray array];
        _nameLabels = [NSMutableArray array];
        _frameCounter = 0;

        _fovLayer = [CAShapeLayer layer];
        _fovLayer.fillColor = [UIColor clearColor].CGColor;
        _fovLayer.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.4].CGColor;
        _fovLayer.lineWidth = 1.0;
        _fovLayer.hidden = YES;
        [self.layer addSublayer:_fovLayer];
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;
}

- (void)start {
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
        if (!_displayLink) {
            _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
            [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    });
}

- (void)stop {
    [_displayLink invalidate];
    _displayLink = nil;
    self.hidden = YES;
    [self hideAll];
}

- (void)tick {
    _frameCounter++;
    if (_frameCounter % 2 == 0) [self reloadSnapshot];
    [self redraw];
}

- (NSString *)harikiDir {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    return [paths.firstObject stringByAppendingPathComponent:@"hariki"];
}

- (void)writeAimConfig {
    NSMutableString *cfg = [NSMutableString string];
    [cfg appendFormat:@"%.1f ", self.aimbotEnabled ? 1.0 : 0.0];
    [cfg appendString:@"0 120 5 1 1 0 0 1920 1080 200 "];
    for (int i = 0; i < 40; i++) [cfg appendString:@"0 "];
    NSString *path = [[self harikiDir] stringByAppendingPathComponent:@"aim_cfg.txt"];
    [cfg writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSString *silPath = [[self harikiDir] stringByAppendingPathComponent:@"silent_enabled.txt"];
    [@(self.silentAimEnabled ? @"1" : @"0") writeToFile:silPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (void)setAimbotEnabled:(BOOL)aimbotEnabled {
    _aimbotEnabled = aimbotEnabled;
    [self writeAimConfig];
}

- (void)setSilentAimEnabled:(BOOL)silentAimEnabled {
    _silentAimEnabled = silentAimEnabled;
    [self writeAimConfig];
}

- (void)reloadSnapshot {
    NSString *path = [[self harikiDir] stringByAppendingPathComponent:@".surface_data.bin"];
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data || data.length == 0) {
        _cachedText = nil;
        return;
    }
    NSMutableData *plain = [data mutableCopy];
    uint8_t *bytes = plain.mutableBytes;
    for (NSUInteger i = 0; i < plain.length; i++) bytes[i] ^= 0x5A;
    _cachedText = [[NSString alloc] initWithData:plain encoding:NSUTF8StringEncoding];
}

- (void)redraw {
    [self hideAll];
    if (!_cachedText) return;

    NSArray *lines = [_cachedText componentsSeparatedByString:@"\n"];
    if (lines.count < 2) return;

    if (self.showAimFOV) {
        CGPoint c = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        _fovLayer.path = [UIBezierPath bezierPathWithArcCenter:c radius:110 startAngle:0 endAngle:M_PI * 2 clockwise:YES].CGPath;
        _fovLayer.hidden = NO;
    }

    NSInteger used = 0;
    for (NSUInteger i = 1; i < lines.count; i++) {
        if (lines[i].length == 0) continue;
        if ([self drawEntityFromLine:lines[i] index:used]) used++;
    }
}

- (BOOL)drawEntityFromLine:(NSString *)line index:(NSInteger)index {
    NSArray *parts = [line componentsSeparatedByString:@" "];
    if (parts.count < 24) return NO;

    CGFloat feetX = [parts[0] floatValue];
    CGFloat feetY = [parts[1] floatValue];
    CGFloat headX = [parts[2] floatValue];
    CGFloat headY = [parts[3] floatValue];
    if ([parts[4] intValue] == 0) return NO;

    int hp = [parts[11] intValue];
    int maxHp = [parts[12] intValue];
    int vis = [parts[14] intValue];
    float dist = [parts[15] floatValue];
    int knocked = [parts[16] intValue];
    int bot = [parts[17] intValue];
    int team = parts.count > 18 ? [parts[18] intValue] : 0;
    int shield = parts.count > 19 ? [parts[19] intValue] : 0;
    int maxShield = parts.count > 20 ? [parts[20] intValue] : 0;
    int vehicle = parts.count > 21 ? [parts[21] intValue] : 0;

    NSString *namePart = parts[23];
    NSArray *nameSplit = [namePart componentsSeparatedByString:@"|"];
    NSString *name = [nameSplit[0] stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    NSString *boneText = nameSplit.count > 1 ? nameSplit[1] : @"";

    CGFloat top = MIN(headY, feetY);
    CGFloat height = MAX(fabs(feetY - headY), 8);
    CGFloat width = height * 0.45;
    CGFloat left = (headX + feetX) * 0.5 - width * 0.5;
    left = MAX(0, MIN(self.bounds.size.width - width, left));
    top = MAX(20, MIN(self.bounds.size.height - height, top));
    CGRect box = CGRectMake(left, top, width, height);

    UIColor *color = [UIColor colorWithRed:0.2 green:1.0 blue:0.4 alpha:0.9];
    if (self.teamColors && team > 0) {
        CGFloat hue = fmod(team * 0.15, 1.0);
        color = [UIColor colorWithHue:hue saturation:0.8 brightness:0.95 alpha:0.9];
    }
    if (!vis) color = [UIColor colorWithRed:1.0 green:0.55 blue:0.2 alpha:0.85];
    if (knocked && self.showKnocked) color = [UIColor colorWithRed:0.55 green:0.55 blue:1.0 alpha:0.9];

    while ((NSInteger)_boxLayers.count <= index) {
        CAShapeLayer *b = [CAShapeLayer layer];
        b.fillColor = [UIColor clearColor].CGColor;
        b.lineWidth = 1.5;
        [self.layer addSublayer:b];
        [_boxLayers addObject:b];

        CAShapeLayer *hb = [CAShapeLayer layer];
        [self.layer addSublayer:hb];
        [_hpBgLayers addObject:hb];

        CAShapeLayer *hf = [CAShapeLayer layer];
        [self.layer addSublayer:hf];
        [_hpFgLayers addObject:hf];

        CAShapeLayer *sh = [CAShapeLayer layer];
        [self.layer addSublayer:sh];
        [_shieldLayers addObject:sh];

        CAShapeLayer *ln = [CAShapeLayer layer];
        ln.fillColor = [UIColor clearColor].CGColor;
        ln.lineWidth = 1;
        [self.layer addSublayer:ln];
        [_lineLayers addObject:ln];

        CAShapeLayer *sk = [CAShapeLayer layer];
        sk.fillColor = [UIColor clearColor].CGColor;
        sk.lineWidth = 1.2;
        [self.layer addSublayer:sk];
        [_skelLayers addObject:sk];

        UILabel *lb = [[UILabel alloc] init];
        lb.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        lb.textColor = [UIColor whiteColor];
        lb.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.5];
        lb.textAlignment = NSTextAlignmentCenter;
        lb.layer.cornerRadius = 3;
        lb.clipsToBounds = YES;
        [self addSubview:lb];
        [_nameLabels addObject:lb];
    }

    if (self.showBoxes) {
        CAShapeLayer *bl = _boxLayers[index];
        bl.path = [UIBezierPath bezierPathWithRect:box].CGPath;
        bl.strokeColor = color.CGColor;
        bl.hidden = NO;
    }

    if (self.showSnaplines) {
        CAShapeLayer *ln = _lineLayers[index];
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(CGRectGetMidX(self.bounds), self.bounds.size.height)];
        [p addLineToPoint:CGPointMake(feetX, feetY)];
        ln.path = p.CGPath;
        ln.strokeColor = color.CGColor;
        ln.hidden = NO;
    }

    if (self.showSkeleton && boneText.length) {
        CAShapeLayer *sk = _skelLayers[index];
        UIBezierPath *sp = [UIBezierPath bezierPath];
        NSArray *bones = [boneText componentsSeparatedByString:@";"];
        NSMutableArray *pts = [NSMutableArray array];
        for (NSString *b in bones) {
            NSArray *v = [b componentsSeparatedByString:@" "];
            if (v.count >= 3 && [v[0] intValue]) {
                [pts addObject:[NSValue valueWithCGPoint:CGPointMake([v[1] floatValue], [v[2] floatValue])]];
            }
        }
        if (pts.count >= 2) {
            [sp moveToPoint:[pts[0] CGPointValue]];
            for (NSUInteger j = 1; j < pts.count; j++) {
                [sp addLineToPoint:[pts[j] CGPointValue]];
            }
            sk.path = sp.CGPath;
            sk.strokeColor = color.CGColor;
            sk.hidden = NO;
        }
    }

    if (self.showHP) {
        CGFloat r = maxHp > 0 ? (CGFloat)hp / maxHp : 1;
        r = MAX(0, MIN(1, r));
        CAShapeLayer *bg = _hpBgLayers[index];
        bg.path = [UIBezierPath bezierPathWithRect:CGRectMake(left, top - 6, width, 4)].CGPath;
        bg.fillColor = [[UIColor blackColor] colorWithAlphaComponent:0.55].CGColor;
        bg.hidden = NO;
        CAShapeLayer *fg = _hpFgLayers[index];
        fg.path = [UIBezierPath bezierPathWithRect:CGRectMake(left, top - 6, width * r, 4)].CGPath;
        fg.fillColor = (r > 0.5 ? [UIColor greenColor] : r > 0.25 ? [UIColor yellowColor] : [UIColor redColor]).CGColor;
        fg.hidden = NO;
    }

    if (self.showShield && maxShield > 0) {
        CGFloat r = (CGFloat)shield / maxShield;
        CAShapeLayer *sh = _shieldLayers[index];
        sh.path = [UIBezierPath bezierPathWithRect:CGRectMake(left, top - 11, width * MAX(0, MIN(1, r)), 3)].CGPath;
        sh.fillColor = [UIColor colorWithRed:0.3 green:0.7 blue:1 alpha:0.9].CGColor;
        sh.hidden = NO;
    }

    if (self.showNames || self.showDistance || self.showBotFlag || self.showVehicle) {
        UILabel *lb = _nameLabels[index];
        NSMutableString *t = [NSMutableString string];
        if (self.showNames) [t appendString:name];
        if (self.showBotFlag && bot) [t appendString:@" [BOT]"];
        if (self.showVehicle && vehicle) [t appendString:@" [VEH]"];
        if (self.showDistance) {
            if (t.length) [t appendString:@" "];
            [t appendFormat:@"%.0fm", dist / 10.0];
        }
        if (self.showKnocked && knocked) [t appendString:@" DOWN"];
        lb.text = t;
        lb.frame = CGRectMake(left - 25, top - 24, width + 100, 15);
        lb.hidden = NO;
    }

    return YES;
}

- (void)hideAll {
    for (CAShapeLayer *l in _boxLayers) l.hidden = YES;
    for (CAShapeLayer *l in _hpBgLayers) l.hidden = YES;
    for (CAShapeLayer *l in _hpFgLayers) l.hidden = YES;
    for (CAShapeLayer *l in _shieldLayers) l.hidden = YES;
    for (CAShapeLayer *l in _lineLayers) l.hidden = YES;
    for (CAShapeLayer *l in _skelLayers) l.hidden = YES;
    for (UILabel *l in _nameLabels) l.hidden = YES;
    _fovLayer.hidden = YES;
}

@end