#ifndef YANDEX_MOBILE_ADS_IOS_FOREGROUND_CYCLE_H
#define YANDEX_MOBILE_ADS_IOS_FOREGROUND_CYCLE_H

#include "core/object/object_id.h"

#include <cstdint>
#include <memory>
#include <mutex>

@class NSArray;
@class NSNotification;
@class UIWindowScene;

namespace yandex_mobile_ads {

class IosForegroundCycle {
public:
    static std::shared_ptr<IosForegroundCycle> create(ObjectID receiver);
    explicit IosForegroundCycle(ObjectID receiver);
    ~IosForegroundCycle();

    bool take_foreground_event(int64_t timestamp);
    void invalidate();

private:
    void observe(const std::shared_ptr<IosForegroundCycle> &state);
    void on_lifecycle_notification(NSNotification *notification);

    std::mutex mutex;
    ObjectID receiver;
    bool active = true;
    NSArray *lifecycle_observers = nullptr;
    __weak UIWindowScene *lifecycle_scene = nullptr;
    int64_t background_at = -1;
    int64_t pending_foreground_at = -1;
};

} // namespace yandex_mobile_ads

#endif
