#import "../legacy/ios6/ModeRegistry.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        NSArray *apple = [NSArray arrayWithObjects:@"en_US", @"zh_Hans-Pinyin", nil];
        NSArray *supported = RS6SupportedModes(apple);
        NSString *hans = @"org.retroshuangpin.microsoft.hans";
        NSString *hant = @"org.retroshuangpin.microsoft.hant";
        assert([supported count] == 10);
        assert([[supported subarrayWithRange:NSMakeRange(0, 2)] isEqualToArray:apple]);
        assert([[RS6SupportedModes(supported) subarrayWithRange:NSMakeRange(0, 10)] isEqualToArray:supported]);
        assert([RS6FindMode(hans)->language isEqualToString:@"zh-Hans"]);
        assert([RS6FindMode(hant)->language isEqualToString:@"zh-Hant"]);
        assert([RS6FindMode(hant)->ingKey isEqualToString:@";"]);
        assert(RS6FindMode([hant stringByAppendingString:@"@sw=QWERTY"]) == RS6FindMode(hant));
        assert(RS6FindMode(@"en_US") == NULL);
        assert(RS6FindMode((id)[NSNumber numberWithInt:1]) == NULL);
        assert([RS6LanguageModes(nil, @"zh_CN") count] == 4);
        assert([RS6LanguageModes(nil, @"zh-Hant-TW") containsObject:hant]);
        assert(![RS6LanguageModes(nil, @"zh-Hant-TW") containsObject:hans]);
        assert(RS6LanguageModes(apple, @"en") == apple);
        NSArray *enabled = [NSArray arrayWithObjects:@"en_US@sw=QWERTY", @"stale-mode", hans, hant, @"zh_Hans-Pinyin", nil];
        assert([RS6AdjacentMode(enabled, @"en_US", supported) isEqualToString:hans]);
        assert([RS6AdjacentMode(enabled, hans, supported) isEqualToString:hant]);
        assert([RS6AdjacentMode(enabled, hant, supported) isEqualToString:@"zh_Hans-Pinyin"]);
        assert([RS6AdjacentMode(enabled, @"zh_Hans-Pinyin", supported) isEqualToString:@"en_US@sw=QWERTY"]);
        assert(RS6AdjacentMode([NSArray arrayWithObject:hans], hans, supported) == nil);
        assert(RS6AdjacentMode(apple, @"en_US", supported) == [apple lastObject]);
    }
    return 0;
}
