#import <Foundation/Foundation.h>
@import YandexMobileAds;

#include "yandex_mobile_ads.h"
#include "banner/banner_bridge.h"
#include "fullscreen/fullscreen_ads.h"
#include "lifecycle/ios_foreground_cycle.h"
#include "core/config/engine.h"
#include "core/error/error_macros.h"
#include "core/object/class_db.h"
#include "core/object/message_queue.h"

#include <memory>
#include <mutex>

namespace {

struct CompletionContext {
    std::mutex mutex;
    bool active = true;
    bool initialized = false;
    ObjectID object_id;
};

class YandexMobileAdsBridge : public Object {
    GDCLASS(YandexMobileAdsBridge, Object);

    std::shared_ptr<CompletionContext> completion_context;
    std::unique_ptr<YandexBannerBridge> banners;
    yandex_mobile_ads::FullscreenAds fullscreen;
    std::shared_ptr<yandex_mobile_ads::IosForegroundCycle> foreground_cycle;

    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("initialize"), &YandexMobileAdsBridge::initialize);
        ClassDB::bind_method(D_METHOD("set_user_consent", "value"), &YandexMobileAdsBridge::set_user_consent);
        ClassDB::bind_method(D_METHOD("set_location_tracking", "enabled"),
                             &YandexMobileAdsBridge::set_location_tracking);
        ClassDB::bind_method(D_METHOD("set_age_restricted", "restricted"), &YandexMobileAdsBridge::set_age_restricted);
        ClassDB::bind_method(D_METHOD("enable_logging"), &YandexMobileAdsBridge::enable_logging);
        ClassDB::bind_method(D_METHOD("enable_debug_error_indicator"),
                             &YandexMobileAdsBridge::enable_debug_error_indicator);
        ClassDB::bind_method(D_METHOD("show_debug_panel"), &YandexMobileAdsBridge::show_debug_panel);
        ClassDB::bind_method(D_METHOD("set_automatic_audio_session_management", "enabled"), &YandexMobileAdsBridge::set_automatic_audio_session_management);
        ClassDB::bind_method(D_METHOD("_deliver_initialization_completed"), &YandexMobileAdsBridge::_deliver_initialization_completed);
        ClassDB::bind_method(D_METHOD("is_initialized"), &YandexMobileAdsBridge::is_initialized);
        ClassDB::bind_method(D_METHOD("fullscreen_create_loader", "format"), &YandexMobileAdsBridge::fullscreen_create_loader);
        ClassDB::bind_method(D_METHOD("fullscreen_load", "loader_id", "request_id", "request"), &YandexMobileAdsBridge::fullscreen_load);
        ClassDB::bind_method(D_METHOD("fullscreen_cancel_loading", "loader_id"), &YandexMobileAdsBridge::fullscreen_cancel_loading);
        ClassDB::bind_method(D_METHOD("fullscreen_destroy_loader", "loader_id"), &YandexMobileAdsBridge::fullscreen_destroy_loader);
        ClassDB::bind_method(D_METHOD("fullscreen_show", "ad_id"), &YandexMobileAdsBridge::fullscreen_show);
        ClassDB::bind_method(D_METHOD("fullscreen_destroy_ad", "ad_id"), &YandexMobileAdsBridge::fullscreen_destroy_ad);
        ClassDB::bind_method(D_METHOD("_deliver_fullscreen_event", "loader_id", "ad_id", "event", "data"), &YandexMobileAdsBridge::_deliver_fullscreen_event);
        ADD_SIGNAL(MethodInfo("fullscreen_event", PropertyInfo(Variant::INT, "loader_id"), PropertyInfo(Variant::INT, "ad_id"), PropertyInfo(Variant::STRING, "event"), PropertyInfo(Variant::DICTIONARY, "data")));
        ClassDB::bind_method(D_METHOD("banner_load", "id", "generation", "request", "size", "position", "visible"),
                             &YandexMobileAdsBridge::banner_load);
        ClassDB::bind_method(D_METHOD("banner_set_position", "id", "generation", "position"),
                             &YandexMobileAdsBridge::banner_set_position);
        ClassDB::bind_method(D_METHOD("banner_set_visible", "id", "generation", "visible"),
                             &YandexMobileAdsBridge::banner_set_visible);
        ClassDB::bind_method(D_METHOD("banner_dispose", "id", "generation"), &YandexMobileAdsBridge::banner_dispose);
        ClassDB::bind_method(D_METHOD("_deliver_banner_event", "id", "generation", "event", "data"),
                             &YandexMobileAdsBridge::_deliver_banner_event);
        ADD_SIGNAL(MethodInfo("banner_event", PropertyInfo(Variant::STRING, "id"),
                              PropertyInfo(Variant::INT, "generation"), PropertyInfo(Variant::STRING, "event"),
                              PropertyInfo(Variant::DICTIONARY, "data")));
        ClassDB::bind_method(D_METHOD("_deliver_ios_foreground_after_background", "background_started_at_usec"),
                             &YandexMobileAdsBridge::_deliver_ios_foreground_after_background);
        ADD_SIGNAL(MethodInfo("_ios_foreground_after_background",
                              PropertyInfo(Variant::INT, "background_started_at_usec")));
        ADD_SIGNAL(MethodInfo("initialization_completed"));
    }

public:
    YandexMobileAdsBridge() : completion_context(std::make_shared<CompletionContext>()), fullscreen(get_instance_id()) {
        completion_context->object_id = get_instance_id();
        banners = std::make_unique<YandexBannerBridge>(get_instance_id());
        foreground_cycle = yandex_mobile_ads::IosForegroundCycle::create(get_instance_id());
    }

    bool is_initialized() const {
        std::lock_guard<std::mutex> guard(completion_context->mutex);
        return completion_context->active && completion_context->initialized;
    }

    int64_t fullscreen_create_loader(const String &format) { return fullscreen.create_loader(format); }
    Error fullscreen_load(int64_t loader_id, int64_t request_id, const Dictionary &request) {
        return fullscreen.load(loader_id, request_id, request);
    }
    void fullscreen_cancel_loading(int64_t loader_id) { fullscreen.cancel_loading(loader_id); }
    void fullscreen_destroy_loader(int64_t loader_id) { fullscreen.destroy_loader(loader_id); }
    Error fullscreen_show(int64_t ad_id) { return fullscreen.show(ad_id); }
    void fullscreen_destroy_ad(int64_t ad_id) { fullscreen.destroy_ad(ad_id); }
    void _deliver_fullscreen_event(int64_t loader_id, int64_t ad_id, const String &event, const Dictionary &data) {
        emit_signal(SNAME("fullscreen_event"), loader_id, ad_id, event, data);
    }

    void _deliver_ios_foreground_after_background(int64_t background_started_at_usec) {
        if (foreground_cycle->take_foreground_event(background_started_at_usec)) {
            emit_signal(SNAME("_ios_foreground_after_background"), background_started_at_usec);
        }
    }

    Error initialize() {
        const std::shared_ptr<CompletionContext> context = completion_context;
        {
            std::lock_guard<std::mutex> guard(context->mutex);
            if (!context->active) {
                return ERR_UNAVAILABLE;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            {
                std::lock_guard<std::mutex> guard(context->mutex);
                if (!context->active) {
                    return;
                }
            }
            [YMAYandexAds initializeSDKWithCompletionHandler:^{
                std::lock_guard<std::mutex> guard(context->mutex);
                if (!context->active) {
                    return;
                }
                context->initialized = true;
                CallQueue *queue = MessageQueue::get_main_singleton();
                if (queue == nullptr) {
                    ERR_PRINT("YandexMobileAds completion could not reach the Godot message queue");
                    return;
                }
                const Error error =
                    queue->push_call(context->object_id, StringName("_deliver_initialization_completed"));
                if (error != OK) {
                    ERR_PRINT("YandexMobileAds completion could not be queued for Godot");
                }
            }];
        });
        return OK;
    }

    Error set_user_consent(bool value) {
        return enqueue_setting(^{
            [YMAYandexAds setUserConsent:value];
        });
    }

    Error set_location_tracking(bool enabled) {
        return enqueue_setting(^{
            [YMAYandexAds setLocationTracking:enabled];
        });
    }

    Error set_age_restricted(bool restricted) {
        return enqueue_setting(^{
            [YMAYandexAds setAgeRestricted:restricted];
        });
    }

    Error enable_logging() {
        return enqueue_setting(^{
            [YMAYandexAds enableLogging];
        });
    }

    Error enable_debug_error_indicator() {
        return enqueue_setting(^{
            const NSUInteger device_types = [YMADeviceType hardware].rawValue | [YMADeviceType simulator].rawValue;
            [YMAYandexAds
                enableVisibilityErrorIndicatorForDeviceType:[[YMADeviceType alloc] initWithRawValue:device_types]];
        });
    }

    Error show_debug_panel() {
        return enqueue_setting(^{
            [YMAYandexAds showDebugPanel];
        });
    }

    Error set_automatic_audio_session_management(bool enabled) {
        return enqueue_setting(^{
            [[YMAYandexAds audioSessionManager] setIsAutomaticallyManaged:enabled];
        });
    }

    Error enqueue_setting(dispatch_block_t action) {
        const std::shared_ptr<CompletionContext> context = completion_context;
        {
            std::lock_guard<std::mutex> guard(context->mutex);
            if (!context->active) {
                return ERR_UNAVAILABLE;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            {
                std::lock_guard<std::mutex> guard(context->mutex);
                if (!context->active) {
                    return;
                }
            }
            action();
        });
        return OK;
    }

    Error banner_load(String id, int64_t generation, Dictionary request, Dictionary size, int position, bool visible) {
        return banners->load(id, generation, request, size, position, visible);
    }
    void banner_set_position(String id, int64_t generation, int position) {
        banners->set_position(id, generation, position);
    }
    void banner_set_visible(String id, int64_t generation, bool visible) {
        banners->set_visible(id, generation, visible);
    }
    void banner_dispose(String id, int64_t generation) {
        banners->dispose(id, generation);
    }
    void _deliver_banner_event(String id, int64_t generation, String event, Dictionary data) {
        emit_signal(SNAME("banner_event"), id, generation, event, data);
    }

    void invalidate() {
        {
            std::lock_guard<std::mutex> guard(completion_context->mutex);
            completion_context->active = false;
            completion_context->object_id = ObjectID();
        }
        foreground_cycle->invalidate();
        fullscreen.invalidate();
        banners->shutdown();
    }

    void _deliver_initialization_completed() {
        banners->initialized();
        emit_signal(SNAME("initialization_completed"));
    }
};

YandexMobileAdsBridge *bridge_singleton = nullptr;
} // namespace

void yandex_mobile_ads_init() {
    bridge_singleton = memnew(YandexMobileAdsBridge);
    Engine::get_singleton()->add_singleton(Engine::Singleton("YandexMobileAds", bridge_singleton));
}

void yandex_mobile_ads_deinit() {
    if (bridge_singleton != nullptr) {
        bridge_singleton->invalidate();
        Engine::get_singleton()->remove_singleton("YandexMobileAds");
        memdelete(bridge_singleton);
        bridge_singleton = nullptr;
    }
}
