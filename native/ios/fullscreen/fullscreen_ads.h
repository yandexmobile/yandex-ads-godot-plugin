#pragma once
#include "core/error/error_list.h"
#include "core/object/object_id.h"
#include "core/string/ustring.h"
#include "core/variant/dictionary.h"
#include <memory>

namespace yandex_mobile_ads {
struct FullscreenRegistry;

// Native registry of fullscreen loaders and loaded ads, shared by all fullscreen formats.
// Godot calls only read the maps or add a loader under the registry mutex; every SDK call runs on the main queue.
// A loaded ad stays registered until its terminal SDK callback or an explicit destroy.
class FullscreenAds {
    std::shared_ptr<FullscreenRegistry> registry;

public:
    explicit FullscreenAds(ObjectID receiver);
    ~FullscreenAds();
    int64_t create_loader(const String &format);
    Error load(int64_t loader_id, int64_t request_id, const Dictionary &request);
    void cancel_loading(int64_t loader_id);
    void destroy_loader(int64_t loader_id);
    Error show(int64_t ad_id);
    void destroy_ad(int64_t ad_id);
    void invalidate();
};
} // namespace yandex_mobile_ads
