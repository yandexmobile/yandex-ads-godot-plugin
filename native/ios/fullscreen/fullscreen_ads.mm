#import <UIKit/UIKit.h>
@import YandexMobileAds;

#include "fullscreen_ads.h"
#include "../common/ad_request_mapper.h"
#include "../common/string_conversion.h"
#include "core/object/message_queue.h"
#include "servers/display/display_server.h"

#include <map>
#include <mutex>
#include <optional>

namespace yandex_mobile_ads {
namespace {
enum class FullscreenFormat { Interstitial, Rewarded, AppOpen };

constexpr const char *HOST_UNAVAILABLE = "Godot view controller is unavailable";
constexpr const char *AD_UNAVAILABLE = "Fullscreen ad is no longer available";
} // namespace
} // namespace yandex_mobile_ads

using namespace yandex_mobile_ads;

@interface GodotFullscreenDelegate : NSObject <YMAInterstitialAdDelegate, YMARewardedAdDelegate, YMAAppOpenAdDelegate> {
@public
    std::weak_ptr<FullscreenRegistry> registry;
    int64_t ad_id;
}
@end

namespace yandex_mobile_ads {
struct LoaderEntry {
    FullscreenFormat format = FullscreenFormat::Interstitial;
    id sdk_loader = nil;
    int64_t latest_request_id = 0;
};

struct AdEntry {
    FullscreenFormat format = FullscreenFormat::Interstitial;
    id sdk_ad = nil;
    GodotFullscreenDelegate *delegate = nil;
    String ad_unit_id;
    bool is_presenting = false;
    bool is_destroyed = false;
};

struct FullscreenRegistry {
    std::mutex mutex;
    bool is_active = true;
    ObjectID receiver;
    int64_t next_id = 0;
    std::map<int64_t, LoaderEntry> loaders;
    std::map<int64_t, AdEntry> ads;
};

namespace {
std::optional<FullscreenFormat> format_from_wire(const String &name) {
    if (name == "interstitial") return FullscreenFormat::Interstitial;
    if (name == "rewarded") return FullscreenFormat::Rewarded;
    if (name == "app_open") return FullscreenFormat::AppOpen;
    return std::nullopt;
}

id create_sdk_loader(FullscreenFormat format) {
    switch (format) {
        case FullscreenFormat::Interstitial: return [[YMAInterstitialAdLoader alloc] init];
        case FullscreenFormat::Rewarded: return [[YMARewardedAdLoader alloc] init];
        case FullscreenFormat::AppOpen: return [[YMAAppOpenAdLoader alloc] init];
    }
}

void load_sdk_ad(FullscreenFormat format, id loader, YMAAdRequest *request, void (^completion)(id, NSError *)) {
    switch (format) {
        case FullscreenFormat::Interstitial: {
            [(YMAInterstitialAdLoader *)loader loadAdWith:request
                completionHandler:^(YMAInterstitialAd *ad, NSError *error) { completion(ad, error); }];
            return;
        }
        case FullscreenFormat::Rewarded: {
            [(YMARewardedAdLoader *)loader loadAdWith:request
                completionHandler:^(YMARewardedAd *ad, NSError *error) { completion(ad, error); }];
            return;
        }
        case FullscreenFormat::AppOpen: {
            [(YMAAppOpenAdLoader *)loader loadAdWith:request
                completionHandler:^(YMAAppOpenAd *ad, NSError *error) { completion(ad, error); }];
            return;
        }
    }
}

void cancel_sdk_loading(FullscreenFormat format, id loader) {
    switch (format) {
        case FullscreenFormat::Interstitial: [(YMAInterstitialAdLoader *)loader cancelLoading]; return;
        case FullscreenFormat::Rewarded: [(YMARewardedAdLoader *)loader cancelLoading]; return;
        case FullscreenFormat::AppOpen: [(YMAAppOpenAdLoader *)loader cancelLoading]; return;
    }
}

void set_sdk_delegate(FullscreenFormat format, id ad, GodotFullscreenDelegate *delegate) {
    switch (format) {
        case FullscreenFormat::Interstitial: ((YMAInterstitialAd *)ad).delegate = delegate; return;
        case FullscreenFormat::Rewarded: ((YMARewardedAd *)ad).delegate = delegate; return;
        case FullscreenFormat::AppOpen: ((YMAAppOpenAd *)ad).delegate = delegate; return;
    }
}

void show_sdk_ad(FullscreenFormat format, id ad, UIViewController *host) {
    switch (format) {
        case FullscreenFormat::Interstitial: [(YMAInterstitialAd *)ad showFromViewController:host]; return;
        case FullscreenFormat::Rewarded: [(YMARewardedAd *)ad showFromViewController:host]; return;
        case FullscreenFormat::AppOpen: [(YMAAppOpenAd *)ad showFromViewController:host]; return;
    }
}

Dictionary plugin_error(const String &description, Error code, const String &ad_unit_id, bool is_retryable = false) {
    Dictionary value;
    value["origin"] = "plugin";
    value["description"] = description;
    value["plugin_code"] = code;
    value["ad_unit_id"] = ad_unit_id;
    value["retryable"] = is_retryable;
    return value;
}

Dictionary native_error(NSError *error, const String &ad_unit_id) {
    Dictionary value;
    value["origin"] = "native";
    value["description"] = to_godot(error.localizedDescription);
    value["native_code"] = String::num_int64(error.code);
    value["ad_unit_id"] = ad_unit_id;
    return value;
}

String exception_description(NSException *exception, const char *fallback) {
    return exception.reason == nil ? String(fallback) : to_godot(exception.reason);
}

void emit_event(const std::shared_ptr<FullscreenRegistry> &registry, int64_t loader_id, int64_t ad_id,
    const String &name, const Dictionary &data = Dictionary()) {
    std::lock_guard<std::mutex> guard(registry->mutex);
    if (registry->is_active == false) return;
    CallQueue *queue = MessageQueue::get_main_singleton();
    if (queue == nullptr) return;
    queue->push_call(registry->receiver, StringName("_deliver_fullscreen_event"), loader_id, ad_id, name, data);
}

UIViewController *godot_host() {
    DisplayServer *display = DisplayServer::get_singleton();
    if (display == nullptr) return nil;
    UIViewController *host = (__bridge UIViewController *)(void *)display->window_get_native_handle(
        DisplayServerEnums::WINDOW_HANDLE);
    if (host == nil || host.isViewLoaded == false || host.view.window == nil) return nil;
    return host;
}

// The SDK may be inside the callback of the ad being finished, so its last references are dropped on a later turn.
void release_later(id sdk_ad, GodotFullscreenDelegate *delegate) {
    dispatch_async(dispatch_get_main_queue(), ^{
        (void)sdk_ad;
        (void)delegate;
    });
}

void finish(const std::shared_ptr<FullscreenRegistry> &registry, int64_t ad_id) {
    std::optional<AdEntry> entry;
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        const auto found = registry->ads.find(ad_id);
        if (found == registry->ads.end()) return;
        entry = found->second;
        registry->ads.erase(found);
    }
    if (entry->is_destroyed) set_sdk_delegate(entry->format, entry->sdk_ad, nil);
    release_later(entry->sdk_ad, entry->delegate);
}

String ad_unit_of(const std::shared_ptr<FullscreenRegistry> &registry, int64_t ad_id) {
    std::lock_guard<std::mutex> guard(registry->mutex);
    const auto found = registry->ads.find(ad_id);
    return found == registry->ads.end() ? String() : found->second.ad_unit_id;
}

bool is_current(const std::shared_ptr<FullscreenRegistry> &registry, int64_t loader_id, int64_t request_id) {
    const auto found = registry->loaders.find(loader_id);
    return registry->is_active && found != registry->loaders.end() && found->second.latest_request_id == request_id;
}

Dictionary with_request_id(Dictionary data, int64_t request_id) {
    data["request_id"] = request_id;
    return data;
}

void perform_load(const std::shared_ptr<FullscreenRegistry> &registry, int64_t loader_id, int64_t request_id,
    const Dictionary &request) {
    const String ad_unit_id = request.get("ad_unit_id", String());
    FullscreenFormat format = FullscreenFormat::Interstitial;
    id sdk_loader = nil;
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        const auto found = registry->loaders.find(loader_id);
        if (registry->is_active == false || found == registry->loaders.end()) return;
        LoaderEntry &entry = found->second;
        entry.latest_request_id = request_id;
        format = entry.format;
        if (entry.sdk_loader == nil) entry.sdk_loader = create_sdk_loader(format);
        sdk_loader = entry.sdk_loader;
    }
    const std::weak_ptr<FullscreenRegistry> weak_registry = registry;
    @try {
        load_sdk_ad(format, sdk_loader, build_ad_request(request), ^(id sdk_ad, NSError *error) {
            const auto current = weak_registry.lock();
            if (current == nullptr) return;
            int64_t ad_id = 0;
            GodotFullscreenDelegate *delegate = nil;
            {
                std::lock_guard<std::mutex> guard(current->mutex);
                if (is_current(current, loader_id, request_id) == false) return;
                if (sdk_ad != nil) {
                    ad_id = ++current->next_id;
                    delegate = [[GodotFullscreenDelegate alloc] init];
                    delegate->registry = current;
                    delegate->ad_id = ad_id;
                    current->ads[ad_id] = AdEntry{format, sdk_ad, delegate, ad_unit_id};
                }
            }
            if (ad_id != 0) {
                set_sdk_delegate(format, sdk_ad, delegate);
                emit_event(current, loader_id, ad_id, "loaded", with_request_id(Dictionary(), request_id));
            } else if (error != nil) {
                const Dictionary data = with_request_id(native_error(error, ad_unit_id), request_id);
                emit_event(current, loader_id, 0, "load_failed", data);
            } else {
                const String description = "Fullscreen ad load returned no result";
                const Dictionary data = plugin_error(description, ERR_INVALID_DATA, ad_unit_id);
                emit_event(current, loader_id, 0, "load_failed", with_request_id(data, request_id));
            }
        });
    } @catch (NSException *exception) {
        const String description = exception_description(exception, "Fullscreen ad load failed");
        const Dictionary data = plugin_error(description, FAILED, ad_unit_id);
        emit_event(registry, loader_id, 0, "load_failed", with_request_id(data, request_id));
    }
}

void perform_show(const std::shared_ptr<FullscreenRegistry> &registry, int64_t ad_id) {
    FullscreenFormat format = FullscreenFormat::Interstitial;
    id sdk_ad = nil;
    String ad_unit_id;
    UIViewController *host = godot_host();
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        const auto found = registry->ads.find(ad_id);
        if (found != registry->ads.end()) {
            AdEntry &entry = found->second;
            if (entry.is_presenting) return;
            format = entry.format;
            sdk_ad = entry.sdk_ad;
            ad_unit_id = entry.ad_unit_id;
            if (host != nil) entry.is_presenting = true;
        }
    }
    if (sdk_ad == nil) {
        emit_event(registry, 0, ad_id, "show_failed", plugin_error(AD_UNAVAILABLE, ERR_UNCONFIGURED, String()));
        return;
    }
    if (host == nil) {
        const Dictionary data = plugin_error(HOST_UNAVAILABLE, ERR_UNAVAILABLE, ad_unit_id, true);
        emit_event(registry, 0, ad_id, "show_failed", data);
        return;
    }
    @try {
        show_sdk_ad(format, sdk_ad, host);
    } @catch (NSException *exception) {
        finish(registry, ad_id);
        const String description = exception_description(exception, "Fullscreen ad show failed");
        emit_event(registry, 0, ad_id, "show_failed", plugin_error(description, FAILED, ad_unit_id));
    }
}
} // namespace

FullscreenAds::FullscreenAds(ObjectID receiver) : registry(std::make_shared<FullscreenRegistry>()) {
    registry->receiver = receiver;
}

FullscreenAds::~FullscreenAds() { invalidate(); }

int64_t FullscreenAds::create_loader(const String &format_name) {
    const auto format = format_from_wire(format_name);
    if (format.has_value() == false) return 0;
    std::lock_guard<std::mutex> guard(registry->mutex);
    if (registry->is_active == false) return 0;
    const int64_t id = ++registry->next_id;
    registry->loaders[id] = LoaderEntry{*format};
    return id;
}

Error FullscreenAds::load(int64_t loader_id, int64_t request_id, const Dictionary &request) {
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        if (registry->is_active == false || registry->loaders.count(loader_id) == 0) return ERR_UNCONFIGURED;
    }
    const auto state = registry;
    const Dictionary wire = request.duplicate(true);
    dispatch_async(dispatch_get_main_queue(), ^{ perform_load(state, loader_id, request_id, wire); });
    return OK;
}

void FullscreenAds::cancel_loading(int64_t loader_id) {
    const auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        FullscreenFormat format = FullscreenFormat::Interstitial;
        id sdk_loader = nil;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            const auto found = state->loaders.find(loader_id);
            if (found == state->loaders.end()) return;
            found->second.latest_request_id = 0;
            format = found->second.format;
            sdk_loader = found->second.sdk_loader;
        }
        if (sdk_loader != nil) cancel_sdk_loading(format, sdk_loader);
    });
}

void FullscreenAds::destroy_loader(int64_t loader_id) {
    const auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        std::optional<LoaderEntry> entry;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            const auto found = state->loaders.find(loader_id);
            if (found == state->loaders.end()) return;
            entry = found->second;
            state->loaders.erase(found);
        }
        if (entry->sdk_loader != nil) cancel_sdk_loading(entry->format, entry->sdk_loader);
    });
}

Error FullscreenAds::show(int64_t ad_id) {
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        if (registry->is_active == false || registry->ads.count(ad_id) == 0) return ERR_UNCONFIGURED;
    }
    const auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{ perform_show(state, ad_id); });
    return OK;
}

void FullscreenAds::destroy_ad(int64_t ad_id) {
    const auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        std::optional<AdEntry> entry;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            const auto found = state->ads.find(ad_id);
            if (found == state->ads.end()) return;
            if (found->second.is_presenting) {
                found->second.is_destroyed = true;
                return;
            }
            entry = found->second;
            state->ads.erase(found);
        }
        set_sdk_delegate(entry->format, entry->sdk_ad, nil);
    });
}

void FullscreenAds::invalidate() {
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        if (registry->is_active == false) return;
        registry->is_active = false;
        registry->receiver = ObjectID();
    }
    const auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        std::map<int64_t, LoaderEntry> loaders;
        std::map<int64_t, AdEntry> ads;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            loaders.swap(state->loaders);
            ads.swap(state->ads);
        }
        for (const auto &loader : loaders) {
            if (loader.second.sdk_loader != nil) cancel_sdk_loading(loader.second.format, loader.second.sdk_loader);
        }
        for (const auto &ad : ads) {
            if (ad.second.is_presenting == false) set_sdk_delegate(ad.second.format, ad.second.sdk_ad, nil);
        }
    });
}
} // namespace yandex_mobile_ads

@implementation GodotFullscreenDelegate
- (void)forward:(const char *)name data:(const Dictionary &)data {
    const auto current = registry.lock();
    if (current != nullptr) emit_event(current, 0, ad_id, name, data);
}

- (void)forwardImpression:(id<YMAImpressionData>)impression {
    Dictionary data;
    data["raw_data"] = impression == nil ? Variant() : Variant(to_godot(impression.rawData));
    [self forward:"impression" data:data];
}

- (void)forwardFailure:(NSError *)error {
    const auto current = registry.lock();
    if (current == nullptr) return;
    const String ad_unit_id = ad_unit_of(current, ad_id);
    finish(current, ad_id);
    emit_event(current, 0, ad_id, "show_failed", native_error(error, ad_unit_id));
}

- (void)forwardDismiss {
    const auto current = registry.lock();
    if (current == nullptr) return;
    finish(current, ad_id);
    emit_event(current, 0, ad_id, "dismissed");
}

- (void)interstitialAdDidShow:(YMAInterstitialAd *)ad { [self forward:"shown" data:Dictionary()]; }
- (void)interstitialAd:(YMAInterstitialAd *)ad didFailToShowWithError:(NSError *)error { [self forwardFailure:error]; }
- (void)interstitialAdDidDismiss:(YMAInterstitialAd *)ad { [self forwardDismiss]; }
- (void)interstitialAdDidClick:(YMAInterstitialAd *)ad { [self forward:"clicked" data:Dictionary()]; }
- (void)interstitialAd:(YMAInterstitialAd *)ad didTrackImpressionWithData:(id<YMAImpressionData>)data {
    [self forwardImpression:data];
}

- (void)rewardedAdDidShow:(YMARewardedAd *)ad { [self forward:"shown" data:Dictionary()]; }
- (void)rewardedAd:(YMARewardedAd *)ad didFailToShowWithError:(NSError *)error { [self forwardFailure:error]; }
- (void)rewardedAdDidDismiss:(YMARewardedAd *)ad { [self forwardDismiss]; }
- (void)rewardedAdDidClick:(YMARewardedAd *)ad { [self forward:"clicked" data:Dictionary()]; }
- (void)rewardedAd:(YMARewardedAd *)ad didTrackImpressionWithData:(id<YMAImpressionData>)data {
    [self forwardImpression:data];
}
- (void)rewardedAd:(YMARewardedAd *)ad didReward:(id<YMAReward>)reward {
    Dictionary data;
    data["amount"] = (int64_t)reward.amount;
    data["type"] = to_godot(reward.type);
    [self forward:"rewarded" data:data];
}

- (void)appOpenAdDidShow:(YMAAppOpenAd *)ad { [self forward:"shown" data:Dictionary()]; }
- (void)appOpenAd:(YMAAppOpenAd *)ad didFailToShowWithError:(NSError *)error { [self forwardFailure:error]; }
- (void)appOpenAdDidDismiss:(YMAAppOpenAd *)ad { [self forwardDismiss]; }
- (void)appOpenAdDidClick:(YMAAppOpenAd *)ad { [self forward:"clicked" data:Dictionary()]; }
- (void)appOpenAd:(YMAAppOpenAd *)ad didTrackImpressionWithData:(id<YMAImpressionData>)data {
    [self forwardImpression:data];
}
@end
