#import <UIKit/UIKit.h>

@interface ESPOverlay : UIView
+ (instancetype)shared;
- (void)start;
- (void)stop;

@property (nonatomic, assign) BOOL showBoxes;
@property (nonatomic, assign) BOOL showNames;
@property (nonatomic, assign) BOOL showHP;
@property (nonatomic, assign) BOOL showShield;
@property (nonatomic, assign) BOOL showDistance;
@property (nonatomic, assign) BOOL showSnaplines;
@property (nonatomic, assign) BOOL showSkeleton;
@property (nonatomic, assign) BOOL showAimFOV;
@property (nonatomic, assign) BOOL showKnocked;
@property (nonatomic, assign) BOOL showBotFlag;
@property (nonatomic, assign) BOOL showVehicle;
@property (nonatomic, assign) BOOL teamColors;

@property (nonatomic, assign) BOOL aimbotEnabled;
@property (nonatomic, assign) BOOL silentAimEnabled;
@end