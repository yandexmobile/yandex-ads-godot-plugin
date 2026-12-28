#import "banner_bridge.h"
#import "banner_ad.h"
#include "core/object/message_queue.h"
#include "servers/display/display_server.h"
#include <cmath>
#include <map>
#include <mutex>

struct YandexBannerRegistry {
    // Admission may precede the UIKit queue. Never call SDK/Godot under this lock.
    std::mutex mutex;
    bool active = true;
    bool initialized = false;
    ObjectID object_id;
    std::map<String, __strong YMABannerAd *> owners;
    __weak UIView *render;
    __weak UIViewController *controller;
    __strong YMABannerCarrier *carrier;
};

bool banner_current(YMABannerAd *ad) {
    auto state = ad->registry.lock();
    if (!state)
        return false;
    std::lock_guard<std::mutex> guard(state->mutex);
    auto found = state->owners.find(ad->instance_id);
    return state->active && found != state->owners.end() && found->second == ad;
}
void banner_send(YMABannerAd *ad, const String &type, const Dictionary &data, bool terminal) {
    auto state = ad->registry.lock();
    if (!state)
        return;
    ObjectID object_id;
    {
        std::lock_guard<std::mutex> guard(state->mutex);
        auto found = state->owners.find(ad->instance_id);
        if (!state->active || found == state->owners.end() || found->second != ad)
            return;
        if (terminal)
            state->owners.erase(found);
        object_id = state->object_id;
    }
    CallQueue *queue = MessageQueue::get_main_singleton();
    if (queue)
        queue->push_call(object_id, StringName("_deliver_banner_event"), ad->instance_id, ad->generation, type, data);
}

bool banner_host_present(YMABannerAd *ad) {
    auto state = ad->registry.lock();
    if (!state || !state->render || !state->controller || ad.carrier != state->carrier ||
        state->controller.view != state->render || state->carrier.superview != state->render)
        return false;
    DisplayServer *display = DisplayServer::get_singleton();
    return display &&
        (__bridge void *)state->render == (void *)display->window_get_native_handle(DisplayServerEnums::WINDOW_VIEW) &&
        (__bridge void *)state->controller == (void *)display->window_get_native_handle(DisplayServerEnums::WINDOW_HANDLE);
}
bool banner_host_available(YMABannerAd *ad) {
    auto state = ad->registry.lock();
    return state && banner_host_present(ad) && state->render.window &&
        state->carrier.window == state->render.window;
}
namespace {
void release_host(const std::shared_ptr<YandexBannerRegistry> &state) {
    state->carrier.changed = nil;
    [state->carrier removeFromSuperview];
    state->carrier = nil;
    state->render = nil;
    state->controller = nil;
}
void capture_host(const std::shared_ptr<YandexBannerRegistry> &state, UIView *render, UIViewController *controller) {
    if (state->render == render && state->controller == controller)
        return;
    release_host(state);
    state->render = render;
    state->controller = controller;
    if (render && controller) {
        state->carrier = [[YMABannerCarrier alloc] initWithFrame:render.bounds];
        state->carrier.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        std::weak_ptr<YandexBannerRegistry> weakState = state;
        state->carrier.changed = ^{
            auto current = weakState.lock();
            if (!current)
                return;
            std::map<String, __strong YMABannerAd *> owners;
            {
                std::lock_guard<std::mutex> guard(current->mutex);
                owners = current->owners;
            }
            for (const auto &entry : owners)
                [entry.second apply];
        };
        [render addSubview:state->carrier];
    }
    std::map<String, __strong YMABannerAd *> owners;
    {
        std::lock_guard<std::mutex> guard(state->mutex);
        owners = state->owners;
    }
    for (const auto &entry : owners)
        [entry.second apply];
}
}
YandexBannerBridge::YandexBannerBridge(ObjectID object_id) : registry(std::make_shared<YandexBannerRegistry>()) {
    registry->object_id = object_id;
}
YandexBannerBridge::~YandexBannerBridge() {
    shutdown();
}
void YandexBannerBridge::initialized() {
    std::lock_guard<std::mutex> guard(registry->mutex);
    registry->initialized = true;
}
Error YandexBannerBridge::load(String id, int64_t generation, Dictionary request, Dictionary size,
                              int position, bool visible) {
    String mode = size.get("mode", "");
    double width = size.get("width", 0.0);
    double height = size.get("max_height", 0.0);
    if (id.is_empty() || position < 0 || position > 1 || (mode != "sticky" && mode != "inline") ||
        !std::isfinite(width) || width < 1 || width > INT_MAX ||
        (mode == "inline" && (!std::isfinite(height) || height < 1 || height > INT_MAX)))
        return ERR_INVALID_PARAMETER;
    auto state = registry;
    YMABannerAd *ad = [YMABannerAd new];
    ad->registry = state;
    ad->instance_id = id;
    ad->generation = generation;
    ad.position = position;
    ad.visible = visible;
    YMABannerAd *previous;
    {
        std::lock_guard<std::mutex> guard(state->mutex);
        if (!state->active)
            return ERR_UNAVAILABLE;
        if (!state->initialized)
            return ERR_UNCONFIGURED;
        auto found = state->owners.find(id);
        previous = found == state->owners.end() ? nil : found->second;
        state->owners[id] = ad;
    }
    DisplayServer *display = DisplayServer::get_singleton();
    UIView *render = display
        ? (__bridge UIView *)(void *)display->window_get_native_handle(DisplayServerEnums::WINDOW_VIEW) : nil;
    UIViewController *controller = display
        ? (__bridge UIViewController *)(void *)display->window_get_native_handle(DisplayServerEnums::WINDOW_HANDLE) : nil;
    Dictionary snapshot = request.duplicate(true);
    Dictionary size_snapshot = size.duplicate(true);
    dispatch_async(dispatch_get_main_queue(), ^{
        [previous dispose];
        if (!banner_current(ad))
            return;
        capture_host(state, render, controller);
        [ad load:snapshot size:size_snapshot carrier:state->carrier];
    });
    return OK;
}
void YandexBannerBridge::set_position(String id, int64_t generation, int position) {
    if (position < 0 || position > 1)
        return;
    auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        YMABannerAd *ad;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            auto found = state->owners.find(id);
            ad = found == state->owners.end() ? nil : found->second;
        }
        if (ad && ad->generation == generation && banner_current(ad)) {
            ad.position = position;
            [ad apply];
        }
    });
}
void YandexBannerBridge::set_visible(String id, int64_t generation, bool visible) {
    auto state = registry;
    dispatch_async(dispatch_get_main_queue(), ^{
        YMABannerAd *ad;
        {
            std::lock_guard<std::mutex> guard(state->mutex);
            auto found = state->owners.find(id);
            ad = found == state->owners.end() ? nil : found->second;
        }
        if (ad && ad->generation == generation && banner_current(ad)) {
            ad.visible = visible;
            [ad apply];
        }
    });
}
void YandexBannerBridge::dispose(String id, int64_t generation) {
    YMABannerAd *ad;
    {
        std::lock_guard<std::mutex> guard(registry->mutex);
        auto found = registry->owners.find(id);
        if (found == registry->owners.end() || found->second->generation != generation)
            return;
        ad = found->second;
        registry->owners.erase(found);
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [ad dispose]; });
}
void YandexBannerBridge::shutdown() {
    auto state = registry;
    std::map<String, __strong YMABannerAd *> owners;
    {
        std::lock_guard<std::mutex> guard(state->mutex);
        if (!state->active)
            return;
        state->active = false;
        owners.swap(state->owners);
        state->object_id = ObjectID();
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        state->carrier.changed = nil;
        for (const auto &entry : owners)
            [entry.second dispose];
        release_host(state);
    });
}
