// Springy.dylib — turns standard UIKit animations into springy, slightly slower animations.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static const CGFloat kPlugSpringDamping = 0.78;
static const CGFloat kPlugSpringVelocity = 0.35;
static const CGFloat kPlugSpringDurationScale = 1.15;

static void plug_springy_duration_animations(id self, SEL _cmd, NSTimeInterval duration, void (^animations)(void)) {
    [UIView animateWithDuration:duration * kPlugSpringDurationScale
                          delay:0
         usingSpringWithDamping:kPlugSpringDamping
          initialSpringVelocity:kPlugSpringVelocity
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:animations
                     completion:nil];
}

static void plug_springy_duration_animations_completion(id self, SEL _cmd, NSTimeInterval duration,
                                                         void (^animations)(void), void (^completion)(BOOL)) {
    [UIView animateWithDuration:duration * kPlugSpringDurationScale
                          delay:0
         usingSpringWithDamping:kPlugSpringDamping
          initialSpringVelocity:kPlugSpringVelocity
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:animations
                     completion:completion];
}

static void plug_springy_full(id self, SEL _cmd, NSTimeInterval duration, NSTimeInterval delay,
                              UIViewAnimationOptions options, void (^animations)(void), void (^completion)(BOOL)) {
    [UIView animateWithDuration:duration * kPlugSpringDurationScale
                          delay:delay
         usingSpringWithDamping:kPlugSpringDamping
          initialSpringVelocity:kPlugSpringVelocity
                        options:options | UIViewAnimationOptionAllowUserInteraction
                     animations:animations
                     completion:completion];
}

__attribute__((constructor))
static void plug_springy_init(void) {
    Class cls = [UIView class];
    Method m1 = class_getClassMethod(cls, @selector(animateWithDuration:animations:));
    if (m1) method_setImplementation(m1, (IMP)plug_springy_duration_animations);
    Method m2 = class_getClassMethod(cls, @selector(animateWithDuration:animations:completion:));
    if (m2) method_setImplementation(m2, (IMP)plug_springy_duration_animations_completion);
    Method m3 = class_getClassMethod(cls, @selector(animateWithDuration:delay:options:animations:completion:));
    if (m3) method_setImplementation(m3, (IMP)plug_springy_full);
}
