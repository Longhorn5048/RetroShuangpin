#import <UIKit/UIKit.h>

UIView *RSCreateKeyboardView(id<UIKeyInput> editor, BOOL traditional,
                            NSString *dictionaryPath, NSString *ingKey,
                            SEL switchKeyboard) NS_RETURNS_RETAINED;
