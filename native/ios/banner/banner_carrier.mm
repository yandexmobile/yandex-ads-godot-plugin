#import "banner_carrier.h"

@implementation YMABannerCarrier
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.changed)
        self.changed();
}
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    if (self.changed)
        self.changed();
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.changed)
        self.changed();
}
@end

