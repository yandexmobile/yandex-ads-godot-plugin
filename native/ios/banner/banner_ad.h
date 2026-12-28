#pragma once

#import "banner_carrier.h"
#include "core/string/ustring.h"
#include "core/variant/dictionary.h"
#include <memory>
@import YandexMobileAds;

struct YandexBannerRegistry;

@interface YMABannerAd : NSObject <YMABannerAdViewDelegate> {
  @public
    std::weak_ptr<YandexBannerRegistry> registry;
    String instance_id;
    int64_t generation;
}
@property(nonatomic) NSInteger position;
@property(nonatomic) BOOL visible;
@property(nonatomic, weak, readonly) YMABannerCarrier *carrier;
- (void)load:(const Dictionary &)request size:(const Dictionary &)size carrier:(YMABannerCarrier *)carrier;
- (BOOL)current;
- (BOOL)ownsView:(YMABannerAdView *)view;
- (void)apply;
- (void)dispose;
- (void)fail:(NSString *)description code:(int)code;
- (void)didLoad;
- (void)didFailLoading:(NSError *)error;
- (void)didClick;
- (void)didTrackImpression:(id<YMAImpressionData>)impression;
@end

// Registry operations are implemented by the bridge; SDK ownership stays in the ad.
bool banner_current(YMABannerAd *ad);
void banner_send(YMABannerAd *ad, const String &type, const Dictionary &data, bool terminal = false);

bool banner_host_present(YMABannerAd *ad);
bool banner_host_available(YMABannerAd *ad);
