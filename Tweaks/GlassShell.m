// GlassShell.dylib — frosted glass navigation/tab bars plus a diagonal sheen overlay.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

@interface PlugSheenView : UIView
@end

@implementation PlugSheenView
+ (Class)layerClass { return [CAGradientLayer class]; }
@end

static const void *kPlugSheenKey = &kPlugSheenKey;
static IMP gOriginalGlassMakeKey = NULL;

static void plug_install_sheen(UIWindow *window) {
    if (!window) return;
    if (objc_getAssociatedObject(window, kPlugSheenKey)) return;
    if (window.bounds.size.width < 1 || window.bounds.size.height < 1) return;

    PlugSheenView *sheen = [[PlugSheenView alloc] initWithFrame:window.bounds];
    sheen.userInteractionEnabled = NO;
    sheen.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *gradient = (CAGradientLayer *)sheen.layer;
    gradient.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.14].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.02].CGColor,
        (id)[UIColor colorWithRed:0.15 green:0.85 blue:1.0 alpha:0.08].CGColor,
        (id)[UIColor colorWithRed:1.0 green:0.25 blue:0.8 alpha:0.05].CGColor
    ];
    gradient.locations = @[@0.0, @0.35, @0.72, @1.0];
    gradient.startPoint = CGPointMake(0.0, 0.0);
    gradient.endPoint = CGPointMake(1.0, 1.0);
    [window addSubview:sheen];
    objc_setAssociatedObject(window, kPlugSheenKey, sheen, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void plug_glass_makeKeyAndVisible(UIWindow *self, SEL _cmd) {
    if (gOriginalGlassMakeKey) {
        ((void (*)(id, SEL))gOriginalGlassMakeKey)(self, _cmd);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        plug_install_sheen(self);
    });
}

__attribute__((constructor))
static void plug_glass_init(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UINavigationBarAppearance *nav = [[UINavigationBarAppearance alloc] init];
        [nav configureWithTransparentBackground];
        nav.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
        nav.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.55];
        nav.titleTextAttributes = @{
            NSForegroundColorAttributeName: [UIColor colorWithRed:0.72 green:0.95 blue:1.0 alpha:1.0]
        };
        UINavigationBar *navBar = [UINavigationBar appearance];
        navBar.standardAppearance = nav;
        navBar.scrollEdgeAppearance = nav;
        navBar.compactAppearance = nav;

        UITabBarAppearance *tab = [[UITabBarAppearance alloc] init];
        [tab configureWithTransparentBackground];
        tab.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
        tab.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.5];
        UITabBar *tabBar = [UITabBar appearance];
        tabBar.standardAppearance = tab;
        tabBar.scrollEdgeAppearance = tab;

        Method method = class_getInstanceMethod([UIWindow class], @selector(makeKeyAndVisible));
        if (method && !gOriginalGlassMakeKey) {
            gOriginalGlassMakeKey = method_setImplementation(method, (IMP)plug_glass_makeKeyAndVisible);
        }
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            plug_install_sheen(window);
        }
    });
}
