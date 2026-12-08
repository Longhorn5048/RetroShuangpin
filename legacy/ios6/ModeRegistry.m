#import "ModeRegistry.h"

static const RS6Mode Modes[] = {
    {@"org.retroshuangpin.microsoft.hans", @"微软双拼（简体）", @"zh-Hans", @"microsoft", @";"},
    {@"org.retroshuangpin.microsoft.hant", @"微軟雙拼（繁體）", @"zh-Hant", @"microsoft", @";"},
    {@"org.retroshuangpin.flypy.hans", @"小鹤双拼（简体）", @"zh-Hans", @"flypy", @"k"},
    {@"org.retroshuangpin.flypy.hant", @"小鶴雙拼（繁體）", @"zh-Hant", @"flypy", @"k"},
    {@"org.retroshuangpin.ziranma.hans", @"自然码双拼（简体）", @"zh-Hans", @"ziranma", @"y"},
    {@"org.retroshuangpin.ziranma.hant", @"自然碼雙拼（繁體）", @"zh-Hant", @"ziranma", @"y"},
    {@"org.retroshuangpin.sogou.hans", @"搜狗双拼（简体）", @"zh-Hans", @"sogou", @";"},
    {@"org.retroshuangpin.sogou.hant", @"搜狗雙拼（繁體）", @"zh-Hant", @"sogou", @";"},
};

static NSString *ModeBase(id identifier);

const RS6Mode *RS6FindMode(NSString *identifier) {
    NSString *base = ModeBase(identifier);
    if (!base) return NULL;
    for (NSUInteger index = 0; index < sizeof(Modes) / sizeof(Modes[0]); index++) {
        if ([base isEqualToString:Modes[index].identifier]) return &Modes[index];
    }
    return NULL;
}

NSArray *RS6SupportedModes(NSArray *stock) {
    if (![stock isKindOfClass:[NSArray class]] || ![stock count]) return stock;
    NSMutableArray *result = [NSMutableArray arrayWithArray:stock];
    for (NSUInteger index = 0; index < sizeof(Modes) / sizeof(Modes[0]); index++) {
        if (![result containsObject:Modes[index].identifier]) [result addObject:Modes[index].identifier];
    }
    return result;
}

NSArray *RS6LanguageModes(NSArray *stock, NSString *language) {
    if (![language isKindOfClass:[NSString class]]) return stock;
    NSString *tag = [[language stringByReplacingOccurrencesOfString:@"_" withString:@"-"] lowercaseString];
    BOOL allChinese = [tag isEqualToString:@"zh"];
    BOOL simplified = [tag hasPrefix:@"zh-hans"] || [tag isEqualToString:@"zh-cn"] || [tag isEqualToString:@"zh-sg"];
    BOOL traditional = [tag hasPrefix:@"zh-hant"] || [tag isEqualToString:@"zh-tw"] || [tag isEqualToString:@"zh-hk"] || [tag isEqualToString:@"zh-mo"];
    if (!allChinese && !simplified && !traditional) return stock;

    NSMutableArray *result = [NSMutableArray arrayWithArray:stock ?: [NSArray array]];
    for (NSUInteger i = 0; i < sizeof(Modes) / sizeof(Modes[0]); i++) {
        BOOL matches = [Modes[i].language isEqualToString:@"zh-Hans"] ? simplified : traditional;
        if ((allChinese || matches) && ![result containsObject:Modes[i].identifier]) {
            [result addObject:Modes[i].identifier];
        }
    }
    return result;
}

static NSString *ModeBase(id identifier) {
    if (![identifier isKindOfClass:[NSString class]]) return nil;
    NSRange suffix = [identifier rangeOfString:@"@"];
    return suffix.location == NSNotFound ? identifier : [identifier substringToIndex:suffix.location];
}

static BOOL IsSupported(NSString *candidate, NSArray *supported) {
    NSString *base = ModeBase(candidate);
    for (id identifier in supported) {
        if ([base isEqualToString:ModeBase(identifier)]) return YES;
    }
    return NO;
}

NSString *RS6AdjacentMode(NSArray *enabled, NSString *current, NSArray *supported) {
    if (![enabled isKindOfClass:[NSArray class]] || ![supported isKindOfClass:[NSArray class]]) return nil;
    NSUInteger count = [enabled count];
    NSUInteger index = current ? [enabled indexOfObject:current] : NSNotFound;
    NSString *currentBase = ModeBase(current);
    if (index == NSNotFound && currentBase) {
        for (NSUInteger i = 0; i < count; i++) {
            if ([currentBase isEqualToString:ModeBase([enabled objectAtIndex:i])]) {
                index = i;
                break;
            }
        }
    }
    NSUInteger start = index == NSNotFound ? 0 : index + 1;
    for (NSUInteger offset = 0; offset < count; offset++) {
        id candidate = [enabled objectAtIndex:(start + offset) % count];
        if ([candidate isKindOfClass:[NSString class]] && ![ModeBase(candidate) isEqualToString:currentBase] && IsSupported(candidate, supported)) {
            return candidate;
        }
    }
    return nil;
}
