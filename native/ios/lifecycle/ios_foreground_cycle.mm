#import <UIKit/UIKit.h>
#include "ios_foreground_cycle.h"
#include "core/object/message_queue.h"
#include "core/os/os.h"
#include "servers/display/display_server.h"

namespace yandex_mobile_ads {

namespace {

UIWindowScene *current_host_scene() {
    DisplayServer *display = DisplayServer::get_singleton();
    if (!display) return nil;
    const auto handle = display->window_get_native_handle(DisplayServerEnums::WINDOW_HANDLE);
    UIViewController *host = (__bridge UIViewController *)(void *)handle;
    return host.isViewLoaded ? host.view.window.windowScene : nil;
}

} // namespace

std::shared_ptr<IosForegroundCycle> IosForegroundCycle::create(ObjectID receiver) {
    auto state = std::make_shared<IosForegroundCycle>(receiver);
    state->observe(state);
    return state;
}

IosForegroundCycle::IosForegroundCycle(ObjectID receiver) : receiver(receiver) {}

IosForegroundCycle::~IosForegroundCycle() {
    invalidate();
}

void IosForegroundCycle::observe(const std::shared_ptr<IosForegroundCycle> &state) {
    const std::weak_ptr<IosForegroundCycle> weak_state = state;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSMutableArray *observers = [NSMutableArray array];
    for (NSNotificationName name in @[
            UIApplicationWillResignActiveNotification,
            UISceneDidEnterBackgroundNotification,
            UISceneDidActivateNotification,
            UIApplicationDidBecomeActiveNotification,
            UISceneDidDisconnectNotification,
            UISceneWillDeactivateNotification,
    ]) {
        id observer = [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *notification) {
            if (auto current = weak_state.lock()) {
                current->on_lifecycle_notification(notification);
            }
        }];
        [observers addObject:observer];
    }
    lifecycle_observers = [observers copy];
}

void IosForegroundCycle::on_lifecycle_notification(NSNotification *notification) {
    std::lock_guard<std::mutex> guard(mutex);
    if (!active) return;

    NSNotificationName name = notification.name;
    if ([name isEqualToString:UIApplicationWillResignActiveNotification]) {
        pending_foreground_at = -1;
        return;
    }
    if ([name isEqualToString:UISceneWillDeactivateNotification]) {
        if (notification.object == lifecycle_scene) {
            pending_foreground_at = -1;
        }
        return;
    }
    if ([name isEqualToString:UISceneDidDisconnectNotification]) {
        if (notification.object == lifecycle_scene) {
            lifecycle_scene = nil;
            background_at = -1;
            pending_foreground_at = -1;
        }
        return;
    }

    UIWindowScene *scene = current_host_scene();
    if (scene != lifecycle_scene) {
        lifecycle_scene = nil;
        background_at = -1;
        pending_foreground_at = -1;
    }
    if (scene == nil) return;

    if ([name isEqualToString:UISceneDidEnterBackgroundNotification]) {
        if (notification.object == scene && background_at < 0) {
            lifecycle_scene = scene;
            background_at = static_cast<int64_t>(OS::get_singleton()->get_ticks_usec());
            pending_foreground_at = -1;
        }
        return;
    }
    if ([name isEqualToString:UISceneDidActivateNotification] && notification.object != scene) return;
    if (background_at < 0 || UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
            scene.activationState != UISceneActivationStateForegroundActive) {
        return;
    }

    const int64_t timestamp = background_at;
    background_at = -1;
    if (CallQueue *queue = MessageQueue::get_main_singleton()) {
        if (queue->push_call(receiver, StringName("_deliver_ios_foreground_after_background"), timestamp) == OK) {
            pending_foreground_at = timestamp;
        }
    }
}

bool IosForegroundCycle::take_foreground_event(int64_t timestamp) {
    std::lock_guard<std::mutex> guard(mutex);
    if (!active || pending_foreground_at < 0 || pending_foreground_at != timestamp) {
        return false;
    }
    pending_foreground_at = -1;

    // The iOS Godot main loop drains this call on the UIKit run loop.
    if (!NSThread.isMainThread) return false;
    UIWindowScene *scene = current_host_scene();
    return scene != nil && scene == lifecycle_scene &&
            scene.activationState == UISceneActivationStateForegroundActive &&
            UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

void IosForegroundCycle::invalidate() {
    NSArray *observers = nil;
    {
        std::lock_guard<std::mutex> guard(mutex);
        observers = lifecycle_observers;
        lifecycle_observers = nil;
        lifecycle_scene = nil;
        background_at = -1;
        pending_foreground_at = -1;
        active = false;
        receiver = ObjectID();
    }
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (id observer in observers) {
        [center removeObserver:observer];
    }
}

} // namespace yandex_mobile_ads
