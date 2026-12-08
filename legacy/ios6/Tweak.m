#import "ModeRegistry.h"
#import "../../RetroShuangpin.h"
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static NSString *const RSDictRoot = @"/Library/Application Support/RetroShuangpin6";
static NSString *const RSStockMode = @"en_US";
static char SessionKey;

@protocol RSModeObject
- (NSString *)identifier;
- (void)setIdentifier:(NSString *)identifier;
- (void)setPrimaryLanguage:(NSString *)language;
- (id)initWithIdentifier:(NSString *)identifier;
@end

@protocol RSModeController
+ (id<RSModeController>)sharedInputModeController;
- (NSArray *)enabledInputModeIdentifiers;
- (NSArray *)supportedInputModeIdentifiers;
@end

@protocol RSKeyboardHost
- (UIResponder<UIKeyInput> *)delegate;
- (id<UITextInputTraits>)textInputTraits;
- (BOOL)isInHardwareKeyboardMode;
- (NSString *)currentUsedInputMode;
- (void)setInputMode:(NSString *)mode userInitiated:(BOOL)userInitiated;
@end

static id (*OriginalLookup)(id, SEL, NSString *);
static NSArray *(*OriginalSupported)(id, SEL);
static NSArray *(*OriginalSupportedFunction)(void);
static NSArray *(*OriginalLanguageModes)(NSString *);
static NSString *(*OriginalLocalizedName)(NSString *);
static void (*OriginalSelect)(id, SEL, id, BOOL);
static void (*OriginalSelectSimple)(id, SEL, id);
static void (*OriginalDelegate)(id, SEL, id, BOOL);
static void (*OriginalLayout)(id, SEL);
static void (*OriginalWindowChange)(id, SEL);
static void (*OriginalNext)(id, SEL);

static NSString *RSIdentifier(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value respondsToSelector:@selector(identifier)]) return [(id<RSModeObject>)value identifier];
    return nil;
}

static id<RSModeController> RSController(void) {
    Class<RSModeController> cls = (Class<RSModeController>)NSClassFromString(@"UIKeyboardInputModeController");
    return [cls sharedInputModeController];
}

static NSString *RSDictionaryPath(NSString *name) {
    return [RSDictRoot stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"sqlite"]];
}

static BOOL RSAllowed(UIView<RSKeyboardHost> *host) {
    UIResponder<UIKeyInput> *editor = [host delegate];
    id<UITextInputTraits> traits = [host textInputTraits];
    if (!editor || !traits || [host isInHardwareKeyboardMode]) return NO;
    if (![editor respondsToSelector:@selector(insertText:)] || ![editor respondsToSelector:@selector(deleteBackward)]) return NO;
    if (![traits respondsToSelector:@selector(isSecureTextEntry)] || [traits isSecureTextEntry]) return NO;
    if ([editor respondsToSelector:@selector(isSecureTextEntry)] && [editor isSecureTextEntry]) return NO;
    return [traits respondsToSelector:@selector(keyboardType)] && [traits keyboardType] == UIKeyboardTypeDefault;
}

@interface RS6Session : NSObject <UIKeyInput> {
    UIView<RSKeyboardHost> *_host;
    UIResponder<UIKeyInput> *_shownEditor;
    UIView *_board;
}
@property(nonatomic, assign) const RS6Mode *mode;
@property(nonatomic, assign) BOOL selecting;
- (id)initWithHost:(UIView<RSKeyboardHost> *)host;
- (void)hide;
- (void)refresh;
@end

static RS6Session *RSSession(UIView<RSKeyboardHost> *host, BOOL create) {
    RS6Session *session = objc_getAssociatedObject(host, &SessionKey);
    if (!session && create) {
        session = [[[RS6Session alloc] initWithHost:host] autorelease];
        objc_setAssociatedObject(host, &SessionKey, session, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return session;
}

static NSArray *RSEnabledModes(id<RSModeController> controller) {
    NSArray *enabled = [controller enabledInputModeIdentifiers];
    NSArray *preferences = [[[NSUserDefaults standardUserDefaults] persistentDomainForName:NSGlobalDomain] objectForKey:@"AppleKeyboards"];
    if (![preferences isKindOfClass:[NSArray class]]) return enabled;
    for (id identifier in preferences) {
        if (RS6FindMode(identifier)) return preferences;
    }
    return enabled;
}

static NSString *RSNextMode(UIView<RSKeyboardHost> *host, RS6Session *session) {
    id<RSModeController> controller = RSController();
    NSString *current = session.mode ? session.mode->identifier : [host currentUsedInputMode];
    NSArray *enabled = RSEnabledModes(controller);
    NSArray *advertised = [controller supportedInputModeIdentifiers];
    return RS6AdjacentMode(enabled, current, advertised);
}

@implementation RS6Session

- (id)initWithHost:(UIView<RSKeyboardHost> *)host {
    self = [super init];
    if (self) _host = host;
    return self;
}

- (void)dealloc {
    [_board release];
    [super dealloc];
}

- (void)hide {
    [_board removeFromSuperview];
    [_board autorelease];
    _board = nil;
    _shownEditor = nil;
}

- (void)refresh {
    CGRect bounds = _host.bounds;
    if (!self.mode || !_host.window || CGRectIsEmpty(bounds) || !RSAllowed(_host)) {
        [self hide];
        return;
    }
    UIResponder<UIKeyInput> *editor = [_host delegate];
    if (_shownEditor != editor) [self hide];
    if (!_board) {
        _shownEditor = editor;
        _board = RSCreateKeyboardView(self, [self.mode->language isEqualToString:@"zh-Hant"],
                                      RSDictionaryPath(self.mode->dictionary), self.mode->ingKey,
                                      @selector(nextKeyboard:));
        _board.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _board.frame = bounds;
        [_host addSubview:_board];
    }
    if (!CGRectEqualToRect(_board.frame, bounds)) _board.frame = bounds;
    if ([[_host subviews] lastObject] != _board) [_host bringSubviewToFront:_board];
}

- (void)nextKeyboard:(UIButton *)sender {
    NSString *next = RSNextMode(_host, self);
    [_host setInputMode:next ?: RSStockMode userInitiated:YES];
}

- (BOOL)hasText {
    return RSAllowed(_host) && [_shownEditor hasText];
}

- (void)insertText:(NSString *)text {
    if (RSAllowed(_host) && [_host delegate] == _shownEditor) [_shownEditor insertText:text];
}

- (void)deleteBackward {
    if (RSAllowed(_host) && [_host delegate] == _shownEditor) [_shownEditor deleteBackward];
}

@end

static NSArray *RSSupported(id controller, SEL command) {
    return RS6SupportedModes(OriginalSupported(controller, command));
}

static NSArray *RSSupportedFunction(void) {
    return RS6SupportedModes(OriginalSupportedFunction());
}

static NSArray *RSLanguageModes(NSString *language) {
    return RS6LanguageModes(OriginalLanguageModes(language), language);
}

static NSString *RSLocalizedName(NSString *identifier) {
    const RS6Mode *mode = RS6FindMode(identifier);
    return mode ? mode->name : OriginalLocalizedName(identifier);
}

static id<RSModeObject> RSNewStockMode(void) {
    Class keyboardMode = NSClassFromString(@"UIKeyboardInputMode");
    return [(id<RSModeObject>)[keyboardMode alloc] initWithIdentifier:RSStockMode];
}

static id RSLookup(id controller, SEL command, NSString *identifier) {
    const RS6Mode *mode = RS6FindMode(identifier);
    if (!mode) return OriginalLookup(controller, command, identifier);
    id<RSModeObject> alias = RSNewStockMode();
    [alias setIdentifier:mode->identifier];
    [alias setPrimaryLanguage:mode->language];
    return [(id)alias autorelease];
}

static id RSPrepareSelection(UIView<RSKeyboardHost> *host, RS6Session *session, id value) {
    const RS6Mode *mode = RS6FindMode(RSIdentifier(value));
    id backing = value;
    if (mode) {
        backing = [value isKindOfClass:[NSString class]] ? RSStockMode : [(id)RSNewStockMode() autorelease];
    }
    if (session.mode != mode) [session hide];
    session.mode = mode;
    session.selecting = YES;
    return backing;
}

static void RSSelect(UIView<RSKeyboardHost> *host, SEL command, id value, BOOL userInitiated) {
    RS6Session *session = RSSession(host, RS6FindMode(RSIdentifier(value)) != NULL);
    if (!session || session.selecting) {
        OriginalSelect(host, command, value, userInitiated);
        return;
    }
    id backing = RSPrepareSelection(host, session, value);
    if (backing) OriginalSelect(host, command, backing, userInitiated);
    session.selecting = NO;
    [session refresh];
}

static void RSSelectSimple(UIView<RSKeyboardHost> *host, SEL command, id value) {
    RS6Session *session = RSSession(host, RS6FindMode(RSIdentifier(value)) != NULL);
    if (!session || session.selecting) {
        OriginalSelectSimple(host, command, value);
        return;
    }
    id backing = RSPrepareSelection(host, session, value);
    if (backing) OriginalSelectSimple(host, command, backing);
    session.selecting = NO;
    [session refresh];
}

static void RSSetDelegate(UIView<RSKeyboardHost> *host, SEL command, id delegate, BOOL force) {
    RS6Session *session = RSSession(host, NO);
    if ([host delegate] != delegate) [session hide];
    OriginalDelegate(host, command, delegate, force);
    [session refresh];
}

static void RSLayout(UIView<RSKeyboardHost> *host, SEL command) {
    OriginalLayout(host, command);
    [RSSession(host, NO) refresh];
}

static void RSWindowChange(UIView<RSKeyboardHost> *host, SEL command) {
    OriginalWindowChange(host, command);
    [RSSession(host, NO) refresh];
}

static void RSNext(UIView<RSKeyboardHost> *host, SEL command) {
    if (RSAllowed(host)) {
        RS6Session *session = RSSession(host, NO);
        NSString *next = RSNextMode(host, session);
        if (next && (session.mode || RS6FindMode(next))) {
            [host setInputMode:next userInitiated:YES];
            return;
        }
    }
    OriginalNext(host, command);
}

static BOOL RSHasMethods(Class cls, const SEL selectors[], NSUInteger count) {
    if (!cls) return NO;
    for (NSUInteger index = 0; index < count; index++) {
        if (!class_getInstanceMethod(cls, selectors[index])) return NO;
    }
    return YES;
}

static void RSInstall(void) {
    NSString *version = [[UIDevice currentDevice] systemVersion];
    if (![version hasPrefix:@"6."]) return;

    Class controller = NSClassFromString(@"UIKeyboardInputModeController");
    Class mode = NSClassFromString(@"UIKeyboardInputMode");
    Class host = NSClassFromString(@"UIKeyboardImpl");
    const SEL controllerMethods[] = {@selector(inputModeWithIdentifier:), @selector(supportedInputModeIdentifiers), @selector(enabledInputModeIdentifiers)};
    const SEL modeMethods[] = {@selector(initWithIdentifier:), @selector(identifier), @selector(setIdentifier:),
        @selector(setPrimaryLanguage:)};
    const SEL hostMethods[] = {@selector(setInputMode:userInitiated:), @selector(setInputMode:), @selector(setDelegate:force:),
        @selector(layoutSubviews), @selector(didMoveToWindow), @selector(setInputModeToNextInPreferredList),
        @selector(delegate), @selector(textInputTraits), @selector(isInHardwareKeyboardMode), @selector(currentUsedInputMode)};
    void *localized = dlsym(RTLD_DEFAULT, "UIKeyboardLocalizedInputModeName");
    if (!localized || ![controller respondsToSelector:@selector(sharedInputModeController)] ||
        !RSHasMethods(controller, controllerMethods, sizeof(controllerMethods) / sizeof(SEL)) ||
        !RSHasMethods(mode, modeMethods, sizeof(modeMethods) / sizeof(SEL)) ||
        !RSHasMethods(host, hostMethods, sizeof(hostMethods) / sizeof(SEL))) return;

    for (NSString *name in [NSArray arrayWithObjects:@"microsoft", @"flypy", @"ziranma", @"sogou", nil]) {
        if (![[NSFileManager defaultManager] isReadableFileAtPath:RSDictionaryPath(name)]) return;
    }

    void *substrate = dlopen("/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate", RTLD_LAZY);
    if (!substrate) substrate = dlopen("/usr/lib/libsubstrate.dylib", RTLD_LAZY);
    void *symbols = substrate ?: RTLD_DEFAULT;
    void (*hookMessage)(Class, SEL, IMP, IMP *) = dlsym(symbols, "MSHookMessageEx");
    void (*hookFunction)(void *, void *, void **) = dlsym(symbols, "MSHookFunction");
    if (!hookMessage || !hookFunction) return;

    hookMessage(controller, @selector(inputModeWithIdentifier:), (IMP)RSLookup, (IMP *)&OriginalLookup);
    hookMessage(controller, @selector(supportedInputModeIdentifiers), (IMP)(void *)RSSupported, (IMP *)&OriginalSupported);
    void *supported = dlsym(RTLD_DEFAULT, "UIKeyboardGetSupportedInputModes");
    if (supported) hookFunction(supported, (void *)RSSupportedFunction, (void **)&OriginalSupportedFunction);
    void *byLanguage = dlsym(RTLD_DEFAULT, "UIKeyboardGetSupportedInputModesForLanguage");
    if (byLanguage) hookFunction(byLanguage, (void *)RSLanguageModes, (void **)&OriginalLanguageModes);
    hookFunction(localized, (void *)RSLocalizedName, (void **)&OriginalLocalizedName);
    hookMessage(host, @selector(setInputMode:userInitiated:), (IMP)(void *)RSSelect, (IMP *)&OriginalSelect);
    hookMessage(host, @selector(setInputMode:), (IMP)(void *)RSSelectSimple, (IMP *)&OriginalSelectSimple);
    hookMessage(host, @selector(setDelegate:force:), (IMP)(void *)RSSetDelegate, (IMP *)&OriginalDelegate);
    hookMessage(host, @selector(layoutSubviews), (IMP)(void *)RSLayout, (IMP *)&OriginalLayout);
    hookMessage(host, @selector(didMoveToWindow), (IMP)(void *)RSWindowChange, (IMP *)&OriginalWindowChange);
    hookMessage(host, @selector(setInputModeToNextInPreferredList), (IMP)(void *)RSNext, (IMP *)&OriginalNext);
}

__attribute__((constructor)) static void RSStart(void) {
    @autoreleasepool {
        RSInstall();
    }
}
