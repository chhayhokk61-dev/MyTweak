#import <Foundation/Foundation.h>

@interface MemoryPatch : NSObject
+ (instancetype)shared;

- (BOOL)enableNoRecoil;
- (BOOL)disableNoRecoil;
- (BOOL)isNoRecoilActive;

- (BOOL)enableSpeedHack:(double)multiplier;
- (BOOL)disableSpeedHack;
- (BOOL)isSpeedHackActive;

- (BOOL)enableAutoScope:(uint32_t)scopeValue; // 0x4f7 = Red Dot, other = X4
- (BOOL)disableAutoScope;
- (BOOL)isAutoScopeActive;

- (NSString *)lastMessage;
@end