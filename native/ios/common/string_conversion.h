#pragma once
#import <Foundation/Foundation.h>
#include "core/string/ustring.h"

namespace yandex_mobile_ads {
inline String to_godot(NSString *value) {
    return value == nil ? String() : String::utf8(value.UTF8String);
}
} // namespace yandex_mobile_ads
