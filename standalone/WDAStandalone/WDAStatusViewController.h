/**
 * WebDriverAgent Standalone — status screen.
 * Navy/cyan design (approved): phone + signal arcs, "WebDriverAgent",
 * "远程控制服务正在运行", and the reachable IP:port (8100).
 */

#import <UIKit/UIKit.h>

@interface WDAStatusViewController : UIViewController

/// Update the status line (e.g. @"正在启动服务…" / @"服务正在运行").
- (void)setStatusText:(NSString *)statusText;

@end
