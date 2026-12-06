#import "BNGCore.h"

#define ACCENT [UIColor colorWithRed:0.30 green:0.95 blue:0.55 alpha:1.0]

static NSArray<NSString *> *BNGCats(void) {
    return @[@"Combat", @"Movement", @"Visual", @"System"];
}

static NSArray<NSString *> *BNGFeatures(NSString *cat) {
    if ([cat isEqualToString:@"Combat"])
        return @[@"God Mode", @"Infinite Ammo", @"No Recoil", @"No Spread"];
    if ([cat isEqualToString:@"Movement"])
        return @[@"Speed Hack", @"Infinite Build"];
    if ([cat isEqualToString:@"Visual"])
        return @[@"FOV Changer", @"ESP Boxes"];
    return @[@"Speed x2", @"Speed x3", @"Speed x5", @"Reset"];
}

@interface BNGWindow : UIWindow @end
@implementation BNGWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}
@end

@interface BNGMenuVC : UIViewController
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UIButton *floating;
@property (nonatomic, strong) UIView *espLayer;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UIStackView *content;
@property (nonatomic, strong) NSMutableArray<UIButton *> *tabs;
@property (nonatomic, copy) NSString *cat;
@end

@implementation BNGMenuVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.cat = @"Combat";
    self.tabs = [NSMutableArray array];
    [self build];
}

- (void)build {
    self.espLayer = [[UIView alloc] initWithFrame:self.view.bounds];
    self.espLayer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.espLayer.userInteractionEnabled = NO;
    [self.view addSubview:self.espLayer];
    BNGEspAttach(self.espLayer);

    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 470)];
    self.panel.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.97];
    self.panel.layer.cornerRadius = 16;
    self.panel.layer.borderWidth = 1;
    self.panel.layer.borderColor = [ACCENT colorWithAlphaComponent:0.55].CGColor;
    self.panel.clipsToBounds = YES;
    [self.view addSubview:self.panel];

    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.panel addSubview:header];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"BNG MENU";
    title.textColor = ACCENT;
    title.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightBold];
    [header addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    [close addTarget:self action:@selector(hidePanel) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:close];

    UIScrollView *tabScroll = [[UIScrollView alloc] init];
    tabScroll.translatesAutoresizingMaskIntoConstraints = NO;
    tabScroll.showsHorizontalScrollIndicator = NO;
    [self.panel addSubview:tabScroll];

    UIStackView *tabRow = [[UIStackView alloc] init];
    tabRow.translatesAutoresizingMaskIntoConstraints = NO;
    tabRow.axis = UILayoutConstraintAxisHorizontal;
    tabRow.spacing = 6;
    [tabScroll addSubview:tabRow];

    for (NSString *c in BNGCats()) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:c forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        b.contentEdgeInsets = UIEdgeInsetsMake(5, 11, 5, 11);
        b.layer.cornerRadius = 7;
        b.clipsToBounds = YES;
        [b addTarget:self action:@selector(tabTap:) forControlEvents:UIControlEventTouchUpInside];
        [tabRow addArrangedSubview:b];
        [self.tabs addObject:b];
    }

    UIScrollView *sc = [[UIScrollView alloc] init];
    sc.translatesAutoresizingMaskIntoConstraints = NO;
    sc.showsVerticalScrollIndicator = NO;
    [self.panel addSubview:sc];

    self.content = [[UIStackView alloc] init];
    self.content.translatesAutoresizingMaskIntoConstraints = NO;
    self.content.axis = UILayoutConstraintAxisVertical;
    self.content.spacing = 6;
    [sc addSubview:self.content];

    self.status = [[UILabel alloc] init];
    self.status.translatesAutoresizingMaskIntoConstraints = NO;
    self.status.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.status.textColor = [UIColor colorWithWhite:1 alpha:0.45];
    self.status.numberOfLines = 2;
    self.status.userInteractionEnabled = YES;
    [self.status addGestureRecognizer:[[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(diagTap)]];
    [self.panel addSubview:self.status];

    [NSLayoutConstraint activateConstraints:@[
        [self.panel.widthAnchor constraintEqualToConstant:300],
        [self.panel.heightAnchor constraintEqualToConstant:470],
        [self.panel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.panel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],

        [header.topAnchor constraintEqualToAnchor:self.panel.topAnchor constant:12],
        [header.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [header.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [header.heightAnchor constraintEqualToConstant:22],
        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [close.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [close.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],

        [tabScroll.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:10],
        [tabScroll.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [tabScroll.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [tabScroll.heightAnchor constraintEqualToConstant:32],
        [tabRow.leadingAnchor constraintEqualToAnchor:tabScroll.contentLayoutGuide.leadingAnchor],
        [tabRow.trailingAnchor constraintEqualToAnchor:tabScroll.contentLayoutGuide.trailingAnchor],
        [tabRow.topAnchor constraintEqualToAnchor:tabScroll.contentLayoutGuide.topAnchor],
        [tabRow.heightAnchor constraintEqualToAnchor:tabScroll.frameLayoutGuide.heightAnchor],

        [sc.topAnchor constraintEqualToAnchor:tabScroll.bottomAnchor constant:10],
        [sc.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [sc.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [sc.bottomAnchor constraintEqualToAnchor:self.status.topAnchor constant:-8],

        [self.content.leadingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.leadingAnchor],
        [self.content.trailingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.trailingAnchor],
        [self.content.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor],
        [self.content.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor],
        [self.content.widthAnchor constraintEqualToAnchor:sc.frameLayoutGuide.widthAnchor],

        [self.status.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [self.status.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [self.status.bottomAnchor constraintEqualToAnchor:self.panel.bottomAnchor constant:-12],
        [self.status.heightAnchor constraintEqualToConstant:30]
    ]];

    self.floating = [[UIButton alloc] initWithFrame:CGRectMake(16, 110, 54, 54)];
    self.floating.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.95];
    self.floating.layer.cornerRadius = 27;
    self.floating.layer.borderWidth = 1.5;
    self.floating.layer.borderColor = ACCENT.CGColor;
    [self.floating setTitle:@"BNG" forState:UIControlStateNormal];
    [self.floating setTitleColor:ACCENT forState:UIControlStateNormal];
    self.floating.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    [self.floating addTarget:self action:@selector(showPanel) forControlEvents:UIControlEventTouchUpInside];
    [self.floating addGestureRecognizer:[[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(drag:)]];
    [self.view addSubview:self.floating];

    [self reload];
}

- (void)drag:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.view];
    CGPoint c = self.floating.center;
    c.x += t.x;
    c.y += t.y;
    self.floating.center = c;
    [g setTranslation:CGPointZero inView:self.view];
}

- (void)tabTap:(UIButton *)b {
    self.cat = b.currentTitle;
    [self reload];
}

- (void)reload {
    for (UIView *v in self.content.arrangedSubviews) {
        [self.content removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    for (UIButton *b in self.tabs) {
        BOOL on = [b.currentTitle isEqualToString:self.cat];
        b.backgroundColor = on ? [ACCENT colorWithAlphaComponent:0.20]
                               : [UIColor colorWithWhite:1 alpha:0.06];
        [b setTitleColor:(on ? ACCENT : [UIColor colorWithWhite:1 alpha:0.65])
                forState:UIControlStateNormal];
    }
    for (NSString *f in BNGFeatures(self.cat)) [self addRow:f];
    self.status.text = [NSString stringWithFormat:@"hooks %d/%d  •  tap للتشخيص",
                        BNGDiagOK(), BNGDiagTotal()];
}

- (BOOL)isOn:(NSString *)f {
    if ([f isEqualToString:@"God Mode"])       return gGod;
    if ([f isEqualToString:@"Infinite Ammo"])  return gInfAmmo;
    if ([f isEqualToString:@"No Recoil"])      return gNoRecoil;
    if ([f isEqualToString:@"No Spread"])      return gNoSpread;
    if ([f isEqualToString:@"Speed Hack"])     return gSpeedOn;
    if ([f isEqualToString:@"Infinite Build"]) return gInfBuild;
    if ([f isEqualToString:@"FOV Changer"])    return gFovOn;
    if ([f isEqualToString:@"ESP Boxes"])      return gEspOn;
    return NO;
}

- (void)setOn:(BOOL)on for:(NSString *)f {
    if ([f isEqualToString:@"God Mode"])            gGod = on;
    else if ([f isEqualToString:@"Infinite Ammo"])  gInfAmmo = on;
    else if ([f isEqualToString:@"No Recoil"])      gNoRecoil = on;
    else if ([f isEqualToString:@"No Spread"])      gNoSpread = on;
    else if ([f isEqualToString:@"Speed Hack"])     gSpeedOn = on;
    else if ([f isEqualToString:@"Infinite Build"]) gInfBuild = on;
    else if ([f isEqualToString:@"FOV Changer"])    gFovOn = on;
    else if ([f isEqualToString:@"ESP Boxes"])      gEspOn = on;
}

- (void)addRow:(NSString *)feature {
    BOOL isAction = [feature hasPrefix:@"Speed x"] || [feature isEqualToString:@"Reset"];

    UIView *row = [[UIView alloc] init];
    row.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    row.layer.cornerRadius = 9;
    row.clipsToBounds = YES;
    [[row.heightAnchor constraintEqualToConstant:46] setActive:YES];

    UIStackView *inner = [[UIStackView alloc] init];
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    inner.axis = UILayoutConstraintAxisHorizontal;
    inner.alignment = UIStackViewAlignmentCenter;
    [row addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [inner.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
        [inner.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]
    ]];

    UILabel *label = [[UILabel alloc] init];
    label.text = feature;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];

    UIView *spacer = [[UIView alloc] init];
    [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];

    [inner addArrangedSubview:label];
    [inner addArrangedSubview:spacer];

    if (isAction) {
        UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
        [go setTitle:@"apply" forState:UIControlStateNormal];
        go.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        go.tintColor = ACCENT;
        go.tag = [BNGFeatures(self.cat) indexOfObject:feature];
        [go addTarget:self action:@selector(actionTap:) forControlEvents:UIControlEventTouchUpInside];
        [inner addArrangedSubview:go];
    } else {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [self isOn:feature];
        sw.transform = CGAffineTransformMakeScale(0.85, 0.85);
        sw.accessibilityLabel = feature;
        [sw addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        [inner addArrangedSubview:sw];
    }

    [self.content addArrangedSubview:row];
}

- (void)toggle:(UISwitch *)s {
    [self setOn:s.isOn for:s.accessibilityLabel];
    BNGApplySpeed();
    BNGApplyFov();
}

- (void)actionTap:(UIButton *)b {
    NSArray<NSString *> *f = BNGFeatures(self.cat);
    NSString *t = (b.tag >= 0 && b.tag < (NSInteger)f.count) ? f[(NSUInteger)b.tag] : @"";

    if ([t isEqualToString:@"Speed x2"])      { gSpeed = 2.0f; gSpeedOn = YES; }
    else if ([t isEqualToString:@"Speed x3"]) { gSpeed = 3.0f; gSpeedOn = YES; }
    else if ([t isEqualToString:@"Speed x5"]) { gSpeed = 5.0f; gSpeedOn = YES; }
    else                                      { gSpeed = 1.0f; gSpeedOn = NO;  }

    BNGApplySpeed();
    [self reload];
}

- (void)diagTap {
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:@"Diagnostics"
                         message:BNGDiagReport()
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK"
                                          style:UIAlertActionStyleCancel
                                        handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)showPanel { self.panel.hidden = NO; }
- (void)hidePanel { self.panel.hidden = YES; }

@end

/* ---------------- bootstrap ---------------- */

static BNGWindow *gWin;
static BNGMenuVC *gVC;
static BOOL gInstalled;

static void bng_ui_install(void) {
    if (gInstalled) return;
    @try {
        UIWindow *host = [UIApplication sharedApplication].delegate.window;
        if (!host) host = UIApplication.sharedApplication.windows.firstObject;
        CGRect f = host ? host.bounds : UIScreen.mainScreen.bounds;
        if (f.size.width < 1) f = UIScreen.mainScreen.bounds;

        gWin = [[BNGWindow alloc] initWithFrame:f];
        gWin.windowLevel = UIWindowLevelNormal + 10;
        gWin.backgroundColor = UIColor.clearColor;
        gWin.rootViewController = [[BNGMenuVC alloc] init];
        gWin.hidden = NO;
        gInstalled = YES;
        NSLog(@"[BNG] ui ok %@", NSStringFromCGRect(f));
    } @catch (NSException *e) {
        NSLog(@"[BNG] ui fail %@", e.reason);
    }
}

static void bng_go(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bng_ui_install();
        BNGCoreStart();
    });
}

__attribute__((constructor))
static void bng_entry(void) {
    @try {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIApplicationDidFinishLaunchingNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(NSNotification *n) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ bng_go(); });
            }];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ bng_go(); });
        });
    } @catch (NSException *e) { }
}
