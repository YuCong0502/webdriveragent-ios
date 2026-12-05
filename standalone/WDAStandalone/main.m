/**
 * WebDriverAgent Standalone — tap-to-run app (no Xcode test session needed).
 * Entry point: starts the WDA HTTP server on launch and stays running.
 */

#import <UIKit/UIKit.h>
#import "WDAAppDelegate.h"

int main(int argc, char * argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([WDAAppDelegate class]));
    }
}
