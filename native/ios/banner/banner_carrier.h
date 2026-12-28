#pragma once

#import <UIKit/UIKit.h>

@interface YMABannerCarrier : UIView
@property(nonatomic, copy) void (^changed)(void);
@end
