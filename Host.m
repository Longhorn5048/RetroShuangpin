#import <UIKit/UIKit.h>

@interface RSHostDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, retain) UIWindow *window;
@end

@implementation RSHostDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]] autorelease];
    UIViewController *controller = [[[UIViewController alloc] init] autorelease];
    controller.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.97 blue:0.93 alpha:1];
    CGRect bounds = controller.view.bounds;
    UILabel *help = [[[UILabel alloc] initWithFrame:CGRectMake(24, 64, CGRectGetWidth(bounds) - 48, 138)] autorelease];
    help.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    help.numberOfLines = 0;
    help.font = [UIFont systemFontOfSize:17];
    help.textColor = [UIColor colorWithRed:0.13 green:0.31 blue:0.27 alpha:1];
    help.text = @"在「设置 → 通用 → 键盘 → 键盘」中，添加你常用布局的简体或繁体键盘。切换时使用地球键，无需开启完全访问。";
    [controller.view addSubview:help];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)dealloc {
    [_window release];
    [super dealloc];
}

@end

int main(int argc, char **argv) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int result = UIApplicationMain(argc, argv, nil, NSStringFromClass([RSHostDelegate class]));
    [pool drain];
    return result;
}
