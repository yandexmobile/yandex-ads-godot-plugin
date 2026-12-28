#pragma once

#include "core/variant/dictionary.h"
@class YMAAdRequest;

namespace yandex_mobile_ads {
YMAAdRequest *build_ad_request(const Dictionary &wire);
}
