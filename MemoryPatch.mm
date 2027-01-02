#import "MemoryPatch.h"
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <vector>
#import <cstring>

@implementation MemoryPatch {
    BOOL _noRecoilActive;
    BOOL _speedActive;
    BOOL _scopeActive;
    NSMutableArray *_records; // simple restore records
    NSString *_lastMessage;
}

+ (instancetype)shared {
    static MemoryPatch *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [MemoryPatch new]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _records = [NSMutableArray array];
        _lastMessage = @"OFF";
    }
    return self;
}

- (NSString *)lastMessage { return _lastMessage; }
- (BOOL)isNoRecoilActive { return _noRecoilActive; }
- (BOOL)isSpeedHackActive { return _speedActive; }
- (BOOL)isAutoScopeActive { return _scopeActive; }

#pragma mark - Low-level memory helpers (in-process)

- (BOOL)readBytes:(void *)addr len:(size_t)len into:(void *)buf {
    if (!addr || !buf) return NO;
    vm_size_t out = 0;
    kern_return_t kr = vm_read_overwrite(mach_task_self(),
                                         (vm_address_t)addr,
                                         len,
                                         (vm_address_t)buf,
                                         &out);
    return kr == KERN_SUCCESS && out == len;
}

- (BOOL)writeBytes:(void *)addr data:(const void *)data len:(size_t)len {
    if (!addr || !data) return NO;
    kern_return_t kr = vm_write(mach_task_self(),
                                (vm_address_t)addr,
                                (vm_offset_t)data,
                                (mach_msg_type_number_t)len);
    return kr == KERN_SUCCESS;
}

// Very simple pattern scan over a limited range (expand as needed)
- (void *)scanForDouble:(double)value near:(void *)hint window:(size_t)window {
    uint8_t *base = (uint8_t *)hint - window;
    size_t total = window * 2;
    uint64_t target;
    memcpy(&target, &value, 8);
    for (size_t i = 0; i + 8 <= total; i += 4) {
        uint64_t v = 0;
        if ([self readBytes:base + i len:8 into:&v] && v == target) {
            return base + i;
        }
    }
    return NULL;
}

#pragma mark - No Recoil (zeros 8 bytes at pattern)

- (BOOL)enableNoRecoil {
    if (_noRecoilActive) return YES;
    // Example: look for the 1.0 / 30000000.0 pair (simplified)
    // In a real build you would scan more thoroughly or use known offsets
    void *hit = [self scanForDouble:1.0 near:(void *)0x100000000 window:0x100000];
    if (!hit) {
        _lastMessage = @"No Recoil: pattern not found";
        return NO;
    }
    uint8_t orig[8];
    if (![self readBytes:hit len:8 into:orig]) return NO;
    uint8_t zeros[8] = {0};
    if (![self writeBytes:hit data:zeros len:8]) return NO;

    NSDictionary *rec = @{@"addr": [NSValue valueWithPointer:hit],
                          @"orig": [NSData dataWithBytes:orig length:8]};
    [_records addObject:rec];
    _noRecoilActive = YES;
    _lastMessage = @"No Recoil ACTIVE";
    return YES;
}

- (BOOL)disableNoRecoil {
    if (!_noRecoilActive) return YES;
    // Restore last matching record (simplified)
    for (NSDictionary *rec in [_records copy]) {
        void *addr = [rec[@"addr"] pointerValue];
        NSData *orig = rec[@"orig"];
        [self writeBytes:addr data:orig.bytes len:orig.length];
    }
    [_records removeAllObjects];
    _noRecoilActive = NO;
    _lastMessage = @"No Recoil OFF";
    return YES;
}

#pragma mark - Speed Hack

- (BOOL)enableSpeedHack:(double)multiplier {
    if (multiplier < 1.4) multiplier = 1.4;
    if (_speedActive) {
        // live update
        return [self updateSpeed:multiplier];
    }
    void *hit = [self scanForDouble:1.1 near:(void *)0x100000000 window:0x100000];
    if (!hit) {
        _lastMessage = @"Speed: pattern not found";
        return NO;
    }
    uint8_t orig[8];
    [self readBytes:hit len:8 into:orig];
    double val = multiplier;
    if (![self writeBytes:hit data:&val len:8]) return NO;

    NSDictionary *rec = @{@"addr": [NSValue valueWithPointer:hit],
                          @"orig": [NSData dataWithBytes:orig length:8]};
    [_records addObject:rec];
    _speedActive = YES;
    _lastMessage = [NSString stringWithFormat:@"Speed ACTIVE (%.1fx)", multiplier];
    return YES;
}

- (BOOL)updateSpeed:(double)multiplier {
    if (!_speedActive) return NO;
    for (NSDictionary *rec in _records) {
        void *addr = [rec[@"addr"] pointerValue];
        double val = multiplier;
        [self writeBytes:addr data:&val len:8];
    }
    _lastMessage = [NSString stringWithFormat:@"Speed ACTIVE (%.1fx)", multiplier];
    return YES;
}

- (BOOL)disableSpeedHack {
    if (!_speedActive) return YES;
    for (NSDictionary *rec in [_records copy]) {
        void *addr = [rec[@"addr"] pointerValue];
        NSData *orig = rec[@"orig"];
        [self writeBytes:addr data:orig.bytes len:orig.length];
    }
    [_records removeAllObjects];
    _speedActive = NO;
    _lastMessage = @"Speed OFF";
    return YES;
}

#pragma mark - Auto Scope

- (BOOL)enableAutoScope:(uint32_t)scopeValue {
    if (_scopeActive) {
        _lastMessage = @"Auto Scope: switch OFF before changing";
        return NO;
    }
    void *hit = [self scanForDouble:0 near:(void *)0x100000000 window:0x1000]; // placeholder scan
    // Real implementation should scan for the 0x500 / 0x4e55 criteria
    if (!hit) {
        _lastMessage = @"Auto Scope: pattern not found";
        return NO;
    }
    uint32_t orig = 0;
    [self readBytes:hit len:4 into:&orig];
    if (![self writeBytes:hit data:&scopeValue len:4]) return NO;

    NSDictionary *rec = @{@"addr": [NSValue valueWithPointer:hit],
                          @"orig": [NSData dataWithBytes:&orig length:4]};
    [_records addObject:rec];
    _scopeActive = YES;
    _lastMessage = (scopeValue == 0x4f7) ? @"Auto Scope ACTIVE (Red Dot)" : @"Auto Scope ACTIVE (X4)";
    return YES;
}

- (BOOL)disableAutoScope {
    if (!_scopeActive) return YES;
    for (NSDictionary *rec in [_records copy]) {
        void *addr = [rec[@"addr"] pointerValue];
        NSData *orig = rec[@"orig"];
        [self writeBytes:addr data:orig.bytes len:orig.length];
    }
    [_records removeAllObjects];
    _scopeActive = NO;
    _lastMessage = @"Auto Scope OFF";
    return YES;
}

@end