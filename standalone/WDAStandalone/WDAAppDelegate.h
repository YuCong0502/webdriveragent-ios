/**
 * WebDriverAgent Standalone — AppDelegate.
 * Starts the FBWebServer HTTP service (port 8100) on launch and keeps the
 * app alive showing a status UI. No XCTest test session is required.
 */

#import <UIKit/UIKit.h>

@interface WDAAppDelegate : UIResponder <UIApplicationDelegate>

@property (strong, nonatomic) UIWindow *window;

@end
