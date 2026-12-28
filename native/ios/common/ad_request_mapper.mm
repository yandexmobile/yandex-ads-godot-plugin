#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
@import YandexMobileAds;
#include "ad_request_mapper.h"
#include "core/variant/variant.h"
#include "core/variant/array.h"

namespace yandex_mobile_ads {
namespace {
NSString *to_ns(const String &value) {
    return [NSString stringWithUTF8String:value.utf8().get_data()];
}
}

YMAAdRequest *build_ad_request(const Dictionary &wire) {
    const String ad_unit = wire["ad_unit_id"];
    const Dictionary parameters = wire["parameters"];
    NSMutableDictionary<NSString *, NSString *> *native_parameters = [NSMutableDictionary dictionary];
    const Array keys = parameters.keys();
    for (int i = 0; i < keys.size(); i++) {
        const String key = keys[i];
        const String value = parameters[key];
        native_parameters[to_ns(key)] = to_ns(value);
    }
    YMAAdTargeting *targeting = nil;
    if (wire.has("targeting")) {
        const Dictionary source = wire["targeting"];
        NSNumber *age = nil;
        YMAGender *gender = nil;
        NSString *query = nil;
        NSArray<NSString *> *tags = nil;
        CLLocation *location = nil;
        if (source.has("age")) age = [NSNumber numberWithLongLong:String(source["age"]).to_int()];
        if (source.has("gender")) gender = [[YMAGender alloc] init:to_ns(String(source["gender"]))];
        if (source.has("context_query")) query = to_ns(String(source["context_query"]));
        if (source.has("context_tags")) {
            const Array raw_tags = source["context_tags"];
            NSMutableArray<NSString *> *values = [NSMutableArray arrayWithCapacity:raw_tags.size()];
            for (int i = 0; i < raw_tags.size(); i++) [values addObject:to_ns(String(raw_tags[i]))];
            tags = values;
        }
        if (source.has("location")) {
            const Dictionary source_location = source["location"];
            const double latitude = source_location["latitude"];
            const double longitude = source_location["longitude"];
            const double accuracy = source_location["accuracy"];
            location = [[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(latitude, longitude) altitude:0 horizontalAccuracy:accuracy verticalAccuracy:-1 timestamp:[NSDate date]];
        }
        targeting = [[YMAAdTargeting alloc] initWithAge:age gender:gender location:location contextQuery:query contextTags:tags];
    }
    const int64_t theme = wire["preferred_theme"];
    return [[YMAAdRequest alloc] initWithAdUnitID:to_ns(ad_unit) targeting:targeting adTheme:static_cast<YMAAdTheme>(theme) biddingData:nil headerBiddingData:nil parameters:native_parameters];
}
} // namespace yandex_mobile_ads
