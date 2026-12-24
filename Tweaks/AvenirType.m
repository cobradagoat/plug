// AvenirType.dylib — replaces system fonts with Avenir Next inside the host app.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static UIFont *plug_font(CGFloat size, BOOL bold) {
    NSString *name = bold ? @"AvenirNext-DemiBold" : @"AvenirNext-Medium";
    UIFont *font = [UIFont fontWithName:name size:size];
    if (!font) font = [UIFont fontWithName:@"AvenirNext-Regular" size:size];
    return font;
}

static IMP gOrigSystemFont = NULL;
static IMP gOrigSystemFontWeight = NULL;
static IMP gOrigBoldSystemFont = NULL;
static IMP gOrigPreferredFont = NULL;

static UIFont *plug_systemFont(id self, SEL _cmd, CGFloat size) {
    UIFont *font = plug_font(size, NO);
    if (font) return font;
    if (gOrigSystemFont) return ((UIFont *(*)(id, SEL, CGFloat))gOrigSystemFont)(self, _cmd, size);
    return nil;
}

static UIFont *plug_systemFontWeight(id self, SEL _cmd, CGFloat size, UIFontWeight weight) {
    BOOL bold = weight >= UIFontWeightSemibold;
    UIFont *font = plug_font(size, bold);
    if (font) return font;
    if (gOrigSystemFontWeight) return ((UIFont *(*)(id, SEL, CGFloat, UIFontWeight))gOrigSystemFontWeight)(self, _cmd, size, weight);
    return nil;
}

static UIFont *plug_boldSystemFont(id self, SEL _cmd, CGFloat size) {
    UIFont *font = plug_font(size, YES);
    if (font) return font;
    if (gOrigBoldSystemFont) return ((UIFont *(*)(id, SEL, CGFloat))gOrigBoldSystemFont)(self, _cmd, size);
    return nil;
}

static UIFont *plug_preferredFont(id self, SEL _cmd, UIFontTextStyle style) {
    UIFont *original = nil;
    if (gOrigPreferredFont) original = ((UIFont *(*)(id, SEL, UIFontTextStyle))gOrigPreferredFont)(self, _cmd, style);
    CGFloat size = original ? original.pointSize : 17.0;
    BOOL bold = [style isEqualToString:UIFontTextStyleHeadline] ||
                [style isEqualToString:UIFontTextStyleTitle1] ||
                [style isEqualToString:UIFontTextStyleTitle2] ||
                [style isEqualToString:UIFontTextStyleTitle3];
    UIFont *font = plug_font(size, bold);
    return font ?: original;
}

__attribute__((constructor))
static void plug_avenir_init(void) {
    Class cls = [UIFont class];
    Method m1 = class_getClassMethod(cls, @selector(systemFontOfSize:));
    if (m1) gOrigSystemFont = method_setImplementation(m1, (IMP)plug_systemFont);
    Method m2 = class_getClassMethod(cls, @selector(systemFontOfSize:weight:));
    if (m2) gOrigSystemFontWeight = method_setImplementation(m2, (IMP)plug_systemFontWeight);
    Method m3 = class_getClassMethod(cls, @selector(boldSystemFontOfSize:));
    if (m3) gOrigBoldSystemFont = method_setImplementation(m3, (IMP)plug_boldSystemFont);
    Method m4 = class_getClassMethod(cls, @selector(preferredFontForTextStyle:));
    if (m4) gOrigPreferredFont = method_setImplementation(m4, (IMP)plug_preferredFont);
}
