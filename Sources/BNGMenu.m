
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

#pragma mark - Feature catalogue

static NSDictionary<NSString *, NSArray<NSString *> *> *BNGCatalogue(void) {
    return @{
        @"Player": @[
            @"God Mode", @"Fly", @"Fly Speed", @"No Clip", @"Invisible",
            @"Speed Boost", @"Jump Boost", @"Infinite Stamina", @"Freeze Player"
        ],
        @"Visuals": @[
            @"ESP Box", @"ESP Name", @"ESP Distance", @"ESP Health",
            @"ESP Skeleton", @"ESP Line", @"Show FOV", @"Night Vision",
            @"Full Bright"
        ],
        @"World": @[
            @"Time Scale", @"Freeze Time", @"Low Gravity", @"High Gravity",
            @"Weather Control", @"No Fog", @"No Shake", @"Camera FOV"
        ],
        @"Tools": @[
            @"Auto Save", @"Quick Load", @"Quick Save", @"Show FPS",
            @"Show Ping", @"Debug Overlay", @"Compact HUD", @"Hide HUD",
            @"Reset Settings", @"Safe Mode"
        ]
    };
}

#pragma mark - Feature states

static NSMutableDictionary<NSString *, NSNumber *> *BNGStates(void) {
    static NSMutableDictionary *states;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        states = [NSMutableDictionary dictionary];

        for (NSString *category in BNGCatalogue()) {
            for (NSString *feature in BNGCatalogue()[category]) {
                states[feature] = @NO;
            }
        }
    });

    return states;
}

static void BNGPostFeatureChange(NSString *name, BOOL enabled) {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"BNGMenuFeatureChanged"
                      object:nil
                    userInfo:@{
                        @"feature": name,
                        @"enabled": @(enabled)
                    }];
}

#pragma mark - Menu controller

@interface BNGMenuController : UIViewController

@property(nonatomic, strong) UIView *panel;
@property(nonatomic, strong) UIView *header;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UIButton *backButton;
@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UIStackView *contentStack;
@property(nonatomic, copy) NSString *currentCategory;
@property(nonatomic, assign) CGRect panelFrame;

@end

@implementation BNGMenuController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;

    [self buildPanel];
    [self showHome];
}

#pragma mark - Rotation

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGRect bounds = self.view.bounds;

    CGFloat width = MIN(420.0, MAX(260.0, bounds.size.width - 28.0));
    CGFloat height = MIN(540.0, MAX(260.0, bounds.size.height - 48.0));

    CGRect frame = self.panel.frame;

    frame.size.width = width;
    frame.size.height = height;

    if (CGRectGetMaxX(frame) > bounds.size.width ||
        CGRectGetMaxY(frame) > bounds.size.height ||
        CGRectGetMinX(frame) < 0 ||
        CGRectGetMinY(frame) < 0) {

        frame.origin.x = (bounds.size.width - width) / 2.0;
        frame.origin.y = (bounds.size.height - height) / 2.0;
    }

    self.panel.frame = frame;

    self.header.frame = CGRectMake(0, 0, width, 58);

    self.titleLabel.frame = CGRectMake(58, 0, width - 70, 58);

    self.scrollView.frame = CGRectMake(0, 58, width, height - 58);

    [self updateContentSize];

    [self clampPanelToVisibleArea];
}

#pragma mark - Build panel

- (void)buildPanel {

    CGRect bounds = self.view.bounds;

    CGFloat width = MIN(340.0, MAX(280.0, bounds.size.width - 28.0));
    CGFloat height = MIN(540.0, MAX(360.0, bounds.size.height - 48.0));

    self.panelFrame = CGRectMake(
        (bounds.size.width - width) / 2.0,
        (bounds.size.height - height) / 2.0,
        width,
        height
    );

    self.panel = [[UIView alloc] initWithFrame:self.panelFrame];

    self.panel.backgroundColor =
        [UIColor colorWithRed:0.075
                        green:0.085
                         blue:0.12
                        alpha:0.97];

    self.panel.layer.cornerRadius = 18;
    self.panel.layer.borderWidth = 1;

    self.panel.layer.borderColor =
        [UIColor colorWithWhite:1 alpha:0.16].CGColor;

    self.panel.clipsToBounds = YES;

    [self.view addSubview:self.panel];

    self.header = [[UIView alloc]
        initWithFrame:CGRectMake(0, 0, width, 58)];

    self.header.backgroundColor =
        [UIColor colorWithRed:0.12
                        green:0.15
                         blue:0.22
                        alpha:1];

    [self.panel addSubview:self.header];

    UIPanGestureRecognizer *panelPan =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(movePanel:)];

    panelPan.cancelsTouchesInView = NO;

    [self.header addGestureRecognizer:panelPan];

    self.backButton = [UIButton buttonWithType:UIButtonTypeSystem];

    self.backButton.frame = CGRectMake(8, 8, 42, 42);

    [self.backButton setTitle:@"‹"
                     forState:UIControlStateNormal];

    self.backButton.titleLabel.font =
        [UIFont systemFontOfSize:34
                          weight:UIFontWeightSemibold];

    [self.backButton setTitleColor:UIColor.whiteColor
                          forState:UIControlStateNormal];

    [self.backButton addTarget:self
                        action:@selector(backHome)
              forControlEvents:UIControlEventTouchUpInside];

    self.backButton.hidden = YES;

    [self.header addSubview:self.backButton];

    self.titleLabel = [[UILabel alloc]
        initWithFrame:CGRectMake(58, 0, width - 70, 58)];

    self.titleLabel.text = @"BNG MENU";
    self.titleLabel.textColor = UIColor.whiteColor;

    self.titleLabel.font =
        [UIFont systemFontOfSize:17
                          weight:UIFontWeightBold];

    [self.header addSubview:self.titleLabel];

    self.scrollView = [[UIScrollView alloc]
        initWithFrame:CGRectMake(0, 58, width, height - 58)];

    self.scrollView.alwaysBounceVertical = YES;
    self.scrollView.showsVerticalScrollIndicator = YES;

    [self.panel addSubview:self.scrollView];

    self.contentStack = [[UIStackView alloc]
        initWithFrame:CGRectZero];

    self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentStack.axis = UILayoutConstraintAxisVertical;
    self.contentStack.spacing = 10;
    self.contentStack.alignment = UIStackViewAlignmentFill;

    [self.scrollView addSubview:self.contentStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.contentStack.leadingAnchor
            constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor
            constant:12],

        [self.contentStack.trailingAnchor
            constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor
            constant:-12],

        [self.contentStack.topAnchor
            constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor
            constant:12],

        [self.contentStack.bottomAnchor
            constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor
            constant:-12],

        [self.contentStack.widthAnchor
            constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor
            constant:-24]
    ]];
}

#pragma mark - Clear content

- (void)clearContent {

    for (UIView *view in self.contentStack.arrangedSubviews) {

        [self.contentStack removeArrangedSubview:view];

        [view removeFromSuperview];
    }
}

#pragma mark - Category buttons

- (void)addSectionButton:(NSString *)name
                subtitle:(NSString *)subtitle {

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];

    [[button.heightAnchor constraintEqualToConstant:66] setActive:YES];

    button.backgroundColor =
        [UIColor colorWithWhite:1 alpha:0.075];

    button.layer.cornerRadius = 12;

    button.contentHorizontalAlignment =
        UIControlContentHorizontalAlignmentLeft;

    button.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 0);

    [button setTitle:
        [NSString stringWithFormat:@"%@     ›", name]
            forState:UIControlStateNormal];

    [button setTitleColor:UIColor.whiteColor
                 forState:UIControlStateNormal];

    button.titleLabel.font =
        [UIFont systemFontOfSize:16
                          weight:UIFontWeightSemibold];

    button.accessibilityHint = subtitle;

    [button addTarget:self
               action:@selector(openCategoryFromButton:)
     forControlEvents:UIControlEventTouchUpInside];

    button.accessibilityIdentifier = name;

    [self.contentStack addArrangedSubview:button];
}

#pragma mark - Home screen

- (void)showHome {

    self.currentCategory = nil;

    self.titleLabel.text = @"BNG MENU";

    self.backButton.hidden = YES;

    [self clearContent];

    UILabel *hint = [[UILabel alloc] init];

    hint.text = @"Choose a section";

    hint.textColor =
        [UIColor colorWithWhite:1 alpha:0.65];

    hint.font =
        [UIFont systemFontOfSize:13
                          weight:UIFontWeightMedium];

    [self.contentStack addArrangedSubview:hint];

    for (NSString *category in @[
        @"Player",
        @"Visuals",
        @"World",
        @"Tools"
    ]) {

        [self addSectionButton:category subtitle:nil];
    }

    UILabel *count = [[UILabel alloc] init];

    count.text = @"36 switches • UI state scaffold";

    count.textColor =
        [UIColor colorWithWhite:1 alpha:0.45];

    count.font = [UIFont systemFontOfSize:11];

    count.textAlignment = NSTextAlignmentCenter;

    [self.contentStack addArrangedSubview:count];

    [self updateContentSize];
}

#pragma mark - Open category

- (void)openCategoryFromButton:(UIButton *)sender {

    [self showCategory:sender.accessibilityIdentifier];
}

- (void)showCategory:(NSString *)category {

    self.currentCategory = category;

    self.titleLabel.text = category;

    self.backButton.hidden = NO;

    [self clearContent];

    for (NSString *feature in BNGCatalogue()[category]) {

        UIStackView *row = [[UIStackView alloc] init];

        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 8;

        row.layoutMargins = UIEdgeInsetsMake(8, 12, 8, 12);

        row.layoutMarginsRelativeArrangement = YES;

        row.backgroundColor =
            [UIColor colorWithWhite:1 alpha:0.065];

        row.layer.cornerRadius = 10;

        [[row.heightAnchor constraintEqualToConstant:48] setActive:YES];

        UILabel *label = [[UILabel alloc] init];

        label.text = feature;

        label.textColor = UIColor.whiteColor;

        label.font =
            [UIFont systemFontOfSize:14
                              weight:UIFontWeightMedium];

        UISwitch *toggle = [[UISwitch alloc] init];

        toggle.on = [BNGStates()[feature] boolValue];

        toggle.transform =
            CGAffineTransformMakeScale(0.88, 0.88);

        toggle.accessibilityIdentifier = feature;

        [toggle addTarget:self
                   action:@selector(toggleChanged:)
         forControlEvents:UIControlEventValueChanged];

        [row addArrangedSubview:label];

        [row addArrangedSubview:toggle];

        [self.contentStack addArrangedSubview:row];
    }

    [self updateContentSize];

    [self.scrollView setContentOffset:CGPointZero
                             animated:NO];
}

#pragma mark - Switch events

- (void)toggleChanged:(UISwitch *)sender {

    NSString *feature = sender.accessibilityIdentifier;

    BNGStates()[feature] = @(sender.isOn);

    BNGPostFeatureChange(feature, sender.isOn);
}

#pragma mark - Back button

- (void)backHome {

    [self showHome];
}

#pragma mark - Scroll content

- (void)updateContentSize {

    [self.contentStack layoutIfNeeded];

    CGFloat contentHeight = self.contentStack.bounds.size.height;

    self.scrollView.contentSize = CGSizeMake(
        self.scrollView.bounds.size.width,
        contentHeight + 24
    );
}

#pragma mark - Move panel

- (void)movePanel:(UIPanGestureRecognizer *)gesture {

    CGPoint delta = [gesture translationInView:self.view];

    CGRect frame = self.panel.frame;

    frame.origin.x += delta.x;
    frame.origin.y += delta.y;

    self.panel.frame = frame;

    [gesture setTranslation:CGPointZero
                   inView:self.view];

    if (gesture.state == UIGestureRecognizerStateChanged ||
        gesture.state == UIGestureRecognizerStateEnded) {

        [self clampPanelToVisibleArea];
    }
}

#pragma mark - Clamp panel

- (void)clampPanelToVisibleArea {

    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;

    if (CGRectIsEmpty(safe)) {
        safe = self.view.bounds;
    }

    CGRect f = self.panel.frame;

    CGFloat maxX = CGRectGetMaxX(safe) - f.size.width;
    CGFloat maxY = CGRectGetMaxY(safe) - f.size.height;

    f.origin.x = MIN(
        MAX(f.origin.x, CGRectGetMinX(safe)),
        MAX(CGRectGetMinX(safe), maxX)
    );

    f.origin.y = MIN(
        MAX(f.origin.y, CGRectGetMinY(safe)),
        MAX(CGRectGetMinY(safe), maxY)
    );

    self.panel.frame = f;
}

@end

#pragma mark - Touch passthrough window

@interface BNGPassthroughWindow : UIWindow
@end

@implementation BNGPassthroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {

    UIView *hitView = [super hitTest:point withEvent:event];

    // BNG controls remain interactive.
    // Touches outside BNG controls pass through to the game.
    if (hitView == self ||
        hitView == self.rootViewController.view) {

        return nil;
    }

    return hitView;
}

@end

#pragma mark - Overlay window and floating button

@interface BNGOverlay : NSObject

@property(nonatomic, strong) UIWindow *window;
@property(nonatomic, strong) UIButton *floatingButton;
@property(nonatomic, assign) BOOL panelVisible;

+ (instancetype)shared;

- (void)install;

@end

@implementation BNGOverlay

#pragma mark - Singleton

+ (instancetype)shared {

    static BNGOverlay *instance;

    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        instance = [BNGOverlay new];
    });

    return instance;
}

#pragma mark - Active scene

- (UIWindowScene *)activeScene {

    for (UIScene *scene in
         UIApplication.sharedApplication.connectedScenes) {

        if (scene.activationState ==
                UISceneActivationStateForegroundActive &&
            [scene isKindOfClass:UIWindowScene.class]) {

            return (UIWindowScene *)scene;
        }
    }

    return nil;
}

#pragma mark - Install overlay

- (void)install {

    if (self.window) return;

    UIWindowScene *scene = [self activeScene];

    if (!scene) {

        dispatch_after(
            dispatch_time(DISPATCH_TIME_NOW,
                          (int64_t)(0.5 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
                [self install];
            }
        );

        return;
    }

    self.window = [[BNGPassthroughWindow alloc]
        initWithWindowScene:scene];

    self.window.frame = scene.coordinateSpace.bounds;

    self.window.windowLevel = UIWindowLevelAlert + 1;

    self.window.backgroundColor = UIColor.clearColor;

    self.window.rootViewController = [BNGMenuController new];

    self.window.hidden = NO;

    self.window.rootViewController.view.hidden = YES;

    self.floatingButton =
        [UIButton buttonWithType:UIButtonTypeCustom];

    self.floatingButton.frame =
        CGRectMake(18, 150, 58, 58);

    self.floatingButton.backgroundColor =
        [UIColor colorWithRed:0.18
                        green:0.48
                         blue:0.95
                        alpha:0.96];

    self.floatingButton.layer.cornerRadius = 29;

    self.floatingButton.layer.borderWidth = 1;

    self.floatingButton.layer.borderColor =
        [UIColor colorWithWhite:1 alpha:0.8].CGColor;

    [self.floatingButton setTitle:@"BNG"
                         forState:UIControlStateNormal];

    self.floatingButton.titleLabel.font =
        [UIFont systemFontOfSize:13
                          weight:UIFontWeightBold];

    [self.window addSubview:self.floatingButton];

    UIPanGestureRecognizer *drag =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(dragFloating:)];

    drag.cancelsTouchesInView = NO;

    [self.floatingButton addGestureRecognizer:drag];

    [self.floatingButton addTarget:self
                            action:@selector(togglePanel)
                  forControlEvents:UIControlEventTouchUpInside];
}

#pragma mark - Toggle menu

- (void)togglePanel {

    self.panelVisible = !self.panelVisible;

    self.window.rootViewController.view.hidden =
        !self.panelVisible;
}

#pragma mark - Drag floating button

- (void)dragFloating:(UIPanGestureRecognizer *)gesture {

    CGPoint delta = [gesture translationInView:self.window];

    CGRect f = self.floatingButton.frame;

    f.origin.x += delta.x;
    f.origin.y += delta.y;

    CGSize size = self.window.bounds.size;

    CGFloat inset = 8;

    f.origin.x = MIN(
        MAX(f.origin.x, inset),
        MAX(inset, size.width - f.size.width - inset)
    );

    f.origin.y = MIN(
        MAX(f.origin.y, inset),
        MAX(inset, size.height - f.size.height - inset)
    );

    self.floatingButton.frame = f;

    [gesture setTranslation:CGPointZero
                   inView:self.window];
}

@end

#pragma mark - Constructor

__attribute__((constructor))
static void BNGMenuLoad(void) {

    @autoreleasepool {

        dispatch_async(dispatch_get_main_queue(), ^{

            [[BNGOverlay shared] install];

            NSLog(@"[BNGMenu] Overlay initialized");
        });
    }
}
