#import <Foundation/Foundation.h>

typedef struct {
    NSString *identifier;
    NSString *name;
    NSString *language;
    NSString *dictionary;
    NSString *ingKey;
} RS6Mode;

const RS6Mode *RS6FindMode(NSString *identifier);
NSArray *RS6SupportedModes(NSArray *stock);
NSArray *RS6LanguageModes(NSArray *stock, NSString *language);
NSString *RS6AdjacentMode(NSArray *enabled, NSString *current, NSArray *supported);
