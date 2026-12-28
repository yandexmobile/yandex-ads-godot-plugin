#pragma once
#include "core/error/error_list.h"
#include "core/object/object_id.h"
#include "core/string/ustring.h"
#include "core/variant/dictionary.h"
#include <memory>

struct YandexBannerRegistry;
class YandexBannerBridge {
    std::shared_ptr<YandexBannerRegistry> registry;

  public:
    explicit YandexBannerBridge(ObjectID object_id);
    ~YandexBannerBridge();
    void initialized();
    Error load(String id, int64_t generation, Dictionary request, Dictionary size, int position, bool visible);
    void set_position(String id, int64_t generation, int position);
    void set_visible(String id, int64_t generation, bool visible);
    void dispose(String id, int64_t generation);
    void shutdown();
};
