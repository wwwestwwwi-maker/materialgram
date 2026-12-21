// MaterialGram: Material 3 Expressive tweak for Telegram iOS (13.5.1)
// Открыть настройки: удержание тремя пальцами 0.6 с (или плавающая кнопка).

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#pragma mark - Config

static struct {
    CGFloat radius, speed;
    BOOL smooth, haptics, strip, fab;
    NSInteger font, seed;
} C;
static BOOL gSkip;

static NSUserDefaults *Pref(void) {
    static NSUserDefaults *d;
    static dispatch_once_t t;
    dispatch_once(&t, ^{ d = [[NSUserDefaults alloc] initWithSuiteName:@"ru.materialgram.telegram"]; });
    return d;
}
static BOOL BoolPref(NSString *k, BOOL def) { id v = [Pref() objectForKey:k]; return v ? [v boolValue] : def; }
static CGFloat FloatPref(NSString *k, CGFloat def) { id v = [Pref() objectForKey:k]; return v ? [v doubleValue] : def; }
static void LoadCfg(void) {
    C.radius = FloatPref(@"radius", 1);
    C.speed = FloatPref(@"speed", 1);
    C.smooth = BoolPref(@"smooth", YES);
    C.haptics = BoolPref(@"haptics", YES);
    C.strip = BoolPref(@"strip", YES);
    C.fab = BoolPref(@"fab", NO);
    id f = [Pref() objectForKey:@"font"];
    C.font = f ? [f integerValue] : 1;
    id s = [Pref() objectForKey:@"seed"];
    C.seed = s ? [s integerValue] : 0x6750A4;
}
static void SetPref(NSString *k, id v) { [Pref() setObject:v forKey:k]; LoadCfg(); }

#pragma mark - Palette (tonal, HSL approximation of M3 roles)

static UIColor *HSL(CGFloat h, CGFloat s, CGFloat l) {
    CGFloat c = (1 - fabs(2 * l - 1)) * s;
    CGFloat x = c * (1 - fabs(fmod(h * 6, 2) - 1));
    CGFloat m = l - c / 2, r = 0, g = 0, b = 0;
    switch ((int)floor(h * 6) % 6) {
        case 0: r = c; g = x; break;
        case 1: r = x; g = c; break;
        case 2: g = c; b = x; break;
        case 3: g = x; b = c; break;
        case 4: r = x; b = c; break;
        default: r = c; b = x; break;
    }
    return [UIColor colorWithRed:r + m green:g + m blue:b + m alpha:1];
}
static UIColor *HexColor(NSInteger x) {
    return [UIColor colorWithRed:((x >> 16) & 255) / 255. green:((x >> 8) & 255) / 255. blue:(x & 255) / 255. alpha:1];
}
static NSInteger ColorHex(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return ((NSInteger)round(r * 255) << 16) | ((NSInteger)round(g * 255) << 8) | (NSInteger)round(b * 255);
}
static CGFloat SeedHue(void) {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    [HexColor(C.seed) getHue:&h saturation:&s brightness:&b alpha:&a];
    return h;
}
static UIColor *Dyn(UIColor *l, UIColor *d) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? d : l;
    }];
}
static UIColor *Primary(void)      { CGFloat h = SeedHue(); return Dyn(HSL(h, .55, .40), HSL(h, .80, .80)); }
static UIColor *OnPrimary(void)    { CGFloat h = SeedHue(); return Dyn(HSL(h, .55, 1.0), HSL(h, .80, .20)); }
static UIColor *PContainer(void)   { CGFloat h = SeedHue(); return Dyn(HSL(h, .75, .90), HSL(h, .45, .30)); }
static UIColor *OnPContainer(void) { CGFloat h = SeedHue(); return Dyn(HSL(h, .80, .10), HSL(h, .75, .90)); }
static UIColor *Surface(void)      { CGFloat h = SeedHue(); return Dyn(HSL(h, .25, .97), HSL(h, .15, .09)); }
static UIColor *SurfaceC(void)     { CGFloat h = SeedHue(); return Dyn(HSL(h, .25, .93), HSL(h, .15, .14)); }
static UIColor *OnSurface(void)    { CGFloat h = SeedHue(); return Dyn(HSL(h, .10, .10), HSL(h, .10, .90)); }
static UIColor *OnSurfaceV(void)   { CGFloat h = SeedHue(); return Dyn(HSL(h, .10, .30), HSL(h, .10, .78)); }

#pragma mark - Swizzle helpers

static void SwizzleI(Class c, SEL o, SEL n) {
    Method a = class_getInstanceMethod(c, o), b = class_getInstanceMethod(c, n);
    if (!a || !b) return;
    if (class_addMethod(c, o, method_getImplementation(b), method_getTypeEncoding(b)))
        class_replaceMethod(c, n, method_getImplementation(a), method_getTypeEncoding(a));
    else
        method_exchangeImplementations(a, b);
}
static void SwizzleC(Class c, SEL o, SEL n) { SwizzleI(object_getClass(c), o, n); }

#pragma mark - Hooks

static UIFont *Rounded(UIFont *f) {
    if (C.font != 1 || !f) return f;
    UIFontDescriptor *d = [f.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return d ? [UIFont fontWithDescriptor:d size:f.pointSize] : f;
}

@interface UIFont (M3)
@end
@implementation UIFont (M3)
+ (UIFont *)m3_systemFontOfSize:(CGFloat)s { return Rounded([self m3_systemFontOfSize:s]); }
+ (UIFont *)m3_systemFontOfSize:(CGFloat)s weight:(UIFontWeight)w { return Rounded([self m3_systemFontOfSize:s weight:w]); }
@end

static const char kSpd;
@interface CALayer (M3)
@end
@implementation CALayer (M3)
- (void)m3_setCornerRadius:(CGFloat)r {
    if (!gSkip && r > 0.5) {
        CGFloat h = MIN(self.bounds.size.width, self.bounds.size.height);
        // аватары и круги (r ~ h/2) не трогаем
        if (h > 0 && r < h / 2 - 0.5) {
            if (C.radius != 1) r = MIN(r * C.radius, h / 2);
            if (C.smooth) self.cornerCurve = kCACornerCurveContinuous;
        }
    }
    [self m3_setCornerRadius:r];
}
- (void)m3_addAnimation:(CAAnimation *)a forKey:(NSString *)k {
    if (C.speed != 1 && a.speed > 0 && !objc_getAssociatedObject(a, &kSpd)) {
        a.speed *= C.speed;
        objc_setAssociatedObject(a, &kSpd, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self m3_addAnimation:a forKey:k];
}
@end

@interface UIImpactFeedbackGenerator (M3)
@end
@implementation UIImpactFeedbackGenerator (M3)
- (void)m3_impactOccurred { if (C.haptics) [self m3_impactOccurred]; }
- (void)m3_impactOccurredWithIntensity:(CGFloat)i { if (C.haptics) [self m3_impactOccurredWithIntensity:i]; }
@end
@interface UISelectionFeedbackGenerator (M3)
@end
@implementation UISelectionFeedbackGenerator (M3)
- (void)m3_selectionChanged { if (C.haptics) [self m3_selectionChanged]; }
@end
@interface UINotificationFeedbackGenerator (M3)
@end
@implementation UINotificationFeedbackGenerator (M3)
- (void)m3_notificationOccurred:(UINotificationFeedbackType)t { if (C.haptics) [self m3_notificationOccurred:t]; }
@end

static NSURL *CleanURL(NSURL *u) {
    NSString *sc = u.scheme.lowercaseString;
    if (![sc isEqualToString:@"http"] && ![sc isEqualToString:@"https"]) return u;
    NSURLComponents *c = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
    if (!c.queryItems.count) return u;
    static NSSet *bad;
    static dispatch_once_t t;
    dispatch_once(&t, ^{ bad = [NSSet setWithArray:@[@"fbclid", @"gclid", @"yclid", @"mc_cid", @"mc_eid", @"igshid", @"_ga", @"msclkid"]]; });
    NSMutableArray *keep = [NSMutableArray array];
    for (NSURLQueryItem *q in c.queryItems) {
        NSString *n = q.name.lowercaseString;
        if ([n hasPrefix:@"utm_"] || [bad containsObject:n]) continue;
        [keep addObject:q];
    }
    if (keep.count == c.queryItems.count) return u;
    c.queryItems = keep.count ? keep : nil;
    return c.URL ?: u;
}
@interface UIApplication (M3)
@end
@implementation UIApplication (M3)
- (void)m3_openURL:(NSURL *)u options:(NSDictionary *)o completionHandler:(void (^)(BOOL))h {
    if (C.strip && u) u = CleanURL(u);
    [self m3_openURL:u options:o completionHandler:h];
}
@end

static void InstallHooks(void) {
    SwizzleC([UIFont class], @selector(systemFontOfSize:), @selector(m3_systemFontOfSize:));
    SwizzleC([UIFont class], @selector(systemFontOfSize:weight:), @selector(m3_systemFontOfSize:weight:));
    SwizzleI([CALayer class], @selector(setCornerRadius:), @selector(m3_setCornerRadius:));
    SwizzleI([CALayer class], @selector(addAnimation:forKey:), @selector(m3_addAnimation:forKey:));
    SwizzleI([UIImpactFeedbackGenerator class], @selector(impactOccurred), @selector(m3_impactOccurred));
    SwizzleI([UIImpactFeedbackGenerator class], @selector(impactOccurredWithIntensity:), @selector(m3_impactOccurredWithIntensity:));
    SwizzleI([UISelectionFeedbackGenerator class], @selector(selectionChanged), @selector(m3_selectionChanged));
    SwizzleI([UINotificationFeedbackGenerator class], @selector(notificationOccurred:), @selector(m3_notificationOccurred:));
    SwizzleI([UIApplication class], @selector(openURL:options:completionHandler:), @selector(m3_openURL:options:completionHandler:));
}

#pragma mark - Windows

@interface M3Window : UIWindow
@end
@implementation M3Window
@end
@interface M3Pass : UIWindow
@end
@implementation M3Pass
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v == self.rootViewController.view ? nil : v;
}
@end

static UIWindow *gSet, *gFab, *gPrev;

static UIWindowScene *Scene(void) {
    UIWindowScene *any = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        any = (UIWindowScene *)s;
        if (s.activationState == UISceneActivationStateForegroundActive) return any;
    }
    return any;
}

@interface M3Settings : UIViewController
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIButton *done;
@end

static void OpenSettings(void) {
    if (gSet) return;
    UIWindowScene *sc = Scene();
    if (!sc) return;
    gPrev = sc.keyWindow;
    M3Window *w = [[M3Window alloc] initWithWindowScene:sc];
    w.windowLevel = UIWindowLevelAlert + 100;
    w.rootViewController = [M3Settings new];
    w.alpha = 0;
    [w makeKeyAndVisible];
    gSet = w;
    [UIView animateWithDuration:.25 animations:^{ w.alpha = 1; }];
}
static void CloseSettings(void) {
    UIWindow *w = gSet;
    gSet = nil;
    [UIView animateWithDuration:.2 animations:^{ w.alpha = 0; } completion:^(BOOL f) {
        w.hidden = YES;
        [gPrev makeKeyWindow];
        gPrev = nil;
    }];
}

@interface M3Helper : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
@end
@implementation M3Helper
+ (instancetype)shared { static M3Helper *h; static dispatch_once_t t; dispatch_once(&t, ^{ h = [M3Helper new]; }); return h; }
- (void)longPress:(UILongPressGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan) OpenSettings(); }
- (void)fabTap { OpenSettings(); }
- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b { return YES; }
@end

static const char kG;
static void AddGesture(UIWindow *w) {
    if (![w isKindOfClass:UIWindow.class] || [w isKindOfClass:M3Window.class] || [w isKindOfClass:M3Pass.class]) return;
    if (objc_getAssociatedObject(w, &kG)) return;
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:[M3Helper shared] action:@selector(longPress:)];
    g.numberOfTouchesRequired = 3;
    g.minimumPressDuration = .6;
    g.cancelsTouchesInView = NO;
    g.delegate = [M3Helper shared];
    [w addGestureRecognizer:g];
    objc_setAssociatedObject(w, &kG, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void UpdateFab(void) {
    if (!C.fab) { gFab.hidden = YES; gFab = nil; return; }
    if (gFab) return;
    UIWindowScene *sc = Scene();
    if (!sc) return;
    M3Pass *w = [[M3Pass alloc] initWithWindowScene:sc];
    w.windowLevel = UIWindowLevelNormal + 50;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    w.rootViewController = vc;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(w.bounds.size.width - 76, w.bounds.size.height * .6, 56, 56);
    b.backgroundColor = PContainer();
    b.layer.cornerRadius = 18;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.shadowOpacity = .25;
    b.layer.shadowRadius = 8;
    b.layer.shadowOffset = CGSizeMake(0, 3);
    [b setImage:[UIImage systemImageNamed:@"paintpalette.fill"] forState:UIControlStateNormal];
    b.tintColor = OnPContainer();
    [b addTarget:[M3Helper shared] action:@selector(fabTap) forControlEvents:UIControlEventTouchUpInside];
    [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:[M3Helper shared] action:@selector(pan:)]];
    [vc.view addSubview:b];
    w.hidden = NO;
    gFab = w;
}

#pragma mark - Settings UI

static const char kLbl;

static UILabel *Lbl(NSString *t, CGFloat size, UIFontWeight w, UIColor *c) {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont systemFontOfSize:size weight:w];
    l.textColor = c;
    l.numberOfLines = 0;
    return l;
}
static UIView *Card(NSArray<UIView *> *rows) {
    UIView *card = [UIView new];
    card.backgroundColor = SurfaceC();
    card.layer.cornerRadius = 28;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:rows];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 18;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:card.topAnchor constant:20],
        [s.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20],
        [s.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [s.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20]]];
    return card;
}
static UIButton *Pill(NSString *title, UIColor *bg, UIColor *fg) {
    UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.title = title;
    cfg.baseBackgroundColor = bg;
    cfg.baseForegroundColor = fg;
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(12, 22, 12, 22);
    return [UIButton buttonWithConfiguration:cfg primaryAction:nil];
}

@implementation M3Settings

- (void)viewDidLoad {
    [super viewDidLoad];
    self.scroll = [UIScrollView new];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scroll];
    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 14;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];
    UILayoutGuide *cg = self.scroll.contentLayoutGuide, *fg = self.scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:cg.topAnchor constant:70],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-50],
        [self.stack.leadingAnchor constraintEqualToAnchor:cg.leadingAnchor constant:16],
        [self.stack.trailingAnchor constraintEqualToAnchor:cg.trailingAnchor constant:-16],
        [self.stack.widthAnchor constraintEqualToAnchor:fg.widthAnchor constant:-32]]];
    gSkip = YES;
    [self build];
    gSkip = NO;
}

- (void)addDone {
    [self.done removeFromSuperview];
    self.done = Pill(@"Готово", PContainer(), OnPContainer());
    self.done.translatesAutoresizingMaskIntoConstraints = NO;
    [self.done addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.done];
    [NSLayoutConstraint activateConstraints:@[
        [self.done.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [self.done.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16]]];
}
- (void)close { CloseSettings(); }

- (UIView *)switchRow:(NSString *)title sub:(NSString *)sub tag:(NSInteger)tag on:(BOOL)on {
    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[Lbl(title, 16, UIFontWeightMedium, OnSurface()), Lbl(sub, 13, UIFontWeightRegular, OnSurfaceV())]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 2;
    UISwitch *sw = [UISwitch new];
    sw.on = on;
    sw.tag = tag;
    sw.onTintColor = Primary();
    [sw addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
    [sw setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[texts, sw]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    return row;
}
- (UIView *)sliderRow:(NSString *)title tag:(NSInteger)tag min:(float)mn max:(float)mx val:(float)v {
    UILabel *l = Lbl([NSString stringWithFormat:@"%@: ×%.2f", title, v], 16, UIFontWeightMedium, OnSurface());
    UISlider *s = [UISlider new];
    s.minimumValue = mn;
    s.maximumValue = mx;
    s.value = v;
    s.tag = tag;
    s.minimumTrackTintColor = Primary();
    s.thumbTintColor = Primary();
    objc_setAssociatedObject(s, &kLbl, @[l, title], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [s addTarget:self action:@selector(slid:) forControlEvents:UIControlEventValueChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[l, s]];
    row.axis = UILayoutConstraintAxisVertical;
    row.spacing = 6;
    return row;
}

- (void)build {
    [self.stack.arrangedSubviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    self.view.backgroundColor = Surface();
    [self addDone];

    [self.stack addArrangedSubview:Lbl(@"MaterialGram", 36, UIFontWeightBold, OnSurface())];
    [self.stack addArrangedSubview:Lbl(@"Твик для Telegram. Открывается удержанием тремя пальцами.", 14, UIFontWeightRegular, OnSurfaceV())];

    // Цвет
    NSArray *pal = @[@0x6750A4, @0x0B57D0, @0x006C51, @0xB3261E, @0x8C4A00, @0x7D5260, @0x006874, @0x4C662B];
    UIStackView *sw = [UIStackView new];
    sw.distribution = UIStackViewDistributionFillEqually;
    sw.spacing = 8;
    for (NSUInteger i = 0; i < pal.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.backgroundColor = HexColor([pal[i] integerValue]);
        b.layer.cornerRadius = 18;
        b.layer.borderWidth = ([pal[i] integerValue] == C.seed) ? 3 : 0;
        b.layer.borderColor = OnSurface().CGColor;
        [b.heightAnchor constraintEqualToConstant:36].active = YES;
        [b addTarget:self action:@selector(swatch:) forControlEvents:UIControlEventTouchUpInside];
        [sw addArrangedSubview:b];
    }
    UIColorWell *well = [UIColorWell new];
    well.supportsAlpha = NO;
    well.title = @"Свой цвет";
    well.selectedColor = HexColor(C.seed);
    [well addTarget:self action:@selector(wellChanged:) forControlEvents:UIControlEventValueChanged];
    UIButton *copy = Pill([NSString stringWithFormat:@"Скопировать #%06lX для Telegram", (long)C.seed], Primary(), OnPrimary());
    [copy addTarget:self action:@selector(copyHex) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *wellRow = [[UIStackView alloc] initWithArrangedSubviews:@[Lbl(@"Свой цвет", 16, UIFontWeightMedium, OnSurface()), well]];
    wellRow.alignment = UIStackViewAlignmentCenter;
    [self.stack addArrangedSubview:Card(@[Lbl(@"Цвет", 20, UIFontWeightSemibold, Primary()), sw, wellRow, copy,
        Lbl(@"HEX вставь в Telegram: Настройки → Оформление → Цвет.", 12, UIFontWeightRegular, OnSurfaceV())])];

    // Форма
    [self.stack addArrangedSubview:Card(@[Lbl(@"Формы и движение", 20, UIFontWeightSemibold, Primary()),
        [self sliderRow:@"Скругление" tag:1 min:.8 max:2 val:C.radius],
        [self switchRow:@"Плавные углы" sub:@"Непрерывная кривизна (squircle) для скруглённых элементов" tag:10 on:C.smooth],
        [self sliderRow:@"Скорость анимаций" tag:2 min:.5 max:2 val:C.speed]])];

    // Шрифт
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Системный", @"Округлый"]];
    seg.selectedSegmentIndex = C.font;
    seg.selectedSegmentTintColor = Primary();
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: OnPrimary()} forState:UIControlStateSelected];
    [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: OnSurface()} forState:UIControlStateNormal];
    [seg addTarget:self action:@selector(fontChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stack addArrangedSubview:Card(@[Lbl(@"Шрифт", 20, UIFontWeightSemibold, Primary()), seg,
        Lbl(@"Применяется после перезапуска.", 12, UIFontWeightRegular, OnSurfaceV())])];

    // Функции
    [self.stack addArrangedSubview:Card(@[Lbl(@"Функции", 20, UIFontWeightSemibold, Primary()),
        [self switchRow:@"Вибро-отклик" sub:@"Выключи, чтобы убрать все тактильные отклики" tag:11 on:C.haptics],
        [self switchRow:@"Чистые ссылки" sub:@"Убирать utm_*, fbclid, gclid и т.п. при открытии ссылок" tag:12 on:C.strip],
        [self switchRow:@"Плавающая кнопка" sub:@"Быстрый доступ к настройкам, можно перетаскивать" tag:13 on:C.fab]])];

    UIButton *restart = Pill(@"Применить и перезапустить", PContainer(), OnPContainer());
    [restart addTarget:self action:@selector(restart) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:restart];
}

- (void)swatch:(UIButton *)b {
    NSArray *pal = @[@0x6750A4, @0x0B57D0, @0x006C51, @0xB3261E, @0x8C4A00, @0x7D5260, @0x006874, @0x4C662B];
    SetPref(@"seed", pal[b.tag]);
    gSkip = YES; [self build]; gSkip = NO;
}
- (void)wellChanged:(UIColorWell *)w {
    SetPref(@"seed", @(ColorHex(w.selectedColor)));
    UpdateFab(); // цвет кнопки обновится после перезапуска
}
- (void)copyHex { UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%06lX", (long)C.seed]; }
- (void)switched:(UISwitch *)s {
    NSDictionary *keys = @{@10: @"smooth", @11: @"haptics", @12: @"strip", @13: @"fab"};
    SetPref(keys[@(s.tag)], @(s.on));
    if (s.tag == 13) { gFab = nil; UpdateFab(); }
}
- (void)slid:(UISlider *)s {
    NSArray *info = objc_getAssociatedObject(s, &kLbl);
    UILabel *l = info[0];
    l.text = [NSString stringWithFormat:@"%@: ×%.2f", info[1], s.value];
    SetPref(s.tag == 1 ? @"radius" : @"speed", @(s.value));
}
- (void)fontChanged:(UISegmentedControl *)s { SetPref(@"font", @(s.selectedSegmentIndex)); }
- (void)restart {
    [Pref() synchronize];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
}
@end

#pragma mark - Entry

__attribute__((constructor)) static void M3Init(void) {
    LoadCfg();
    InstallHooks();
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if ([n.object isKindOfClass:UIWindow.class]) AddGesture(n.object);
    }];
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
            if ([s isKindOfClass:UIWindowScene.class])
                for (UIWindow *w in ((UIWindowScene *)s).windows) AddGesture(w);
        UpdateFab();
    }];
}
