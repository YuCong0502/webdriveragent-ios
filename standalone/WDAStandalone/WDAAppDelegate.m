/**
 * WebDriverAgent Standalone — AppDelegate.
 *
 * On launch this app:
 *   1. Shows a status UI (navy/cyan, phone + signal arcs, IP:port).
 *   2. Starts the WebDriverAgent HTTP server (FBWebServer, port 8100) and
 *      keeps the app alive. No Xcode test session is needed — tapping the
 *      icon is enough.
 *
 * Implementation note: FBWebServer.startServing blocks on the main run loop
 * (it pumps [NSRunLoop mainRunLoop] until shutdown). That is the same call
 * the XCTest testRunner makes. We dispatch it to the main queue after
 * didFinishLaunching returns, so the app finishes launching normally first
 * and the UI is visible; startServing then takes over pumping the run loop,
 * which keeps the UI responsive and the HTTP server running.
 */

#import "WDAAppDelegate.h"
#import "WDAStatusViewController.h"

#import <WebDriverAgentLib/FBWebServer.h>
#import <WebDriverAgentLib/FBConfiguration.h>

@interface WDAAppDelegate () <FBWebServerDelegate>

@property (strong, nonatomic) FBWebServer *webServer;
@property (strong, nonatomic) WDAStatusViewController *statusViewController;

@end

@implementation WDAAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
    // Status UI first, so the user sees something immediately.
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.statusViewController = [[WDAStatusViewController alloc] init];
    self.window.rootViewController = self.statusViewController;
    [self.window makeKeyAndVisible];

    // Mirror the test runner's setUp (WebDriverAgentRunner/UITestingUITests.m).
    [FBConfiguration disableRemoteQueryEvaluation];
    [FBConfiguration configureDefaultKeyboardPreferences];
    [FBConfiguration disableApplicationUIInterruptionsHandling];
    [FBConfiguration disableScreenRecordings];
    [FBConfiguration disableScreenshots];

    self.webServer = [[FBWebServer alloc] init];
    self.webServer.delegate = self;

    [self.statusViewController setStatusText:@"正在启动服务…"];

    // Start serving after launch completes. startServing blocks on the main
    // run loop (by design — it pumps the run loop so the UI stays alive).
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf.statusViewController setStatusText:@"服务正在运行"];
        [strongSelf.webServer startServing];
    });

    return YES;
}

#pragma mark - FBWebServerDelegate

- (void)webServerDidRequestShutdown:(FBWebServer *)webServer
{
    [webServer stopServing];
}

@end
