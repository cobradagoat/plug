// NeonEdge.dylib — glowing cyan/magenta frame around the host app's windows.
#import <UIKit/UIKit.h>
#include <math.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const void *kPlugNeonOverlayKey = &kPlugNeonOverlayKey;
static IMP gOriginalMakeKeyAndVisible = NULL;

static void plug_install_neon(UIWindow *window) {
    if (!window) return;
    if (objc_getAssociatedObject(window, kPlugNeonOverlayKey)) return;
    if (window.bounds.size.width < 1 || window.bounds.size.height < 1) return;

    UIView *overlay = [[UIView alloc] initWithFrame:window.bounds];
    overlay.userInteractionEnabled = NO;
    overlay.backgroundColor = [UIColor clearColor];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.layer.cornerRadius = 28.0;
    overlay.layer.borderWidth = 3.0;
    overlay.layer.borderColor = [UIColor colorWithRed:0.20 green:0.88 blue:1.0 alpha:0.85].CGColor;
    overlay.layer.shadowColor = [UIColor colorWithRed:1.0 green:0.22 blue:0.78 alpha:1.0].CGColor;
    overlay.layer.shadowOpacity = 0.7;
    overlay.layer.shadowRadius = 18.0;
    overlay.layer.shadowOffset = CGSizeMake(0, 0);
    overlay.layer.masksToBounds = NO;

    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"shadowOpacity"];
    pulse.fromValue = @0.35;
    pulse.toValue = @0.95;
    pulse.duration = 1.6;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [overlay.layer addAnimation:pulse forKey:@"plug.neon.pulse"];

    [window addSubview:overlay];
    objc_setAssociatedObject(window, kPlugNeonOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void plug_swizzled_makeKeyAndVisible(UIWindow *self, SEL _cmd) {
    if (gOriginalMakeKeyAndVisible) {
        ((void (*)(id, SEL))gOriginalMakeKeyAndVisible)(self, _cmd);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        plug_install_neon(self);
    });
}

__attribute__((constructor))
static void plug_neon_init(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Method method = class_getInstanceMethod([UIWindow class], @selector(makeKeyAndVisible));
        if (method && !gOriginalMakeKeyAndVisible) {
            gOriginalMakeKeyAndVisible = method_setImplementation(method, (IMP)plug_swizzled_makeKeyAndVisible);
        }
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            plug_install_neon(window);
        }
    });
}
