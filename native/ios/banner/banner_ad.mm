#import "banner_ad.h"
#import "../common/ad_request_mapper.h"
#include "core/variant/variant.h"
#include <cmath>

namespace {
String to_godot(NSString *value) {
    return value ? String::utf8(value.UTF8String) : String();
}
}

@interface YMABannerAd ()
@property(nonatomic, strong) YMABannerAdView *view;
@property(nonatomic, weak) YMABannerCarrier *carrier;
@property(nonatomic, strong) NSArray<NSLayoutConstraint *> *constraints;
@property(nonatomic, strong) NSLayoutConstraint *width;
@property(nonatomic, strong) NSLayoutConstraint *height;
@property(nonatomic, strong) NSLayoutConstraint *top;
@property(nonatomic, strong) NSLayoutConstraint *bottom;
@property(nonatomic) BOOL loaded;
@property(nonatomic) BOOL disposed;
@property(nonatomic) CGSize size;
@end

@implementation YMABannerAd
- (void)load:(const Dictionary &)request size:(const Dictionary &)size carrier:(YMABannerCarrier *)carrier {
    if (!banner_current(self) || self.disposed)
        return;
    self.carrier = carrier;
    if (!banner_host_available(self)) {
        [self fail:@"Godot host view is unavailable for loading" code:2];
        return;
    }
    @try {
        String mode = size.get("mode", "");
        double width = size.get("width", 0.0);
        double height = size.get("max_height", 0.0);
        YMABannerAdSize *configured = mode == "inline"
            ? [YMABannerAdSize inlineWithWidth:width maxHeight:height]
            : [YMABannerAdSize stickyWithContainerWidth:width];
        [self attachView:[[YMABannerAdView alloc] initWithAdSize:configured] carrier:carrier];
        [self apply];
        if ([self current])
            [self.view loadAdWithRequest:yandex_mobile_ads::build_ad_request(request)];
    } @catch (NSException *exception) {
        [self fail:exception.reason ?: @"Native banner invocation failed" code:1];
    }
}
- (BOOL)current {
    if (self.disposed || !banner_current(self))
        return NO;
    if (!banner_host_present(self)) {
        [self fail:@"Godot host was replaced" code:2];
        return NO;
    }
    return YES;
}
- (BOOL)ownsView:(YMABannerAdView *)view {
    return self.view == view && !self.disposed;
}
- (void)apply {
    // Pending admission has no UIKit host until its queued load starts.
    if (!self.view || ![self current])
        return;
    CGSize actual = self.loaded ? self.view.intrinsicContentSize : CGSizeZero;
    if (self.loaded && (!isfinite(actual.width) || !isfinite(actual.height) || actual.width <= 0 || actual.height <= 0)) {
        [self fail:@"SDK returned no banner size" code:30];
        return;
    }
    [self applySize:actual position:self.position visible:self.visible && banner_host_available(self)];
    if (self.loaded && !CGSizeEqualToSize(actual, self.size)) {
        self.size = actual;
        Dictionary data;
        data["width"] = actual.width;
        data["height"] = actual.height;
        banner_send(self, "size_changed", data);
    }
}
- (void)dispose {
    if (self.disposed)
        return;
    self.disposed = YES;
    self.view.delegate = nil;
    self.view.hidden = YES;
    [NSLayoutConstraint deactivateConstraints:self.constraints];
    self.top.active = NO;
    self.bottom.active = NO;
    [self.view removeFromSuperview];
    self.constraints = nil;
    self.width = nil;
    self.height = nil;
    self.top = nil;
    self.bottom = nil;
    self.view = nil;
}
- (void)fail:(NSString *)description code:(int)code {
    [self dispose];
    Dictionary data;
    data["plugin_code"] = code;
    data["description"] = to_godot(description);
    banner_send(self, "plugin_failed", data, true);
}
- (void)didLoad {
    BOOL initial = !self.loaded;
    self.loaded = YES;
    [self apply];
    if (initial && [self current])
        banner_send(self, "loaded", Dictionary());
}
- (void)didFailLoading:(NSError *)error {
    // A failed refresh must not remove a banner that is already displayed.
    if (self.loaded)
        return;
    [self dispose];
    Dictionary data;
    data["native_code"] = to_godot([NSString stringWithFormat:@"%ld", (long)error.code]);
    data["description"] = to_godot(error.localizedDescription);
    banner_send(self, "failed", data, true);
}
- (void)didClick {
    if (self.loaded)
        banner_send(self, "clicked", Dictionary());
}
- (void)didTrackImpression:(id<YMAImpressionData>)impression {
    if (self.loaded) {
        Dictionary data;
        data["raw_data"] = impression.rawData ? Variant(to_godot(impression.rawData)) : Variant();
        banner_send(self, "impression", data);
    }
}
- (void)attachView:(YMABannerAdView *)view carrier:(YMABannerCarrier *)carrier {
    self.view = view;
    self.carrier = carrier;
    view.delegate = self;
    view.hidden = YES;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [carrier addSubview:view];
    UILayoutGuide *safe = carrier.safeAreaLayoutGuide;
    self.width = [view.widthAnchor constraintEqualToConstant:0];
    self.height = [view.heightAnchor constraintEqualToConstant:0];
    self.top = [view.topAnchor constraintEqualToAnchor:safe.topAnchor];
    self.bottom = [view.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor];
    self.constraints = @[ self.width, self.height, [view.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor] ];
    [NSLayoutConstraint activateConstraints:self.constraints];
}
- (void)applySize:(CGSize)size position:(NSInteger)position visible:(BOOL)visible {
    BOOL positive = isfinite(size.width) && isfinite(size.height) && size.width > 0 && size.height > 0;
    if (!positive) {
        self.view.hidden = YES;
        return;
    }
    if (self.width.constant != size.width)
        self.width.constant = size.width;
    if (self.height.constant != size.height)
        self.height.constant = size.height;
    if (position == 0) {
        self.bottom.active = NO;
        self.top.active = YES;
    } else {
        self.top.active = NO;
        self.bottom.active = YES;
    }
    CGSize available = self.carrier.safeAreaLayoutGuide.layoutFrame.size;
    self.view.hidden = !visible || !self.carrier.window ||
                       size.width > available.width || size.height > available.height;
}
- (void)withView:(YMABannerAdView *)view action:(void (^)(YMABannerAd *))action {
    dispatch_block_t work = ^{
        if (![self ownsView:view] || ![self current])
            return;
        @try {
            action(self);
        } @catch (NSException *exception) {
            [self fail:exception.reason ?: @"Native banner callback failed" code:1];
        }
    };
    if (NSThread.isMainThread)
        work();
    else
        dispatch_async(dispatch_get_main_queue(), work);
}
- (void)bannerAdViewDidLoad:(YMABannerAdView *)view {
    [self withView:view action:^(YMABannerAd *ad) { [ad didLoad]; }];
}
- (void)bannerAdViewDidFailLoading:(YMABannerAdView *)view error:(NSError *)error {
    [self withView:view action:^(YMABannerAd *ad) { [ad didFailLoading:error]; }];
}
- (void)bannerAdViewDidClick:(YMABannerAdView *)view {
    [self withView:view action:^(YMABannerAd *ad) { [ad didClick]; }];
}
- (void)bannerAdView:(YMABannerAdView *)view didTrackImpressionWithData:(id<YMAImpressionData>)impression {
    [self withView:view action:^(YMABannerAd *ad) { [ad didTrackImpression:impression]; }];
}
@end
