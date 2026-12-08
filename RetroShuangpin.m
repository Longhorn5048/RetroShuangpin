#import "RetroShuangpin.h"
#import <QuartzCore/QuartzCore.h>
#include <sqlite3.h>

static const NSUInteger MaximumCodeLength = 16;

static NSArray *RSCandidates(sqlite3 *database, NSString *code, BOOL traditional) {
    if (!database) return [NSArray array];

    const char *sql = traditional
        ? "SELECT traditional FROM entries WHERE code=? GROUP BY traditional ORDER BY MIN(rank),traditional LIMIT 36"
        : "SELECT simplified FROM entries WHERE code=? GROUP BY simplified ORDER BY MIN(rank),simplified LIMIT 36";
    NSMutableArray *results = [NSMutableArray array];
    sqlite3_stmt *statement = NULL;
    if (sqlite3_prepare_v2(database, sql, -1, &statement, NULL) == SQLITE_OK) {
        sqlite3_bind_text(statement, 1, [code UTF8String], -1, SQLITE_TRANSIENT);
        while (sqlite3_step(statement) == SQLITE_ROW) {
            const unsigned char *value = sqlite3_column_text(statement, 0);
            if (value) [results addObject:[NSString stringWithUTF8String:(const char *)value]];
        }
    }
    sqlite3_finalize(statement);
    return results;
}

@interface RSKeyboard : UIView {
    id<UIKeyInput> _editor;
    sqlite3 *_database;
    NSString *_ingKey;
    NSMutableString *_code;
    UILabel *_preedit;
    UIScrollView *_candidateStrip;
    NSMutableArray *_rows;
    NSArray *_candidates;
    NSUInteger _candidateCodeLength;
    BOOL _traditional;
    BOOL _retro;
}
- (id)initWithEditor:(id<UIKeyInput>)editor traditional:(BOOL)traditional
      dictionaryPath:(NSString *)dictionaryPath ingKey:(NSString *)ingKey
      switchKeyboard:(SEL)switchKeyboard;
@end

@implementation RSKeyboard

- (UIButton *)keyWithTitle:(NSString *)title selector:(SEL)selector actionKey:(BOOL)action {
    UIButton *key = [UIButton buttonWithType:UIButtonTypeCustom];
    key.titleLabel.font = [UIFont boldSystemFontOfSize:action ? 15 : 21];
    [key setTitle:title forState:UIControlStateNormal];
    [key setTitleColor:[UIColor colorWithRed:0.13 green:0.24 blue:0.22 alpha:1] forState:UIControlStateNormal];
    [key setTitleColor:[UIColor colorWithRed:0.20 green:0.44 blue:0.39 alpha:1] forState:UIControlStateHighlighted];
    UIColor *base = action ? [UIColor colorWithRed:0.77 green:0.88 blue:0.83 alpha:1]
                          : [UIColor colorWithRed:0.98 green:0.97 blue:0.93 alpha:1];
    key.backgroundColor = base;
    key.layer.cornerRadius = _retro ? 6 : 3;
    if (_retro) {
        CAGradientLayer *gradient = [CAGradientLayer layer];
        gradient.name = @"keyGradient";
        gradient.colors = [NSArray arrayWithObjects:(id)[UIColor whiteColor].CGColor, (id)base.CGColor, nil];
        gradient.cornerRadius = 6;
        [key.layer insertSublayer:gradient atIndex:0];
        key.layer.borderWidth = 1;
        key.layer.borderColor = [UIColor colorWithWhite:0.22 alpha:0.22].CGColor;
        key.layer.shadowOpacity = 0.35;
        key.layer.shadowRadius = 1;
        key.layer.shadowOffset = CGSizeMake(0, 1);
    }
    [key addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return key;
}

- (id)initWithEditor:(id<UIKeyInput>)editor traditional:(BOOL)traditional
      dictionaryPath:(NSString *)dictionaryPath ingKey:(NSString *)ingKey
      switchKeyboard:(SEL)switchKeyboard {
    self = [super initWithFrame:CGRectMake(0, 0, 320, 216)];
    if (!self) return nil;
    _editor = editor;
    _ingKey = [ingKey copy];
    if (dictionaryPath && sqlite3_open_v2([dictionaryPath fileSystemRepresentation], &_database, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        sqlite3_close(_database);
        _database = NULL;
    }
    _code = [[NSMutableString alloc] init];
    _rows = [[NSMutableArray alloc] init];
    _traditional = traditional;
    _retro = [[[UIDevice currentDevice] systemVersion] integerValue] < 7;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.backgroundColor = _retro ? [UIColor colorWithRed:0.29 green:0.40 blue:0.36 alpha:1]
                                  : [UIColor colorWithRed:0.45 green:0.57 blue:0.51 alpha:1];
    _preedit = [[UILabel alloc] initWithFrame:CGRectZero];
    _preedit.backgroundColor = [UIColor clearColor];
    _preedit.textColor = [UIColor whiteColor];
    _preedit.font = [UIFont boldSystemFontOfSize:13];
    [self addSubview:_preedit];
    _candidateStrip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _candidateStrip.showsHorizontalScrollIndicator = NO;
    [self addSubview:_candidateStrip];

    for (NSString *letters in [NSArray arrayWithObjects:@"qwertyuiop", @"asdfghjkl;", @"zxcvbnm", nil]) {
        NSMutableArray *row = [NSMutableArray array];
        for (NSUInteger index = 0; index < [letters length]; index++) {
            NSString *letter = [letters substringWithRange:NSMakeRange(index, 1)];
            UIButton *key = [self keyWithTitle:letter selector:@selector(typeKey:) actionKey:NO];
            if ([letter isEqualToString:_ingKey]) {
                NSString *spokenKey = [letter isEqualToString:@";"] ? (_traditional ? @"分號" : @"分号") : letter;
                key.accessibilityLabel = [NSString stringWithFormat:_traditional ? @"%@，韻母 ing" : @"%@，韵母 ing", spokenKey];
            }
            [self addSubview:key];
            [row addObject:key];
        }
        [_rows addObject:row];
    }

    UIButton *globe = [self keyWithTitle:@"🌐" selector:NULL actionKey:YES];
    globe.accessibilityLabel = _traditional ? @"切換鍵盤" : @"切换键盘";
    [globe addTarget:editor action:switchKeyboard forControlEvents:UIControlEventTouchUpInside];
    UIButton *comma = [self keyWithTitle:@"，" selector:@selector(typeKey:) actionKey:YES];
    UIButton *space = [self keyWithTitle:@"空格" selector:@selector(space:) actionKey:YES];
    UIButton *period = [self keyWithTitle:@"。" selector:@selector(typeKey:) actionKey:YES];
    UIButton *backspace = [self keyWithTitle:@"⌫" selector:@selector(backspace:) actionKey:YES];
    UIButton *enter = [self keyWithTitle:_traditional ? @"換行" : @"换行" selector:@selector(enter:) actionKey:YES];
    backspace.accessibilityLabel = _traditional ? @"刪除" : @"删除";
    NSArray *actions = [NSArray arrayWithObjects:globe, comma, space, period, backspace, enter, nil];
    for (UIButton *button in actions) [self addSubview:button];
    [_rows addObject:actions];
    [self refresh];
    return self;
}

- (void)dealloc {
    if (_database) sqlite3_close(_database);
    [_ingKey release];
    [_candidates release];
    [_candidateStrip release];
    [_preedit release];
    [_rows release];
    [_code release];
    [super dealloc];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    _preedit.frame = CGRectMake(7, 0, width - 14, 16);
    _candidateStrip.frame = CGRectMake(0, 16, width, 29);
    CGFloat rowHeight = (height - 45) / 4;
    CGFloat gap = 4;
    for (NSUInteger rowIndex = 0; rowIndex < [_rows count]; rowIndex++) {
        NSArray *row = [_rows objectAtIndex:rowIndex];
        CGFloat inset = rowIndex == 2 ? width * 0.09 : gap;
        CGFloat units = [row count] + (rowIndex == 3 ? 2 : 0);
        CGFloat unit = (width - 2 * inset - ([row count] - 1) * gap) / units;
        CGFloat x = inset;
        for (NSUInteger keyIndex = 0; keyIndex < [row count]; keyIndex++) {
            UIButton *key = [row objectAtIndex:keyIndex];
            CGFloat keyWidth = rowIndex == 3 && keyIndex == 2 ? 3 * unit : unit;
            key.frame = CGRectIntegral(CGRectMake(x, 45 + rowIndex * rowHeight, keyWidth, rowHeight - gap));
            for (CALayer *layer in key.layer.sublayers) {
                if ([layer.name isEqualToString:@"keyGradient"]) layer.frame = key.bounds;
            }
            x += keyWidth + gap;
        }
    }
}

- (void)refresh {
    [_candidates release];
    _candidates = nil;
    _candidateCodeLength = 0;
    NSUInteger length = [_code length] / 2 * 2;
    while (length >= 2) {
        NSArray *matches = RSCandidates(_database, [_code substringToIndex:length], _traditional);
        if ([matches count]) {
            _candidates = [matches retain];
            _candidateCodeLength = length;
            break;
        }
        length -= 2;
    }
    _preedit.text = _database ? _code : (_traditional ? @"無法讀取詞庫" : @"无法读取词库");

    for (UIView *view in [[_candidateStrip.subviews copy] autorelease]) [view removeFromSuperview];
    CGFloat left = 5;
    for (NSUInteger index = 0; index < [_candidates count]; index++) {
        NSString *candidate = [_candidates objectAtIndex:index];
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.titleLabel.font = [UIFont systemFontOfSize:17];
        [button setTitle:candidate forState:UIControlStateNormal];
        [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [button setTitleColor:[UIColor colorWithRed:0.79 green:0.94 blue:0.86 alpha:1] forState:UIControlStateHighlighted];
        button.tag = index;
        CGFloat titleWidth = [button.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 28)].width;
        CGFloat width = MAX(32, titleWidth + 18);
        button.frame = CGRectMake(left, 0, width, 28);
        [button addTarget:self action:@selector(selectCandidate:) forControlEvents:UIControlEventTouchUpInside];
        [_candidateStrip addSubview:button];
        left += width;
    }
    _candidateStrip.contentSize = CGSizeMake(left, 29);
    [_candidateStrip setContentOffset:CGPointZero];
}

- (void)commitCandidateAtIndex:(NSUInteger)index {
    if (index >= [_candidates count]) return;
    NSString *candidate = [[_candidates objectAtIndex:index] retain];
    [_code deleteCharactersInRange:NSMakeRange(0, _candidateCodeLength)];
    [_editor insertText:candidate];
    [candidate release];
    [self refresh];
}

- (void)selectCandidate:(UIButton *)sender {
    [self commitCandidateAtIndex:sender.tag];
}

- (void)flushCode {
    while ([_candidates count]) [self commitCandidateAtIndex:0];
    if ([_code length]) {
        NSString *literal = [[_code copy] autorelease];
        [_code setString:@""];
        [_editor insertText:literal];
        [self refresh];
    }
}

- (void)typeKey:(UIButton *)sender {
    NSString *key = [sender currentTitle];
    if ([key isEqualToString:@"，"] || [key isEqualToString:@"。"] ||
        ([key isEqualToString:@";"] && (![_ingKey isEqualToString:key] || [_code length] % 2 == 0))) {
        [self flushCode];
        [_editor insertText:[key isEqualToString:@";"] ? @"；" : key];
    } else if ([_code length] < MaximumCodeLength) {
        [_code appendString:key];
        [self refresh];
    }
}

- (void)space:(UIButton *)sender {
    if ([_candidates count]) [self commitCandidateAtIndex:0];
    else if ([_code length]) [self flushCode];
    else [_editor insertText:@" "];
}

- (void)backspace:(UIButton *)sender {
    if ([_code length]) {
        [_code deleteCharactersInRange:NSMakeRange([_code length] - 1, 1)];
        [self refresh];
    } else {
        [_editor deleteBackward];
    }
}

- (void)enter:(UIButton *)sender {
    if ([_code length]) {
        [self flushCode];
    } else if ([(id)_editor isKindOfClass:[UITextField class]]) {
        UITextField *field = (UITextField *)_editor;
        if (![field.delegate respondsToSelector:@selector(textFieldShouldReturn:)] ||
            [field.delegate textFieldShouldReturn:field]) [field resignFirstResponder];
    } else {
        [_editor insertText:@"\n"];
    }
}

@end

UIView *RSCreateKeyboardView(id<UIKeyInput> editor, BOOL traditional,
                            NSString *dictionaryPath, NSString *ingKey,
                            SEL switchKeyboard) {
    return [[RSKeyboard alloc] initWithEditor:editor traditional:traditional
                              dictionaryPath:dictionaryPath ingKey:ingKey
                              switchKeyboard:switchKeyboard];
}

#if defined(RS_KEYBOARD_EXTENSION)
@interface RSKeyboardController : UIInputViewController <UIKeyInput>
@end

@implementation RSKeyboardController

- (void)viewDidLoad {
    [super viewDidLoad];
    NSDictionary *extension = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSExtension"];
    NSString *language = [[extension objectForKey:@"NSExtensionAttributes"] objectForKey:@"PrimaryLanguage"];
    NSString *layout = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"RSLayout"];
    NSString *path = [[NSBundle mainBundle] pathForResource:layout ofType:@"sqlite"];
    NSString *ingKey = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"RSIngKey"];
    UIView *keyboard = RSCreateKeyboardView(self, [language isEqualToString:@"zh-Hant"], path, ingKey,
                                            @selector(goToNextKeyboard:));
    keyboard.frame = self.view.bounds;
    keyboard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:keyboard];
    [keyboard release];
}

- (void)goToNextKeyboard:(UIButton *)sender {
    [self advanceToNextInputMode];
}

- (BOOL)hasText {
    return [self.textDocumentProxy hasText];
}

- (void)insertText:(NSString *)text {
    [self.textDocumentProxy insertText:text];
}

- (void)deleteBackward {
    [self.textDocumentProxy deleteBackward];
}

@end
#endif
