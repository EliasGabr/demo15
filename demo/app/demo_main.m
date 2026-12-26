#import <UIKit/UIKit.h>

#import "bridging_header.h"

// Objective-C host for the Terminus Demo.  The original SwiftUI view only
// displayed the phase text and started RemoteCallRun(); keeping the host in
// Objective-C lets the app build with both Xcode (GitHub Actions) and the
// clang/theos toolchain used to produce unsigned IPAs on Linux.

@interface DemoViewController : UIViewController
@property(nonatomic) NSInteger phase;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic) BOOL autoStarted;
@end

@implementation DemoViewController

- (NSString *)titleForPhase:(NSInteger)phase
{
    switch (phase) {
        case DemoPhaseIdle: return @"do it";
        case DemoPhaseFailed: return @"failed — reboot and try again";
        case DemoPhaseKASLR: return @"defeating kASLR...";
        case DemoPhaseExploit: return @"running exploit...";
        case DemoPhaseFind: return @"finding SpringBoard...";
        case DemoPhaseRemoteCall: return @"remotecalling... (1/3)";
        case DemoPhaseRemoteCall2: return @"remotecalling... (2/3)";
        case DemoPhaseRemoteCall3: return @"remotecalling... (3/3)";
        case DemoPhaseDone: return @"done!";
        default: return @"...";
    }
}

- (BOOL)isEnabled
{
    return self.phase == DemoPhaseIdle || self.phase == DemoPhaseDone ||
        self.phase == DemoPhaseFailed;
}

- (BOOL)isBlue
{
    return self.phase == DemoPhaseIdle || self.phase == DemoPhaseDone;
}

- (void)refresh
{
    [self.button setTitle:[self titleForPhase:self.phase]
                 forState:UIControlStateNormal];
    self.button.enabled = [self isEnabled];
    [self.button setTitleColor:(self.isBlue ? UIColor.systemBlueColor :
        UIColor.labelColor) forState:UIControlStateNormal];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"Demo";
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    self.button = [UIButton buttonWithType:UIButtonTypeSystem];
    self.button.translatesAutoresizingMaskIntoConstraints = NO;
    self.button.titleLabel.font = [UIFont systemFontOfSize:20];
    [self.button addTarget:self action:@selector(run)
          forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.button];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.button.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [self.button.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
    ]];
    [self refresh];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (self.autoStarted ||
        ![NSProcessInfo.processInfo.arguments containsObject:@"--auto-run"]) {
        return;
    }
    self.autoStarted = YES;
    // Give the first frame a moment to render before starting.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self run];
    });
}

- (void)run
{
    if (![self isEnabled]) return;
    self.phase = DemoPhaseKASLR;
    [self refresh];
    // Long exploit phases: keep the display from sleeping mid-run.
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    RemoteCallRun(^(DemoPhase newPhase) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.phase = (NSInteger)newPhase;
            [self refresh];
            if (newPhase == DemoPhaseFailed) {
                UIApplication.sharedApplication.idleTimerDisabled = NO;
            } else if (newPhase == DemoPhaseDone) {
                // Drop to the Home Screen so the SpringBoard overlay is what
                // remains on screen, then exit the app.
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(1.0 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    [UIApplication.sharedApplication
                        performSelector:NSSelectorFromString(@"suspend")];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                        (int64_t)(0.5 * NSEC_PER_SEC)),
                        dispatch_get_main_queue(), ^{
                            exit(0);
                        });
                });
            }
        });
    });
}

@end

@interface DemoAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation DemoAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options
{
    (void)options;
    // iOS 27 UIScene lifecycle: the window is created by DemoSceneDelegate
    // (UIApplicationSceneManifest in info.plist). Without scene adoption
    // UIKit traps at launch
    // (___UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption).
    application.idleTimerDisabled = YES;
    return YES;
}

@end

@interface DemoSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation DemoSceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)options
{
    (void)session;
    (void)options;
    if (![scene isKindOfClass:UIWindowScene.class]) return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    DemoViewController *root = [DemoViewController new];
    self.window.rootViewController = [[UINavigationController alloc]
        initWithRootViewController:root];
    [self.window makeKeyAndVisible];
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil,
            NSStringFromClass(DemoAppDelegate.class));
    }
}
